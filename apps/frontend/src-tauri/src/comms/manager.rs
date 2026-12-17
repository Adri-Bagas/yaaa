use crate::comms::{
    config::{CommsServerConfig, client_type},
    notification::{LocalNotifPrefs, dispatch_os_notification},
    protocol::{
        self, ChunkPayload, Datagram, FLAG_BINARY, FLAG_ERROR, FLAG_NONE, Frame, MAX_CHUNK_DATA,
        OP_AUTH_ERR, OP_AUTH_HELLO, OP_AUTH_OK, OP_ERROR, OP_FILE_DOWNLOAD_CHUNK,
        OP_FILE_DOWNLOAD_REQ, OP_FILE_UPLOAD_CHUNK, OP_FILE_UPLOAD_DONE, OP_FILE_UPLOAD_INIT,
        OP_LOGOUT, OP_NOTIF_PUSH, OP_PING, OP_PREFS_SET, OP_UDP_HEARTBEAT, OP_UDP_TYPING,
        PROTOCOL_VERSION, encode_chunk, encode_datagram, hex_decode, hex_encode, read_frame,
        write_frame,
    },
};
use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use serde::Serialize;
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use std::{
    collections::HashMap,
    path::{Path, PathBuf},
    sync::{
        Arc,
        atomic::{AtomicU32, Ordering},
    },
    time::{Duration, SystemTime, UNIX_EPOCH},
};
use tauri::{AppHandle, Emitter, Manager};
use tauri_plugin_opener::OpenerExt;
use tokio::{
    net::{TcpStream, UdpSocket},
    sync::{Mutex, mpsc, oneshot},
    task::JoinHandle,
};

const MAX_UPLOAD_BYTES: usize = 5 * 1024 * 1024;
const REQUEST_TIMEOUT: Duration = Duration::from_secs(10);

