use serde::{Deserialize, Serialize};
use serde_json::Value;
use tauri::AppHandle;
use tauri_plugin_notification::NotificationExt;

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct LocalNotifPrefs {
    pub teaching_dnd: bool,
    pub quiet_enabled: bool,
    pub quiet_start: String,
    pub quiet_end: String,
}

impl Default for LocalNotifPrefs {
    fn default() -> Self {
        Self {
            teaching_dnd: false,
            quiet_enabled: false,
            quiet_start: "16:00".to_string(),
            quiet_end: "06:30".to_string(),
        }
    }
}

/// Fires an OS-level notification only for Tier-1 alerts, respecting Desktop Teaching DND
/// and using lock-screen-safe `safe_preview` text.
pub fn dispatch_os_notification(app: &AppHandle, payload: &Value, prefs: &LocalNotifPrefs) {
    let tier = payload.get("tier").and_then(Value::as_i64).unwrap_or(2);
    if tier != 1 {
        return;
    }
    if prefs.teaching_dnd {
        return;
    }

    let title = payload
        .get("title")
        .and_then(Value::as_str)
        .unwrap_or("HadirKu");
    let body = payload
        .get("safe_preview")
        .and_then(Value::as_str)
        .unwrap_or("Ada pembaruan baru di HadirKu");

    if let Err(err) = app
        .notification()
        .builder()
        .title(title)
        .body(body)
        .show()
    {
        log::warn!("[comms] failed to show OS notification: {}", err);
    }
}
