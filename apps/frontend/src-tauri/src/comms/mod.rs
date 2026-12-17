pub mod config;
pub mod manager;
pub mod notification;
pub mod protocol;

pub use manager::{ConnectionSnapshot, DownloadAttachmentReply, SavedAttachmentReply, SharedCommsState};

use crate::state::SharedAuthState;
use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use config::CommsServerConfig;
use serde_json::Value;
use tauri::{AppHandle, State};

#[tauri::command]
pub async fn comms_get_config(comms: State<'_, SharedCommsState>) -> Result<CommsServerConfig, String> {
    Ok(comms.get_config().await)
}

#[tauri::command]
pub async fn comms_set_server_addrs(
    comms: State<'_, SharedCommsState>,
    tcp_addr: String,
    udp_addr: Option<String>,
) -> Result<CommsServerConfig, String> {
    comms.set_server_addrs(tcp_addr, udp_addr).await
}

#[tauri::command]
pub async fn comms_connect(
    app: AppHandle,
    auth_state: State<'_, SharedAuthState>,
    comms: State<'_, SharedCommsState>,
    token: Option<String>,
) -> Result<Value, String> {
    let resolved_token = match token.filter(|t| !t.trim().is_empty()) {
        Some(t) => t,
        None => auth_state
            .lock()
            .await
            .access_token
            .clone()
            .ok_or_else(|| "not_authenticated".to_string())?,
    };
    comms.connect(app, resolved_token).await
}

#[tauri::command]
pub async fn comms_disconnect(comms: State<'_, SharedCommsState>) -> Result<(), String> {
    comms.disconnect().await;
    Ok(())
}

#[tauri::command]
pub async fn comms_status(comms: State<'_, SharedCommsState>) -> Result<ConnectionSnapshot, String> {
    Ok(comms.status().await)
}

#[tauri::command]
pub async fn comms_ping(comms: State<'_, SharedCommsState>) -> Result<Value, String> {
    comms.ping().await
}

#[tauri::command]
pub async fn comms_request(
    comms: State<'_, SharedCommsState>,
    opcode: u16,
    payload: Value,
) -> Result<Value, String> {
    comms.request(opcode, payload).await
}

#[tauri::command]
pub async fn comms_send_typing(
    comms: State<'_, SharedCommsState>,
    scope: String,
    scope_id: i64,
    typing: bool,
) -> Result<(), String> {
    comms.send_typing(&scope, scope_id, typing).await
}

#[tauri::command]
pub async fn comms_upload_file(
    comms: State<'_, SharedCommsState>,
    scope_kind: String,
    scope_id: i64,
    filename: String,
    mime_type: String,
    file_base64: String,
) -> Result<Value, String> {
    let bytes = B64.decode(file_base64).map_err(|e| e.to_string())?;
    comms
        .upload_file(scope_kind, scope_id, filename, mime_type, bytes)
        .await
}

#[tauri::command]
pub async fn comms_download_file(
    comms: State<'_, SharedCommsState>,
    attachment_id: String,
) -> Result<DownloadAttachmentReply, String> {
    comms.download_file(attachment_id).await
}

#[tauri::command]
pub async fn comms_save_file(
    app: AppHandle,
    comms: State<'_, SharedCommsState>,
    attachment_id: String,
    filename: Option<String>,
    open_after: Option<bool>,
) -> Result<SavedAttachmentReply, String> {
    comms
        .save_file(&app, attachment_id, filename, open_after.unwrap_or(false))
        .await
}
