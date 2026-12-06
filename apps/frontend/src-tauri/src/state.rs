use tokio::sync::Mutex;

/// Credentials kept only in memory for the lifetime of the process.
/// They are never persisted; they exist so an expired JWT can be refreshed
/// with the real login -> challenge -> verify flow.
#[derive(Clone, Debug, Default)]
pub struct Credentials {
    pub email: String,
    pub password: String,
}

#[derive(Default)]
pub struct AuthState {
    pub access_token: Option<String>,
    pub credentials: Option<Credentials>,
}

pub type SharedAuthState = Mutex<AuthState>;
