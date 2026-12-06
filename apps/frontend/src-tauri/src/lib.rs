mod auth;
mod client;
mod commands;
mod state;

use state::SharedAuthState;

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_opener::init())
        .manage(SharedAuthState::default())
        .invoke_handler(tauri::generate_handler![
            commands::login_and_enroll,
            commands::restore_session,
            commands::logout,
            commands::api_call,
            commands::submit_attendance_request,
        ])
        .run(tauri::generate_context!())
        .expect("error while running tauri application");
}
