use crate::{auth, state::SharedAuthState};
use reqwest::{
    Client, Method,
    multipart::{Form, Part},
};
use serde::{Serialize, de::DeserializeOwned};
use serde_json::{Value, json};
use std::sync::OnceLock;
use tauri::{AppHandle, Manager};

/// Override with `YAAA_API_BASE` (runtime env, `.env`, or compile-time env) when pointing at a local/deployed backend.
fn api_base() -> String {
    std::env::var("YAAA_API_BASE")
        .ok()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
        .or_else(|| option_env!("YAAA_API_BASE").map(|s| s.trim().to_string()).filter(|s| !s.is_empty()))
        .unwrap_or_else(|| "https://weights-residence-rebate-facilities.trycloudflare.com/api".to_string())
}

static HTTP: OnceLock<Client> = OnceLock::new();

#[cfg(target_os = "android")]
fn build_http_client() -> Client {
    // On Android, rustls-platform-verifier requires JNI setup from Java/Kotlin.
    // Using bundled Mozilla root CAs via `tls_certs_only` avoids that and works
    // for standard HTTPS endpoints (including Cloudflare Tunnel).
    let certs = webpki_root_certs::TLS_SERVER_ROOT_CERTS
        .iter()
        .filter_map(|der| reqwest::Certificate::from_der(der.as_ref()).ok());
    Client::builder()
        .tls_certs_only(certs)
        .build()
        .expect("failed to build Android HTTP client")
}

#[cfg(not(target_os = "android"))]
fn build_http_client() -> Client {
    Client::new()
}

fn http() -> &'static Client {
    HTTP.get_or_init(build_http_client)
}

#[derive(Serialize)]
pub struct ApiResponse<T> {
    pub status: u16,
    pub data: Option<T>,
    pub raw: Value,
}

pub struct AuthOutcome {
    pub status: u16,
    pub raw: Value,
}

async fn send_once(
    method: &Method,
    path: &str,
    bearer: Option<&str>,
    body: Option<&[u8]>,
    content_type: Option<&str>,
    headers: &[(&str, String)],
) -> Result<(u16, Value), String> {
    let url = format!("{}{}", api_base(), path);
    let mut request = http().request(method.clone(), &url);

    if let Some(token) = bearer.filter(|token| !token.trim().is_empty()) {
        request = request.bearer_auth(token);
    }
    if let Some(content_type) = content_type {
        request = request.header(reqwest::header::CONTENT_TYPE, content_type);
    }
    for (name, value) in headers {
        request = request.header(*name, value);
    }
    if let Some(bytes) = body {
        request = request.body(bytes.to_vec());
    }

    let response = request.send().await.map_err(|e| {
        log::error!("[api] {} {} request failed: {:?}", method, url, e);
        e.to_string()
    })?;
    let status = response.status().as_u16();
    let text = response.text().await.map_err(|e| {
        log::error!("[api] {} {} response read failed: {:?}", method, url, e);
        e.to_string()
    })?;
    let raw = serde_json::from_str(&text).unwrap_or(Value::String(text));

    Ok((status, raw))
}

async fn send_multipart(
    path: &str,
    bearer: Option<&str>,
    form: Form,
    headers: &[(&str, String)],
) -> Result<(u16, Value), String> {
    let url = format!("{}{}", api_base(), path);
    let mut request = http()
        .request(Method::POST, &url)
        .multipart(form);

    if let Some(token) = bearer.filter(|token| !token.trim().is_empty()) {
        request = request.bearer_auth(token);
    }
    for (name, value) in headers {
        request = request.header(*name, value);
    }

    let response = request.send().await.map_err(|e| {
        log::error!("[api] POST {} multipart failed: {:?}", url, e);
        e.to_string()
    })?;
    let status = response.status().as_u16();
    let text = response.text().await.map_err(|e| {
        log::error!("[api] POST {} multipart response read failed: {:?}", url, e);
        e.to_string()
    })?;
    let raw = serde_json::from_str(&text).unwrap_or(Value::String(text));

    Ok((status, raw))
}

fn api_error(status: u16, raw: &Value) -> String {
    let message = raw
        .get("errors")
        .and_then(Value::as_array)
        .and_then(|errors| errors.first())
        .and_then(Value::as_str)
        .or_else(|| raw.get("error").and_then(Value::as_str))
        .unwrap_or("request_failed");
    format!("{}:{}", status, message)
}

fn is_unauthorized(raw: &Value) -> bool {
    raw.get("error").and_then(Value::as_str) == Some("unauthorized")
}

