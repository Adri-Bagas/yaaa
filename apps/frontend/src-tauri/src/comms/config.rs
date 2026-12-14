use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CommsServerConfig {
    pub tcp_addr: String,
    pub udp_addr: Option<String>,
}

impl Default for CommsServerConfig {
    fn default() -> Self {
        let tcp_addr = std::env::var("YAAA_COMMS_ADDR")
            .ok()
            .map(|s| s.trim().to_string())
            .filter(|s| !s.is_empty())
            .or_else(|| option_env!("YAAA_COMMS_ADDR").map(|s| s.trim().to_string()).filter(|s| !s.is_empty()))
            .unwrap_or_else(|| "127.0.0.1:9000".to_string());

        let udp_raw = match std::env::var("YAAA_COMMS_UDP_ADDR") {
            Ok(v) => Some(v),
            Err(_) => option_env!("YAAA_COMMS_UDP_ADDR").map(|s| s.to_string()),
        };

        let udp_addr = match udp_raw {
            Some(v) => {
                let trimmed = v.trim().to_string();
                if trimmed.is_empty() { None } else { Some(trimmed) }
            }
            None => Some("127.0.0.1:9001".to_string()),
        };

        Self { tcp_addr, udp_addr }
    }
}

pub fn client_type() -> &'static str {
    if cfg!(target_os = "android") {
        "android"
    } else if cfg!(target_os = "ios") {
        "ios"
    } else {
        "desktop"
    }
}
