mod auth;
mod client;
mod commands;
mod comms;
mod state;

use comms::SharedCommsState;
use state::SharedAuthState;
use tauri::webview::{PermissionKind, PermissionResponse};

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_log::Builder::new().build())
        .plugin(tauri_plugin_opener::init())
        .plugin(tauri_plugin_notification::init())
        // WebView2, WKWebView and WebKitGTK deny geolocation by default when the
        // embedding app has no permission handler. Room setup and location-checked
        // check-ins need the OS location service, so allow only that permission.
        .on_permission_request(|_, request| match request {
            PermissionKind::Geolocation => PermissionResponse::Allow,
            _ => PermissionResponse::Default,
        })
        .manage(SharedAuthState::default())
        .manage(SharedCommsState::default())
        .setup(|_app| {
            tauri::async_runtime::spawn(async {
                client::check_health().await;
            });
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![
            commands::login_and_enroll,
            commands::restore_session,
            commands::logout,
            commands::api_call,
            commands::submit_attendance_request,
            commands::download_file,
            comms::comms_get_config,
            comms::comms_set_server_addrs,
            comms::comms_connect,
            comms::comms_disconnect,
            comms::comms_status,
            comms::comms_ping,
            comms::comms_request,
            comms::comms_send_typing,
            comms::comms_upload_file,
            comms::comms_download_file,
            comms::comms_save_file,
        ])
        .run(tauri::generate_context!())
        .expect("error while running tauri application");
}