#[derive(Debug, Clone, Default, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ConnectionSnapshot {
    pub connected: bool,
    pub tcp_addr: String,
    pub udp_addr: Option<String>,
    pub user_id: Option<i64>,
    pub name: Option<String>,
    pub roles: Vec<String>,
    pub session_id: Option<String>,
    pub sid: Option<String>,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct DownloadAttachmentReply {
    pub attachment_id: String,
    pub mime_type: String,
    pub byte_size: i64,
    pub sha256: String,
    pub file_base64: String,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SavedAttachmentReply {
    pub attachment_id: String,
    pub filename: String,
    pub path: String,
    pub mime_type: String,
    pub byte_size: i64,
}

struct DownloadedRaw {
    attachment_id: String,
    original_name: String,
    mime_type: String,
    byte_size: i64,
    sha256: String,
    bytes: Vec<u8>,
}

enum PendingRequest {
    Single(oneshot::Sender<Result<Frame, String>>),
    Download {
        chunks: Vec<(u32, Vec<u8>)>,
        done: oneshot::Sender<Result<(Frame, Vec<u8>), String>>,
    },
}

pub struct CommsManager {
    server_cfg: Mutex<CommsServerConfig>,
    prefs: Mutex<LocalNotifPrefs>,
    status: Mutex<ConnectionSnapshot>,
    write_tx: Mutex<Option<mpsc::Sender<Frame>>>,
    udp_socket: Mutex<Option<Arc<UdpSocket>>>,
    pending: Mutex<HashMap<u32, PendingRequest>>,
    tasks: Mutex<Vec<JoinHandle<()>>>,
    req_seq: AtomicU32,
}

impl Default for CommsManager {
    fn default() -> Self {
        let cfg = CommsServerConfig::default();
        Self {
            status: Mutex::new(ConnectionSnapshot {
                tcp_addr: cfg.tcp_addr.clone(),
                udp_addr: cfg.udp_addr.clone(),
                ..Default::default()
            }),
            server_cfg: Mutex::new(cfg),
            prefs: Mutex::new(LocalNotifPrefs::default()),
            write_tx: Mutex::new(None),
            udp_socket: Mutex::new(None),
            pending: Mutex::new(HashMap::new()),
            tasks: Mutex::new(Vec::new()),
            req_seq: AtomicU32::new(1),
        }
    }
}

pub type SharedCommsState = Arc<CommsManager>;

impl CommsManager {
    pub async fn get_config(&self) -> CommsServerConfig {
        self.server_cfg.lock().await.clone()
    }

    pub async fn set_server_addrs(
        &self,
        tcp_addr: String,
        udp_addr: Option<String>,
    ) -> Result<CommsServerConfig, String> {
        let tcp = tcp_addr.trim().to_string();
        if tcp.is_empty() {
            return Err("tcp_addr cannot be empty".to_string());
        }
        let udp = udp_addr
            .map(|s| s.trim().to_string())
            .filter(|s| !s.is_empty());

        let new_cfg = CommsServerConfig {
            tcp_addr: tcp.clone(),
            udp_addr: udp.clone(),
        };
        *self.server_cfg.lock().await = new_cfg.clone();
        {
            let mut st = self.status.lock().await;
            st.tcp_addr = tcp;
            st.udp_addr = udp;
        }
        Ok(new_cfg)
    }

    pub async fn status(&self) -> ConnectionSnapshot {
        self.status.lock().await.clone()
    }

    pub async fn connect(self: &Arc<Self>, app: AppHandle, token: String) -> Result<Value, String> {
        self.disconnect().await;

        let cfg = self.server_cfg.lock().await.clone();
        let mut stream = TcpStream::connect(&cfg.tcp_addr)
            .await
            .map_err(|e| format!("comms TCP connect {} failed: {}", cfg.tcp_addr, e))?;
        let _ = stream.set_nodelay(true);

        // Perform synchronous AUTH_HELLO handshake on the newly opened TCP stream.
        let auth_req_id = self.next_req_id();
        let hello = Frame::json(
            OP_AUTH_HELLO,
            FLAG_NONE,
            auth_req_id,
            &json!({
                "token": token,
                "client_type": client_type(),
            }),
        )?;
        write_frame(&mut stream, &hello).await?;

        let auth_resp = read_frame(&mut stream).await?;
        let auth_json = auth_resp.decode_json()?;
        if auth_resp.opcode == OP_AUTH_ERR || (auth_resp.flags & FLAG_ERROR) != 0 {
            let msg = auth_json
                .get("message")
                .and_then(Value::as_str)
                .unwrap_or("auth_failed");
            return Err(msg.to_string());
        }
        if auth_resp.opcode != OP_AUTH_OK {
            return Err(format!("unexpected auth response opcode 0x{:04X}", auth_resp.opcode));
        }

        let user_id = auth_json.get("user_id").and_then(Value::as_i64);
        let name = auth_json.get("name").and_then(Value::as_str).map(|s| s.to_string());
        let roles = auth_json
            .get("roles")
            .and_then(Value::as_array)
            .map(|arr| arr.iter().filter_map(|v| v.as_str().map(|s| s.to_string())).collect())
            .unwrap_or_default();
        let session_id = auth_json.get("session_id").and_then(Value::as_str).map(|s| s.to_string());
        let sid = auth_json.get("sid").and_then(Value::as_str).map(|s| s.to_string());

        let (mut reader, mut writer) = stream.into_split();
        let (tx, mut rx) = mpsc::channel::<Frame>(64);
        *self.write_tx.lock().await = Some(tx);

        // Writer task
        let writer_handle = tokio::spawn(async move {
            while let Some(frame) = rx.recv().await {
                if write_frame(&mut writer, &frame).await.is_err() {
                    break;
                }
            }
        });

        // Reader task
        let mgr_reader = Arc::clone(self);
        let app_reader = app.clone();
        let reader_handle = tokio::spawn(async move {
            loop {
                match read_frame(&mut reader).await {
                    Ok(frame) => {
                        mgr_reader.handle_incoming_frame(&app_reader, frame).await;
                    }
                    Err(err) => {
                        log::warn!("[comms] TCP reader closed: {}", err);
                        break;
                    }
                }
            }
            mgr_reader.mark_disconnected(&app_reader).await;
        });

        let mut task_list = vec![writer_handle, reader_handle];

        // Optional Unicast UDP socket + 15s heartbeat loop (non-fatal if blocked on mobile/firewall).
        if let (Some(udp_target), Some(sid_val)) = (cfg.udp_addr.clone(), sid.clone()) {
            if let Ok(sock) = UdpSocket::bind("0.0.0.0:0").await {
                if sock.connect(&udp_target).await.is_ok() {
                    let shared_sock = Arc::new(sock);
                    *self.udp_socket.lock().await = Some(Arc::clone(&shared_sock));

                    let hb_sock = Arc::clone(&shared_sock);
                    let hb_handle = tokio::spawn(async move {
                        let mut interval = tokio::time::interval(Duration::from_secs(15));
                        loop {
                            interval.tick().await;
                            let payload = serde_json::to_vec(&json!({
                                "sid": sid_val,
                                "ts": unix_secs(),
                            }))
                            .unwrap_or_default();
                            let dg = Datagram {
                                version: PROTOCOL_VERSION,
                                opcode: OP_UDP_HEARTBEAT,
                                flags: FLAG_NONE,
                                payload,
                            };
                            if let Ok(raw) = encode_datagram(&dg) {
                                let _ = hb_sock.send(&raw).await;
                            }
                        }
                    });
                    task_list.push(hb_handle);
                }
            }
        }

        *self.tasks.lock().await = task_list;
        *self.status.lock().await = ConnectionSnapshot {
            connected: true,
            tcp_addr: cfg.tcp_addr,
            udp_addr: cfg.udp_addr,
            user_id,
            name,
            roles,
            session_id,
            sid,
        };

        let _ = app.emit("comms://status", self.status().await);
        Ok(auth_json)
    }

    pub async fn disconnect(&self) {
        if let Some(tx) = self.write_tx.lock().await.take() {
            if let Ok(logout_f) = Frame::json(OP_LOGOUT, FLAG_NONE, self.next_req_id(), &json!({})) {
                let _ = tx.send(logout_f).await;
            }
        }

        *self.udp_socket.lock().await = None;
        {
            let mut tasks = self.tasks.lock().await;
            for h in tasks.drain(..) {
                h.abort();
            }
        }
        {
            let mut pending = self.pending.lock().await;
            for (_, p) in pending.drain() {
                match p {
                    PendingRequest::Single(tx) => {
                        let _ = tx.send(Err("disconnected".to_string()));
                    }
                    PendingRequest::Download { done, .. } => {
                        let _ = done.send(Err("disconnected".to_string()));
                    }
                }
            }
        }
        // Reset local prefs and session metadata for shared-device safety.
        *self.prefs.lock().await = LocalNotifPrefs::default();
        let mut st = self.status.lock().await;
        st.connected = false;
        st.user_id = None;
        st.name = None;
        st.roles.clear();
        st.session_id = None;
        st.sid = None;
    }

    pub async fn ping(&self) -> Result<Value, String> {
        self.request(OP_PING, json!({})).await
    }

    pub async fn request(&self, opcode: u16, payload: Value) -> Result<Value, String> {
        let req_id = self.next_req_id();
        let frame = Frame::json(opcode, FLAG_NONE, req_id, &payload)?;
        let resp = self.send_single(frame).await?;
        resp.decode_json()
    }

    pub async fn send_typing(&self, scope: &str, scope_id: i64, typing: bool) -> Result<(), String> {
        let sid = self
            .status
            .lock()
            .await
            .sid
            .clone()
            .ok_or_else(|| "not connected".to_string())?;
        let Some(sock) = self.udp_socket.lock().await.clone() else {
            return Ok(());
        };
        let payload = serde_json::to_vec(&json!({
            "sid": sid,
            "scope": scope,
            "scope_id": scope_id,
            "typing": typing,
            "ts": unix_secs(),
        }))
        .map_err(|e| e.to_string())?;
        let dg = Datagram {
            version: PROTOCOL_VERSION,
            opcode: OP_UDP_TYPING,
            flags: FLAG_NONE,
            payload,
        };
        let raw = encode_datagram(&dg)?;
        let _ = sock.send(&raw).await;
        Ok(())
    }

    pub async fn upload_file(
        &self,
        scope_kind: String,
        scope_id: i64,
        filename: String,
        mime_type: String,
        bytes: Vec<u8>,
    ) -> Result<Value, String> {
        if bytes.is_empty() || bytes.len() > MAX_UPLOAD_BYTES {
            return Err("file_too_large".to_string());
        }

        let digest = Sha256::digest(&bytes);
        let sha_hex = hex_encode(&digest);

        let init_resp = self
            .request(
                OP_FILE_UPLOAD_INIT,
                json!({
                    "scope_kind": scope_kind,
                    "scope_id": scope_id,
                    "filename": filename,
                    "mime_type": mime_type,
                    "byte_size": bytes.len(),
                    "sha256": sha_hex,
                }),
            )
            .await?;

        let upload_id_hex = init_resp
            .get("upload_id")
            .and_then(Value::as_str)
            .ok_or_else(|| "missing upload_id".to_string())?
            .to_string();
        let uid_bytes = hex_decode(&upload_id_hex)?;
        if uid_bytes.len() != 16 {
            return Err("invalid upload_id length".to_string());
        }
        let mut upload_id = [0u8; 16];
        upload_id.copy_from_slice(&uid_bytes);

        let chunk_size = init_resp
            .get("chunk_size")
            .and_then(Value::as_u64)
            .map(|v| v as usize)
            .filter(|&v| v > 0 && v <= MAX_CHUNK_DATA)
            .unwrap_or(MAX_CHUNK_DATA);

        for (idx, chunk) in bytes.chunks(chunk_size).enumerate() {
            let payload = encode_chunk(&ChunkPayload {
                upload_id,
                chunk_index: idx as u32,
                data: chunk.to_vec(),
            })?;
            let chunk_frame = Frame {
                version: PROTOCOL_VERSION,
                opcode: OP_FILE_UPLOAD_CHUNK,
                flags: FLAG_BINARY,
                request_id: self.next_req_id(),
                payload,
            };
            let _ = self.send_single(chunk_frame).await?;
        }

        self.request(OP_FILE_UPLOAD_DONE, json!({ "upload_id": upload_id_hex }))
            .await
    }

    async fn download_raw(&self, attachment_id: String) -> Result<DownloadedRaw, String> {
        let req_id = self.next_req_id();
        let req_frame = Frame::json(
            OP_FILE_DOWNLOAD_REQ,
            FLAG_NONE,
            req_id,
            &json!({ "attachment_id": attachment_id }),
        )?;

        let tx = self
            .write_tx
            .lock()
            .await
            .clone()
            .ok_or_else(|| "comms not connected".to_string())?;

        let (done_tx, done_rx) = oneshot::channel();
        self.pending.lock().await.insert(
            req_id,
            PendingRequest::Download {
                chunks: Vec::new(),
                done: done_tx,
            },
        );

        if tx.send(req_frame).await.is_err() {
            self.pending.lock().await.remove(&req_id);
            return Err("comms send failed".to_string());
        }

        let (summary_frame, assembled) = tokio::time::timeout(Duration::from_secs(30), done_rx)
            .await
            .map_err(|_| {
                let pending = &self.pending;
                let _ = pending.try_lock().map(|mut p| p.remove(&req_id));
                "comms download timeout".to_string()
            })?
            .map_err(|_| "comms download cancelled".to_string())??;

        let summary = summary_frame.decode_json()?;
        let expected_sha = summary
            .get("sha256")
            .and_then(Value::as_str)
            .unwrap_or_default()
            .to_string();
        let actual_sha = hex_encode(&Sha256::digest(&assembled));
        if !expected_sha.is_empty() && actual_sha != expected_sha {
            return Err("checksum_mismatch".to_string());
        }

        let resolved_id = summary
            .get("attachment_id")
            .and_then(Value::as_str)
            .unwrap_or(&attachment_id)
            .to_string();
        let original_name = summary
            .get("original_name")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_string();
        let mime_type = summary
            .get("mime_type")
            .and_then(Value::as_str)
            .unwrap_or("application/octet-stream")
            .to_string();
        let byte_size = summary
            .get("byte_size")
            .and_then(Value::as_i64)
            .unwrap_or(assembled.len() as i64);

        Ok(DownloadedRaw {
            attachment_id: resolved_id,
            original_name,
            mime_type,
            byte_size,
            sha256: actual_sha,
            bytes: assembled,
        })
    }

    pub async fn download_file(&self, attachment_id: String) -> Result<DownloadAttachmentReply, String> {
        let raw = self.download_raw(attachment_id).await?;
        Ok(DownloadAttachmentReply {
            attachment_id: raw.attachment_id,
            mime_type: raw.mime_type,
            byte_size: raw.byte_size,
            sha256: raw.sha256,
            file_base64: B64.encode(&raw.bytes),
        })
    }

    pub async fn save_file(
        &self,
        app: &AppHandle,
        attachment_id: String,
        filename: Option<String>,
        open_after: bool,
    ) -> Result<SavedAttachmentReply, String> {
        let raw = self.download_raw(attachment_id).await?;
        let dir = app
            .path()
            .download_dir()
            .ok()
            .or_else(|| app.path().app_local_data_dir().ok())
            .unwrap_or_else(std::env::temp_dir);

        tokio::fs::create_dir_all(&dir)
            .await
            .map_err(|e| format!("failed to prepare download folder: {}", e))?;

        let preferred = filename
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .or_else(|| {
                let s = raw.original_name.trim();
                if s.is_empty() { None } else { Some(s) }
            });
        let safe_name = sanitize_download_filename(preferred, &raw.attachment_id, &raw.mime_type);
        let dest = unique_download_path(&dir, &safe_name);

        tokio::fs::write(&dest, &raw.bytes)
            .await
            .map_err(|e| format!("failed to save file: {}", e))?;

        let path_str = dest.to_string_lossy().to_string();
        if open_after {
            if let Err(err) = app.opener().open_path(&path_str, None::<&str>) {
                log::warn!("[comms] open_path failed for {}: {}", path_str, err);
            }
        }

        let saved_name = dest
            .file_name()
            .and_then(|n| n.to_str())
            .unwrap_or(&safe_name)
            .to_string();

        Ok(SavedAttachmentReply {
            attachment_id: raw.attachment_id,
            filename: saved_name,
            path: path_str,
            mime_type: raw.mime_type,
            byte_size: raw.byte_size,
        })
    }

    async fn send_single(&self, frame: Frame) -> Result<Frame, String> {
        let req_id = frame.request_id;
        let tx = self
            .write_tx
            .lock()
            .await
            .clone()
            .ok_or_else(|| "comms not connected".to_string())?;

        let (resp_tx, resp_rx) = oneshot::channel();
        self.pending
            .lock()
            .await
            .insert(req_id, PendingRequest::Single(resp_tx));

        if tx.send(frame).await.is_err() {
            self.pending.lock().await.remove(&req_id);
            return Err("comms send failed".to_string());
        }

        tokio::time::timeout(REQUEST_TIMEOUT, resp_rx)
            .await
            .map_err(|_| {
                let _ = self.pending.try_lock().map(|mut p| p.remove(&req_id));
                "comms request timeout".to_string()
            })?
            .map_err(|_| "comms request cancelled".to_string())?
    }

    async fn handle_incoming_frame(&self, app: &AppHandle, frame: Frame) {
        if frame.request_id == 0 {
            let payload = frame.decode_json().unwrap_or(Value::Null);
            if frame.opcode == OP_NOTIF_PUSH {
                let prefs = self.prefs.lock().await.clone();
                dispatch_os_notification(app, &payload, &prefs);
            } else if frame.opcode == OP_PREFS_SET {
                if let Some(dnd) = payload.get("teaching_dnd").and_then(Value::as_bool) {
                    self.prefs.lock().await.teaching_dnd = dnd;
                }
            }
            let _ = app.emit(
                "comms://event",
                json!({
                    "opcode": frame.opcode,
                    "payload": payload,
                }),
            );
            return;
        }

        // Handle streaming download chunks before completing the request
        if frame.opcode == OP_FILE_DOWNLOAD_CHUNK {
            if let Ok(chunk) = protocol::decode_chunk(&frame.payload) {
                let mut pending = self.pending.lock().await;
                if let Some(PendingRequest::Download { chunks, .. }) = pending.get_mut(&frame.request_id) {
                    chunks.push((chunk.chunk_index, chunk.data));
                }
            }
            return;
        }

        let entry = self.pending.lock().await.remove(&frame.request_id);
        let Some(pending) = entry else {
            return;
        };

        let is_err = frame.opcode == OP_ERROR || (frame.flags & FLAG_ERROR) != 0;
        let err_msg = if is_err {
            frame
                .decode_json()
                .ok()
                .and_then(|v| {
                    let code = v.get("code").and_then(Value::as_str).unwrap_or("error");
                    let msg = v.get("message").and_then(Value::as_str).unwrap_or("");
                    if msg.is_empty() {
                        Some(code.to_string())
                    } else {
                        Some(format!("{}: {}", code, msg))
                    }
                })
                .unwrap_or_else(|| "comms_error".to_string())
        } else {
            String::new()
        };

        match pending {
            PendingRequest::Single(tx) => {
                if is_err {
                    let _ = tx.send(Err(err_msg));
                } else {
                    let _ = tx.send(Ok(frame));
                }
            }
            PendingRequest::Download { mut chunks, done } => {
                if is_err {
                    let _ = done.send(Err(err_msg));
                } else {
                    chunks.sort_by_key(|(idx, _)| *idx);
                    let total: usize = chunks.iter().map(|(_, d)| d.len()).sum();
                    let mut assembled = Vec::with_capacity(total);
                    for (_, d) in chunks {
                        assembled.extend_from_slice(&d);
                    }
                    let _ = done.send(Ok((frame, assembled)));
                }
            }
        }
    }

    async fn mark_disconnected(&self, app: &AppHandle) {
        *self.write_tx.lock().await = None;
        *self.udp_socket.lock().await = None;
        let mut st = self.status.lock().await;
        st.connected = false;
        st.sid = None;
        let snap = st.clone();
        drop(st);
        let _ = app.emit("comms://status", snap);
    }

    fn next_req_id(&self) -> u32 {
        let id = self.req_seq.fetch_add(1, Ordering::Relaxed);
        if id == 0 {
            self.req_seq.fetch_add(1, Ordering::Relaxed)
        } else {
            id
        }
    }
}

fn unix_secs() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or(0)
}