async fn current_token(app: &AppHandle) -> Option<String> {
    let state = app.state::<SharedAuthState>();
    let guard = state.lock().await;
    guard.access_token.clone()
}

async fn store_token(app: &AppHandle, token: &str) {
    let state = app.state::<SharedAuthState>();
    state.lock().await.access_token = Some(token.to_string());
}

/// Runs the real backend login flow:
///
/// 1. `POST /auth/login` with `uid` -> `enroll_required` or `challenge_required`
/// 2. enroll: `POST /auth/devices` (returns the JWT)
///    challenge: sign `<nonce>:<device_id>:<timestamp>` and `POST /auth/verify`
pub async fn login_flow(
    app: &AppHandle,
    email: &str,
    password: &str,
    device_name: &str,
) -> Result<AuthOutcome, String> {
    let device_id = auth::device_id(app)?;
    let login_body = json!({
        "email": email,
        "password": password,
        "uid": device_id,
    });
    let login_bytes = serde_json::to_vec(&login_body).map_err(|e| e.to_string())?;

    let (status, raw) = send_once(
        &Method::POST,
        "/auth/login",
        None,
        Some(&login_bytes),
        Some("application/json"),
        &[],
    )
    .await?;

    if status != 202 {
        return Ok(AuthOutcome { status, raw });
    }

    match raw.get("status").and_then(Value::as_str) {
        Some("enroll_required") => {
            let enrollment_token = raw
                .get("enrollment_token")
                .and_then(Value::as_str)
                .ok_or_else(|| "missing_enrollment_token".to_string())?;

            let payload = auth::build_enrollment_payload(app, device_name.to_string())?;
            let bytes = serde_json::to_vec(&payload).map_err(|e| e.to_string())?;
            let (status, body) = send_once(
                &Method::POST,
                "/auth/devices",
                Some(enrollment_token),
                Some(&bytes),
                Some("application/json"),
                &[],
            )
            .await?;

            if (200..300).contains(&status) {
                let token = body
                    .get("token")
                    .and_then(Value::as_str)
                    .ok_or_else(|| "missing_token".to_string())?;
                auth::save_token(app, token)?;
                Ok(AuthOutcome {
                    status: 200,
                    raw: body,
                })
            } else {
                Ok(AuthOutcome { status, raw: body })
            }
        }
        Some("challenge_required") => {
            let nonce = raw
                .get("nonce")
                .and_then(Value::as_str)
                .ok_or_else(|| "missing_nonce".to_string())?;

            let challenge = auth::sign_challenge(app, nonce)?;
            let bytes = serde_json::to_vec(&challenge).map_err(|e| e.to_string())?;
            let (status, body) = send_once(
                &Method::POST,
                "/auth/verify",
                None,
                Some(&bytes),
                Some("application/json"),
                &[],
            )
            .await?;

            if (200..300).contains(&status) {
                let token = body
                    .get("token")
                    .and_then(Value::as_str)
                    .ok_or_else(|| "missing_token".to_string())?;
                auth::save_token(app, token)?;
                Ok(AuthOutcome {
                    status: 200,
                    raw: body,
                })
            } else {
                Ok(AuthOutcome { status, raw: body })
            }
        }
        _ => Ok(AuthOutcome { status, raw }),
    }
}

/// Reuses the in-memory password to repeat the login flow. The JWT itself
/// lasts 90 days, so this only matters for a session kept open that long.
pub async fn refresh_session(app: &AppHandle) -> Result<String, String> {
    let credentials = {
        let state = app.state::<SharedAuthState>();
        let guard = state.lock().await;
        guard.credentials.clone()
    };

    let credentials = credentials.ok_or_else(|| "no_credentials".to_string())?;
    let outcome = login_flow(app, &credentials.email, &credentials.password, "").await?;

    if !(200..300).contains(&outcome.status) {
        return Err(api_error(outcome.status, &outcome.raw));
    }

    let token = outcome
        .raw
        .get("token")
        .and_then(Value::as_str)
        .ok_or_else(|| "missing_token".to_string())?
        .to_string();

    store_token(app, &token).await;
    Ok(token)
}

/// Validates a persisted JWT against an authenticated read endpoint.
pub async fn validate_token(token: &str) -> Result<bool, String> {
    let (status, _) = send_once(&Method::GET, "/users/me", Some(token), None, None, &[]).await?;
    Ok((200..300).contains(&status))
}

