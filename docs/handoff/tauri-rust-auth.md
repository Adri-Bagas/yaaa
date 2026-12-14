# Tauri Rust auth handoff

Context: this covers the **Rust side only** (`apps/frontend/src-tauri`). The
Svelte/TypeScript client is implemented separately. The private key never
enters the WebView; Rust does all Ed25519 signing.

## Participants

| Participant | Meaning |
|---|---|
| WebView (Svelte) | Calls Tauri commands via `invoke` |
| Rust command layer | `src-tauri/src/commands.rs` |
| `auth.rs` | Key storage, Ed25519 keygen/signing, token cache |
| OS keyring / 0600 file | `keyring` (Secret Service / Keychain / Credential Manager), fallback `app_data_dir/device_key.json` with `0600` |
| Roda backend | `apps/backend` |

## 1. Login and enrollment

```mermaid
sequenceDiagram
    autonumber
    participant W as WebView (Svelte)
    participant C as Rust command layer
    participant A as auth.rs
    participant K as OS keyring / 0600 file
    participant B as Roda backend

    W->>C: login_and_enroll(email, password, deviceName)
    C->>A: load_or_create_identity()
    A->>K: read device_id + private key
    alt no identity yet
        A->>A: generate Ed25519 keypair + UUID device_id
        A->>K: write StoredIdentity
    end
    A-->>C: device_id + SigningKey

    C->>B: POST /auth/login {email, password, uid}
    alt no bound device yet
        B-->>C: 202 {status: enroll_required, enrollment_token}
        C->>A: build_enrollment_payload()
        A-->>C: {device_id, public_key, device_name}
        C->>B: POST /auth/devices (Bearer enrollment_token)
        B-->>C: 201 {token, device_uid}
        C->>A: save_token(token)
        A->>K: write token into StoredIdentity
    else device already bound
        B-->>C: 202 {status: challenge_required, nonce}
        C->>A: sign_challenge(nonce)
        Note right of A: signs "nonce:device_id:timestamp"
        A-->>C: {device_id, timestamp, signature}
        C->>B: POST /auth/verify {device_id, timestamp, signature}
        B-->>C: 200 {token}
        C->>A: save_token(token)
        A->>K: write token into StoredIdentity
    end

    C->>C: AuthState.access_token = token
    C->>C: AuthState.credentials = (email, password) [memory only]
    C-->>W: {status: 200, data: {authenticated: true}}
```

## 2. Restart, restore session, and 401 refresh

```mermaid
sequenceDiagram
    autonumber
    participant W as WebView
    participant C as Rust command layer
    participant A as auth.rs
    participant K as OS keyring / 0600 file
    participant B as Roda backend

    Note over W,C: App restart
    W->>C: restore_session()
    C->>A: load_token()
    A->>K: read StoredIdentity.token
    alt token exists
        A-->>C: token
        C->>B: GET /users/me (Bearer token)
        alt 200 OK
            B-->>C: user
            C->>C: access_token = token
            C-->>W: true
        else 401 / invalid
            C->>A: clear_token()
            A->>K: remove token
            C-->>W: false -> login screen
        end
    else no token
        A-->>C: None
        C-->>W: false -> login screen
    end

    Note over W,B: Later API call
    W->>C: api_call(method, path, body)
    C->>B: request with Bearer access_token
    B-->>C: response
    alt 401 and error == "unauthorized" and credentials in memory
        C->>A: login_flow(email, password)
        A-->>C: new token
        C->>B: replay once with new JWT
        B-->>C: response
    end
    C-->>W: ApiResponse {status, data, raw}
```

## 3. Signed student writes

```mermaid
sequenceDiagram
    autonumber
    participant W as WebView
    participant C as Rust client
    participant A as auth.rs
    participant B as Roda backend

    rect rgb(35, 57, 79)
    Note over W,B: Check-in (JSON)
    W->>C: api_call("POST", "/attendances", body)
    C->>C: body_bytes = exact JSON bytes
    C->>A: sha256_hex(body_bytes)
    A-->>C: content_sha256
    C->>A: sign_request("attendance.check_in", digest)
    A-->>C: timestamp, nonce, signature
    C->>B: POST /attendances with Bearer + X-Device-Timestamp/Nonce/Signature
    B-->>C: response
    C-->>W: ApiResponse
    end

    rect rgb(52, 83, 52)
    Note over W,B: Excused/sick request (multipart)
    W->>C: submit_attendance_request(fields, fileBase64)
    C->>C: decode file, sha256(file)
    C->>A: canonical_request_digest(fields + file hash)
    A-->>C: content_sha256
    C->>A: sign_request("attendance_request.create", digest)
    A-->>C: timestamp, nonce, signature
    C->>B: POST /attendance-requests with Bearer + X-Device-* + multipart
    B-->>C: response
    C-->>W: ApiResponse
    end
```

## Key points

- The WebView never sees the private key. Rust generates and stores it.
- Login uses the backend's real flow:
  - `POST /auth/login` with `uid` -> `enroll_required` or `challenge_required`
  - enrollment returns the JWT directly from `POST /auth/devices`
  - challenge signing is `nonce:device_id:timestamp`, then `POST /auth/verify`
- The JWT lives in `AuthState` for requests **and** is cached in the keyring
  (or `0600` fallback file) so `restore_session` works after an app restart.
- The password is kept **in memory only**, and only so a `401 unauthorized` can
  repeat the login flow. It is cleared on logout.
- `POST /attendances` is signed automatically by `api_call`.
- `POST /attendance-requests` is multipart, so it uses the dedicated
  `submit_attendance_request` command (file arrives as base64).
- On a 401 from a signed write, the request is re-signed with a **new**
  timestamp and nonce before replay, because the first nonce may already be
  claimed.

## Commands exposed to the Svelte side

```text
login_and_enroll { email, password, deviceName }
restore_session
logout
api_call { method, path, body }
submit_attendance_request {
  kind, startDate, endDate?, reason, fileName?, fileType?, fileBase64?
}
download_file { path }
```

Tauri maps camelCase JS keys to the Rust snake_case parameters.

## Svelte side

State and requests are classes under `apps/frontend/src/lib`:

| Class | File | Role |
|---|---|---|
| `Session` | `session.svelte.ts` | Signed-in user (`$state`). The local preview also keeps the JWT; in desktop and mobile builds the JWT stays in Rust |
| `Transport` (abstract) | `transport.ts` | How a request reaches the backend: `send`, `download`, `login`, `logout` |
| `HttpTransport` | `transport.ts` | Local preview only: `fetch` plus WebCrypto device login (`device-login.ts`) |
| `TauriTransport` | `transport.ts` | Tauri app: every request goes through `invoke` (`api_call`, `submit_attendance_request`, `login_and_enroll`, `logout`, `restore_session`), so no CORS |
| `ApiClient` | `api.ts` | One door for pages: error handling, 401 clears the session, `login`/`me`/`logout` |
| `Theme`, `Onboarding` | `theme.svelte.ts`, `onboarding.ts` | Device preferences |

`api.ts` picks `TauriTransport` when `window.__TAURI_INTERNALS__` exists. Pages keep calling `api()`, `apiBlob()` and `getMe()`.

CSV exports and proof files use `download_file`, which returns bytes base64-encoded so the WebView gets an intact `Blob`. JSON requests still go through `api_call` as text.