fn default_ext_for_mime(mime: &str) -> &'static str {
    match mime {
        "application/pdf" => "pdf",
        "image/jpeg" => "jpg",
        "image/png" => "png",
        _ => "bin",
    }
}

fn sanitize_download_filename(preferred: Option<&str>, attachment_id: &str, mime_type: &str) -> String {
    let base = preferred
        .and_then(|s| Path::new(s).file_name())
        .and_then(|s| s.to_str())
        .map(str::trim)
        .filter(|s| !s.is_empty() && *s != "." && *s != "..");

    let short_id: String = attachment_id.chars().take(8).collect();
    let mut name = match base {
        Some(n) => n.replace(['/', '\\', '\0'], "_"),
        None => format!("lampiran-{}", short_id),
    };
    if Path::new(&name).extension().is_none() {
        name.push('.');
        name.push_str(default_ext_for_mime(mime_type));
    }
    name
}

fn unique_download_path(dir: &Path, filename: &str) -> PathBuf {
    let candidate = dir.join(filename);
    if !candidate.exists() {
        return candidate;
    }
    let path = Path::new(filename);
    let stem = path.file_stem().and_then(|s| s.to_str()).unwrap_or("lampiran");
    let ext = path.extension().and_then(|s| s.to_str());
    for idx in 1..1000 {
        let numbered = match ext {
            Some(e) if !e.is_empty() => format!("{} ({}).{}", stem, idx, e),
            _ => format!("{} ({})", stem, idx),
        };
        let next = dir.join(numbered);
        if !next.exists() {
            return next;
        }
    }
    dir.join(format!(
        "{}-{}",
        stem,
        unix_secs()
    ))
}