/// Checks `GET /health` on startup and logs whether the backend is reachable.
pub async fn check_health() {
    let url = format!("{}/health", api_base());
    match send_once(&Method::GET, "/health", None, None, None, &[]).await {
        Ok((status, _)) if (200..300).contains(&status) => {
            log::info!("[health] backend reachable at {} (status {})", url, status);
        }
        Ok((status, raw)) => {
            log::warn!("[health] backend returned status {} at {}: {}", status, url, raw);
        }
        Err(err) => {
            log::error!("[health] backend unreachable at {}: {}", url, err);
        }
    }
}

/// Adds the signature headers for the check-in endpoint.
/// The request body must be the exact bytes that are sent.
fn signed_headers(
    app: &AppHandle,
    method: &Method,
    path: &str,
    body: Option<&[u8]>,
) -> Result<Vec<(&'static str, String)>, String> {
    if method != Method::POST || path != "/attendances" {
        return Ok(Vec::new());
    }

    let digest = auth::sha256_hex(body.unwrap_or(b""));
    let signed = auth::sign_request(app, auth::ACTION_CHECK_IN, &digest)?;

    Ok(vec![
        ("X-Device-Timestamp", signed.timestamp.to_string()),
        ("X-Device-Nonce", signed.nonce),
        ("X-Device-Signature", signed.signature),
    ])
}

pub async fn request<Req, Res>(
    app: &AppHandle,
    method: Method,
    path: &str,
    body: Option<&Req>,
    override_bearer: Option<&str>,
    allow_refresh: bool,
) -> Result<ApiResponse<Res>, String>
where
    Req: Serialize + ?Sized,
    Res: DeserializeOwned,
{
    let body_bytes = match body {
        Some(value) => Some(serde_json::to_vec(value).map_err(|e| e.to_string())?),
        None => None,
    };
    let bearer = match override_bearer {
        Some(token) => Some(token.to_string()),
        None => current_token(app).await,
    };
    let content_type = body_bytes.as_ref().map(|_| "application/json");
    let headers = signed_headers(app, &method, path, body_bytes.as_deref())?;

    let (mut status, mut raw) = send_once(
        &method,
        path,
        bearer.as_deref(),
        body_bytes.as_deref(),
        content_type,
        &headers,
    )
    .await?;

    if status == 401
        && allow_refresh
        && override_bearer.is_none()
        && is_unauthorized(&raw)
        && let Ok(new_token) = refresh_session(app).await
    {
        // A fresh nonce and timestamp are required because the first
        // signed request may already have claimed its nonce.
        let retry_headers = signed_headers(app, &method, path, body_bytes.as_deref())?;
        let retry = send_once(
            &method,
            path,
            Some(&new_token),
            body_bytes.as_deref(),
            content_type,
            &retry_headers,
        )
        .await?;
        status = retry.0;
        raw = retry.1;
    }

    let data = if (200..300).contains(&status) {
        serde_json::from_value::<Res>(raw.clone()).ok()
    } else {
        None
    };

    Ok(ApiResponse { status, data, raw })
}

#[derive(Serialize)]
struct CanonicalRequest<'a> {
    kind: &'a str,
    start_date: &'a str,
    end_date: &'a str,
    reason: &'a str,
    file_name: &'a str,
    file_type: &'a str,
    file_sha256: &'a str,
}

/// SHA-256 of the canonical multipart JSON. Field order is part of the
/// server contract, so this must stay a struct (not a `serde_json::Map`).
pub fn canonical_request_digest(
    kind: &str,
    start_date: &str,
    end_date: &str,
    reason: &str,
    file_name: &str,
    file_type: &str,
    file_sha256: &str,
) -> Result<String, String> {
    let canonical = CanonicalRequest {
        kind,
        start_date,
        end_date,
        reason,
        file_name,
        file_type,
        file_sha256,
    };
    let bytes = serde_json::to_vec(&canonical).map_err(|e| e.to_string())?;
    Ok(auth::sha256_hex(&bytes))
}

fn build_form(
    kind: &str,
    start_date: &str,
    end_date: &str,
    reason: &str,
    file_name: &str,
    file_type: &str,
    file_bytes: Option<&[u8]>,
) -> Result<Form, String> {
    let mut form = Form::new()
        .text("kind", kind.to_string())
        .text("start_date", start_date.to_string())
        .text("reason", reason.to_string());

    if !end_date.is_empty() {
        form = form.text("end_date", end_date.to_string());
    }

    if let Some(bytes) = file_bytes {
        let part = Part::bytes(bytes.to_vec()).file_name(file_name.to_string());
        let part = if file_type.is_empty() {
            part
        } else {
            part.mime_str(file_type).map_err(|e| e.to_string())?
        };
        form = form.part("file", part);
    }

    Ok(form)
}

