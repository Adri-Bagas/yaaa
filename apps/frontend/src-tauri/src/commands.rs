use crate::{
    auth,
    client::{self, ApiResponse},
    comms::SharedCommsState,
    state::{Credentials, SharedAuthState},
};
use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use reqwest::Method;
use serde::Serialize;
use serde_json::{Value, json};
use tauri::{AppHandle, State};

/// The WebView calls this with `{ email, password, deviceName }`.
/// On success the JWT is stored in memory (and cached for restart) and the
/// password is kept in memory only, for a same-session refresh.
#[tauri::command]
pub async fn login_and_enroll(
    app: AppHandle,
    state: State<'_, SharedAuthState>,
    email: String,
    password: String,
    device_name: String,
) -> Result<ApiResponse<Value>, String> {
    let email = email.trim().to_lowercase();
    let outcome = client::login_flow(&app, &email, &password, &device_name).await?;

    if (200..300).contains(&outcome.status) {
        let token = outcome
            .raw
            .get("token")
            .and_then(Value::as_str)
            .ok_or_else(|| "missing_token".to_string())?
            .to_string();

        {
            let mut guard = state.lock().await;
            guard.access_token = Some(token);
            guard.credentials = Some(Credentials { email, password });
        }

        let data = json!({ "authenticated": true });
        return Ok(ApiResponse {
            status: 200,
            data: Some(data.clone()),
            raw: data,
        });
    }

    Ok(ApiResponse {
        status: outcome.status,
        data: None,
        raw: outcome.raw,
    })
}

/// Restores a cached JWT after an app restart by validating it against
/// `GET /users/me`. Without the password the backend cannot mint a new JWT,
/// so an expired token sends the user back to the login screen.
#[tauri::command]
pub async fn restore_session(app: AppHandle, state: State<'_, SharedAuthState>) -> Result<bool, String> {
    let Some(token) = auth::load_token(&app) else {
        return Ok(false);
    };

    match client::validate_token(&token).await {
        Ok(true) => {
            state.lock().await.access_token = Some(token);
            Ok(true)
        }
        Ok(false) => {
            state.lock().await.access_token = None;
            let _ = auth::clear_token(&app);
            Ok(false)
        }
        Err(_) => Ok(false),
    }
}

#[tauri::command]
pub async fn logout(
    app: AppHandle,
    state: State<'_, SharedAuthState>,
    comms: State<'_, SharedCommsState>,
) -> Result<(), String> {
    comms.disconnect().await;
    {
        let mut guard = state.lock().await;
        guard.access_token = None;
        guard.credentials = None;
    }

    auth::clear_token(&app)
}

/// Generic JSON bridge. `POST /attendances` is signed automatically.
#[tauri::command]
pub async fn api_call(
    app: AppHandle,
    method: String,
    path: String,
    body: Option<Value>,
) -> Result<ApiResponse<Value>, String> {
    let method: Method = method
        .to_uppercase()
        .parse()
        .map_err(|_| "invalid_http_method".to_string())?;

    client::request::<Value, Value>(&app, method, &path, body.as_ref(), None, true).await
}

/// Signed multipart bridge for `POST /attendance-requests`.
///
/// The WebView calls this with camelCase keys:
/// `{ kind, startDate, endDate?, reason, fileName?, fileType?, fileBase64? }`.
/// The file is base64 because a WebView `File` has no filesystem path.
#[tauri::command]
#[allow(clippy::too_many_arguments)]
pub async fn submit_attendance_request(
    app: AppHandle,
    kind: String,
    start_date: String,
    end_date: Option<String>,
    reason: String,
    file_name: Option<String>,
    file_type: Option<String>,
    file_base64: Option<String>,
) -> Result<ApiResponse<Value>, String> {
    let file_bytes = match file_base64.filter(|value| !value.is_empty()) {
        Some(value) => Some(B64.decode(value).map_err(|e| e.to_string())?),
        None => None,
    };

    if let Some(bytes) = file_bytes.as_ref() {
        // TECH DEBT(configs): keep in sync with
        // Attendances::RequestFileStore::MAX_BYTES on the backend.
        if bytes.len() > 5 * 1024 * 1024 {
            return Ok(ApiResponse {
                status: 413,
                data: None,
                raw: json!({ "errors": ["file_too_large"] }),
            });
        }
    }

    client::submit_attendance_request(
        &app,
        &kind,
        &start_date,
        end_date.as_deref().unwrap_or(""),
        &reason,
        file_name.as_deref().unwrap_or(""),
        file_type.as_deref().unwrap_or(""),
        file_bytes.as_deref(),
    )
    .await
}

/// The reply for a binary download. `file_base64` is null when the backend
/// answered with JSON (an error), so the WebView can show the message.
#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct DownloadReply {
    pub status: u16,
    pub content_type: Option<String>,
    pub file_base64: Option<String>,
    pub body: Value,
}

/// Downloads proof files and CSV exports as bytes. A text reply would corrupt
/// a PDF or a photo, so the bytes cross the bridge base64-encoded.
#[tauri::command]
pub async fn download_file(app: AppHandle, path: String) -> Result<DownloadReply, String> {
    let response = client::download_file(&app, &path).await?;

    if !(200..300).contains(&response.status) {
        let body = serde_json::from_slice(&response.bytes).unwrap_or_else(|_| {
            json!({ "errors": [String::from_utf8_lossy(&response.bytes).to_string()] })
        });
        return Ok(DownloadReply {
            status: response.status,
            content_type: response.content_type,
            file_base64: None,
            body,
        });
    }

    Ok(DownloadReply {
        status: response.status,
        content_type: response.content_type,
        file_base64: Some(B64.encode(&response.bytes)),
        body: Value::Null,
    })
}
