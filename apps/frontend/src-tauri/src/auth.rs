use base64::{
    Engine as _,
    engine::general_purpose::{STANDARD as B64, URL_SAFE_NO_PAD},
};
use ed25519_dalek::{Signer, SigningKey};
#[cfg(not(target_os = "android"))]
use keyring::Entry;
use rand::RngCore;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::{
    fs,
    path::PathBuf,
    time::{SystemTime, UNIX_EPOCH},
};
use tauri::{AppHandle, Manager};
use uuid::Uuid;

#[cfg(not(target_os = "android"))]
const KEYRING_SERVICE: &str = "id.app.yaaa";
#[cfg(not(target_os = "android"))]
const KEYRING_USER: &str = "device_identity";

/// Hidden by name on Unix, Android, macOS and iOS; on Windows the file also
/// gets `FILE_ATTRIBUTE_HIDDEN`. A hidden file is still just obfuscation, so the
/// 0600 mode and the app sandbox are what actually protect it.
const IDENTITY_FILE: &str = ".device_key.json";
/// Name used before the file became hidden; migrated on first read.
const LEGACY_IDENTITY_FILE: &str = "device_key.json";

/// Version tag for the signed student-write payload.
pub const REQUEST_VERSION: &str = "yaaa-request-v1";
pub const ACTION_CHECK_IN: &str = "attendance.check_in";
pub const ACTION_REQUEST_CREATE: &str = "attendance_request.create";

/// Stored in the OS keyring where one exists, with a 0600 JSON file as the
/// fallback (headless Linux) and as the only store on Android, whose keyring
/// backend is an in-memory mock. The private key never leaves Rust.
#[derive(Serialize, Deserialize, Clone, Default)]
struct StoredIdentity {
    device_id: String,
    secret_key_b64: String,
    /// Cached JWT so a restart can restore the session without the password.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    token: Option<String>,
}

#[derive(Serialize, Clone)]
pub struct EnrollmentPayload {
    pub device_id: String,
    pub public_key: String,
    pub device_name: String,
}

#[derive(Serialize, Clone)]
pub struct SignedChallenge {
    pub device_id: String,
    pub timestamp: u64,
    pub signature: String,
}

#[derive(Serialize, Clone)]
pub struct SignedRequest {
    pub timestamp: u64,
    pub nonce: String,
    pub signature: String,
}

fn fallback_file_path(app: &AppHandle) -> Result<PathBuf, String> {
    let dir = app.path().app_data_dir().map_err(|e| e.to_string())?;
    fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    Ok(dir.join(IDENTITY_FILE))
}

#[cfg(not(target_os = "android"))]
fn read_keyring() -> Option<StoredIdentity> {
    let entry = Entry::new(KEYRING_SERVICE, KEYRING_USER).ok()?;
    let raw = entry.get_password().ok()?;
    serde_json::from_str(&raw).ok()
}

#[cfg(not(target_os = "android"))]
fn write_keyring(identity: &StoredIdentity) -> Result<(), String> {
    let entry = Entry::new(KEYRING_SERVICE, KEYRING_USER).map_err(|e| e.to_string())?;
    let json = serde_json::to_string(identity).map_err(|e| e.to_string())?;
    entry.set_password(&json).map_err(|e| e.to_string())
}

fn read_fallback_file(app: &AppHandle) -> Option<StoredIdentity> {
    let path = fallback_file_path(app).ok()?;
    let raw = match fs::read_to_string(&path) {
        Ok(raw) => raw,
        Err(_) => {
            // Older builds used a visible name; move it under the hidden name once.
            let legacy = path.with_file_name(LEGACY_IDENTITY_FILE);
            let raw = fs::read_to_string(&legacy).ok()?;
            let _ = fs::rename(&legacy, &path);
            hide_file(&path);
            raw
        }
    };
    serde_json::from_str(&raw).ok()
}