/// Signed multipart upload for `POST /attendance-requests`. The file is
/// passed as base64 because the WebView `File` object has no filesystem path.
#[allow(clippy::too_many_arguments)]
pub async fn submit_attendance_request(
    app: &AppHandle,
    kind: &str,
    start_date: &str,
    end_date: &str,
    reason: &str,
    file_name: &str,
    file_type: &str,
    file_bytes: Option<&[u8]>,
) -> Result<ApiResponse<Value>, String> {
    if file_bytes.is_some() && file_type.is_empty() {
        return Err("file_type_required".to_string());
    }

    let file_sha256 = file_bytes.map(auth::sha256_hex).unwrap_or_default();
    let digest = canonical_request_digest(
        kind,
        start_date,
        end_date,
        reason,
        file_name,
        file_type,
        &file_sha256,
    )?;

    let mut bearer = current_token(app).await;
    let mut refreshed = false;

    loop {
        let signed = auth::sign_request(app, auth::ACTION_REQUEST_CREATE, &digest)?;
        let headers = vec![
            ("X-Device-Timestamp", signed.timestamp.to_string()),
            ("X-Device-Nonce", signed.nonce),
            ("X-Device-Signature", signed.signature),
        ];
        let form = build_form(
            kind, start_date, end_date, reason, file_name, file_type, file_bytes,
        )?;
        let (status, raw) =
            send_multipart("/attendance-requests", bearer.as_deref(), form, &headers).await?;

        if status == 401
            && !refreshed
            && is_unauthorized(&raw)
            && let Ok(new_token) = refresh_session(app).await
        {
            bearer = Some(new_token);
            refreshed = true;
            continue;
        }

        let data = if (200..300).contains(&status) {
            serde_json::from_value(raw.clone()).ok()
        } else {
            None
        };

        return Ok(ApiResponse { status, data, raw });
    }
}

/// A downloaded file. Bytes stay bytes: proof files are PDFs and photos, so
/// decoding the response as text would corrupt them.
pub struct FileResponse {
    pub status: u16,
    pub content_type: Option<String>,
    pub bytes: Vec<u8>,
}

/// Fetches a file endpoint as raw bytes. Non-2xx responses still return their
/// body so the WebView can show the JSON error the backend sent.
pub async fn download_file(app: &AppHandle, path: &str) -> Result<FileResponse, String> {
    let mut bearer = current_token(app).await;
    let mut refreshed = false;

    loop {
        let url = format!("{}{}", api_base(), path);
        let mut request = http().request(Method::GET, &url);
        if let Some(token) = bearer.as_deref().filter(|token| !token.trim().is_empty()) {
            request = request.bearer_auth(token);
        }

        let response = request.send().await.map_err(|e| {
            log::error!("[api] GET {} download failed: {:?}", url, e);
            e.to_string()
        })?;
        let status = response.status().as_u16();
        let content_type = response
            .headers()
            .get(reqwest::header::CONTENT_TYPE)
            .and_then(|value| value.to_str().ok())
            .map(str::to_string);
        let bytes = response.bytes().await.map_err(|e| {
            log::error!("[api] GET {} download body read failed: {:?}", url, e);
            e.to_string()
        })?;

        if status == 401 && !refreshed {
            let raw: Value = serde_json::from_slice(&bytes).unwrap_or(Value::Null);
            if is_unauthorized(&raw) {
                if let Ok(new_token) = refresh_session(app).await {
                    bearer = Some(new_token);
                    refreshed = true;
                    continue;
                }
            }
        }

        return Ok(FileResponse {
            status,
            content_type,
            bytes: bytes.to_vec(),
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn canonical_json_keeps_the_server_field_order() {
        let canonical = CanonicalRequest {
            kind: "excused",
            start_date: "2026-12-05",
            end_date: "2026-12-06",
            reason: "Sakit demam",
            file_name: "surat.pdf",
            file_type: "application/pdf",
            file_sha256: "abc",
        };

        assert_eq!(
            serde_json::to_string(&canonical).unwrap(),
            "{\"kind\":\"excused\",\"start_date\":\"2026-12-05\",\"end_date\":\"2026-12-06\",\"reason\":\"Sakit demam\",\"file_name\":\"surat.pdf\",\"file_type\":\"application/pdf\",\"file_sha256\":\"abc\"}"
        );
    }
}
