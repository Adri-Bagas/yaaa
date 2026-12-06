use crate::{
    auth,
    client::{self, ApiResponse},
    state::{Credentials, SharedAuthState},
};
use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use reqwest::Method;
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
pub async fn restore_session(app: AppHandle, state: State<'_, SharedAuthState>) -> bool {
    let Some(token) = auth::load_token(&app) else {
        return false;
    };

    match client::validate_token(&token).await {
        Ok(true) => {
            state.lock().await.access_token = Some(token);
            true
        }
        Ok(false) => {
            state.lock().await.access_token = None;
            let _ = auth::clear_token(&app);
            false
        }
        Err(_) => false,
    }
}

#[tauri::command]
pub async fn logout(app: AppHandle, state: State<'_, SharedAuthState>) -> Result<(), String> {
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
/// The file is base64 because a browser `File` has no filesystem path.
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