#[cfg(windows)]
fn hide_file(path: &std::path::Path) {
    use std::os::windows::ffi::OsStrExt;
    use windows_sys::Win32::Storage::FileSystem::{
        FILE_ATTRIBUTE_HIDDEN, GetFileAttributesW, INVALID_FILE_ATTRIBUTES, SetFileAttributesW,
    };

    let wide: Vec<u16> = path.as_os_str().encode_wide().chain(Some(0)).collect();
    // SAFETY: `wide` is a valid NUL-terminated UTF-16 path that outlives both calls.
    unsafe {
        let attributes = GetFileAttributesW(wide.as_ptr());
        if attributes != INVALID_FILE_ATTRIBUTES {
            let _ = SetFileAttributesW(wide.as_ptr(), attributes | FILE_ATTRIBUTE_HIDDEN);
        }
    }
}

#[cfg(not(windows))]
fn hide_file(_path: &std::path::Path) {
    // A leading dot hides the file in listings on Unix, Android, macOS and iOS.
}

fn write_fallback_file(app: &AppHandle, identity: &StoredIdentity) -> Result<(), String> {
    let path = fallback_file_path(app)?;
    let json = serde_json::to_string_pretty(identity).map_err(|e| e.to_string())?;
    fs::write(&path, json).map_err(|e| e.to_string())?;

    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        let _ = fs::set_permissions(&path, fs::Permissions::from_mode(0o600));
    }
    hide_file(&path);

    // Drop the pre-dotfile copy once the hidden file has been written.
    let legacy = path.with_file_name(LEGACY_IDENTITY_FILE);
    if legacy.exists() {
        let _ = fs::remove_file(&legacy);
    }

    Ok(())
}

fn read_identity(app: &AppHandle) -> Option<StoredIdentity> {
    // Android has no keyring backend; `keyring` silently uses an in-memory
    // mock there, so the file is the only store that survives a restart.
    #[cfg(not(target_os = "android"))]
    {
        if let Some(identity) = read_keyring() {
            return Some(identity);
        }
    }

    let identity = read_fallback_file(app)?;
    #[cfg(not(target_os = "android"))]
    {
        // Promote the fallback into the keyring when one becomes available.
        let _ = write_keyring(&identity);
    }
    Some(identity)
}

fn write_identity(app: &AppHandle, identity: &StoredIdentity) -> Result<(), String> {
    #[cfg(not(target_os = "android"))]
    {
        if write_keyring(identity).is_ok() {
            return Ok(());
        }
    }

    // Secret Service is missing or locked, or this is Android: use the 0600 file.
    write_fallback_file(app, identity)
}

fn load_or_create_identity(app: &AppHandle) -> Result<(StoredIdentity, SigningKey), String> {
    let identity = match read_identity(app) {
        Some(identity) if !identity.device_id.is_empty() && !identity.secret_key_b64.is_empty() => {
            identity
        }
        _ => {
            let mut rng = rand::rngs::OsRng;
            let signing_key = SigningKey::generate(&mut rng);
            let identity = StoredIdentity {
                device_id: Uuid::new_v4().to_string(),
                secret_key_b64: B64.encode(signing_key.to_bytes()),
                token: None,
            };
            write_identity(app, &identity)?;
            identity
        }
    };

    let bytes = B64
        .decode(&identity.secret_key_b64)
        .map_err(|e| e.to_string())?;
    let arr: [u8; 32] = bytes
        .try_into()
        .map_err(|_| "invalid_secret_key_length".to_string())?;

    Ok((identity, SigningKey::from_bytes(&arr)))
}

fn now_seconds() -> Result<u64, String> {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .map_err(|e| e.to_string())
}

pub fn device_id(app: &AppHandle) -> Result<String, String> {
    Ok(load_or_create_identity(app)?.0.device_id)
}

