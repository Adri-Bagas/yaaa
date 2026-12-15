use std::collections::HashMap;
use std::fs;
use std::path::Path;

fn parse_dotenv(path: &Path) -> HashMap<String, String> {
    let mut map = HashMap::new();
    let Ok(content) = fs::read_to_string(path) else {
        return map;
    };
    for raw_line in content.lines() {
        let line = raw_line.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let line = line.strip_prefix("export ").unwrap_or(line);
        let Some((k, v)) = line.split_once('=') else {
            continue;
        };
        let key = k.trim();
        if key.is_empty() {
            continue;
        }
        let mut val = v.trim().to_string();
        if val.len() >= 2
            && ((val.starts_with('"') && val.ends_with('"'))
                || (val.starts_with('\'') && val.ends_with('\'')))
        {
            val = val[1..val.len() - 1].to_string();
        }
        map.insert(key.to_string(), val);
    }
    map
}

fn main() {
    let dotenv_path = Path::new("../.env");
    println!("cargo:rerun-if-changed=../.env");
    let dotenv = parse_dotenv(dotenv_path);

    for key in ["YAAA_API_BASE", "YAAA_COMMS_ADDR", "YAAA_COMMS_UDP_ADDR"] {
        println!("cargo:rerun-if-env-changed={key}");
        if std::env::var(key).is_err() {
            if let Some(val) = dotenv.get(key) {
                println!("cargo:rustc-env={key}={val}");
            }
        }
    }

    tauri_build::build()
}