pub fn build_enrollment_payload(
    app: &AppHandle,
    device_name: String,
) -> Result<EnrollmentPayload, String> {
    let (identity, signing_key) = load_or_create_identity(app)?;
    let public_key = B64.encode(signing_key.verifying_key().to_bytes());

    Ok(EnrollmentPayload {
        device_id: identity.device_id,
        public_key,
        device_name,
    })
}

/// Signs the backend's login challenge payload: `<nonce>:<device_id>:<timestamp>`.
pub fn sign_challenge(app: &AppHandle, nonce: &str) -> Result<SignedChallenge, String> {
    let (identity, signing_key) = load_or_create_identity(app)?;
    let timestamp = now_seconds()?;
    let payload = format!("{}:{}:{}", nonce, identity.device_id, timestamp);
    let signature = signing_key.sign(payload.as_bytes());

    Ok(SignedChallenge {
        device_id: identity.device_id,
        timestamp,
        signature: B64.encode(signature.to_bytes()),
    })
}

/// Canonical payload for a signed student write:
/// `yaaa-request-v1\nPOST\n<action>\n<device_id>\n<timestamp>\n<nonce>\n<content_sha256>`.
pub fn request_payload(
    device_id: &str,
    action: &str,
    timestamp: u64,
    nonce: &str,
    content_digest: &str,
) -> String {
    let timestamp = timestamp.to_string();
    [
        REQUEST_VERSION,
        "POST",
        action,
        device_id,
        timestamp.as_str(),
        nonce,
        content_digest,
    ]
    .join("\n")
}

pub fn sign_request(
    app: &AppHandle,
    action: &str,
    content_digest: &str,
) -> Result<SignedRequest, String> {
    let (identity, signing_key) = load_or_create_identity(app)?;
    let timestamp = now_seconds()?;

    // 24 random bytes -> 32 base64url chars, inside the server's 16..=128
    // [A-Za-z0-9_-] nonce rule.
    let mut nonce_bytes = [0u8; 24];
    let mut rng = rand::rngs::OsRng;
    rng.fill_bytes(&mut nonce_bytes);
    let nonce = URL_SAFE_NO_PAD.encode(nonce_bytes);

    let payload = request_payload(
        &identity.device_id,
        action,
        timestamp,
        &nonce,
        content_digest,
    );
    let signature = signing_key.sign(payload.as_bytes());

    Ok(SignedRequest {
        timestamp,
        nonce,
        signature: B64.encode(signature.to_bytes()),
    })
}

pub fn sha256_hex(bytes: &[u8]) -> String {
    let digest = Sha256::digest(bytes);
    let mut out = String::with_capacity(digest.len() * 2);
    for byte in digest {
        use std::fmt::Write as _;
        let _ = write!(&mut out, "{:02x}", byte);
    }
    out
}

pub fn save_token(app: &AppHandle, token: &str) -> Result<(), String> {
    let (mut identity, _) = load_or_create_identity(app)?;
    identity.token = Some(token.to_string());
    write_identity(app, &identity)
}

pub fn load_token(app: &AppHandle) -> Option<String> {
    read_identity(app)
        .and_then(|identity| identity.token)
        .filter(|token| !token.trim().is_empty())
}

pub fn clear_token(app: &AppHandle) -> Result<(), String> {
    match read_identity(app) {
        Some(mut identity) => {
            identity.token = None;
            write_identity(app, &identity)
        }
        None => Ok(()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn request_payload_matches_the_server_contract() {
        assert_eq!(
            request_payload(
                "device-1",
                ACTION_CHECK_IN,
                1_700_000_000,
                "abcdefghijklmnop",
                "digest"
            ),
            "yaaa-request-v1\nPOST\nattendance.check_in\ndevice-1\n1700000000\nabcdefghijklmnop\ndigest"
        );
    }

    #[test]
    fn sha256_hex_is_lowercase() {
        assert_eq!(
            sha256_hex(b"abc"),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        );
    }
}
