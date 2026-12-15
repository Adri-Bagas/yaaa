# Sequence Diagram — Interaksi Antar Objek (OOP)

Dokumen ini menggambarkan *message passing* antar objek secara kronologis pada 3 alur utama di **yaaa (HadirKu)**.

---

## 1. Login, Device Binding & Challenge-Response (Ed25519)

```mermaid
sequenceDiagram
  autonumber
  actor User as Pengguna
  participant UI as login/+page.svelte
  participant Client as ApiClient & Transport
  participant Rust as Tauri Rust (client.rs / auth.rs)
  participant Ctrl as AuthController
  participant Svc as Auth::*Service
  participant Redis as Helpers::TokenStore (Redis)
  participant DB as PostgreSQL (User / Device)

  User->>UI: Masukkan email & password
  UI->>Client: client.login(email, password)
  Client->>Rust: invoke("login_and_enroll")
  Rust->>Rust: load_or_create_identity() (Ed25519)
  Rust->>Ctrl: POST /api/auth/login {email, password, uid}
  Ctrl->>Svc: Auth::LoginService.call(...)
  Svc->>DB: User.active + check_password (BCrypt)
  Svc->>DB: Cek Device.active milik user

  alt Belum punya perangkat (Enroll)
    Svc->>Redis: issue_enrollment(user.id)
    Svc-->>Ctrl: 202 {status: enroll_required, enrollment_token}
    Ctrl-->>Rust: 202 enrollment_token
    Rust->>Ctrl: POST /api/auth/devices {device_id, public_key}
    Ctrl->>Svc: Auth::EnrollService.call(...)
    Svc->>Redis: consume_enrollment(token)
    Svc->>DB: Device.create & update last_login_at
    Svc-->>Ctrl: 201 {token: JWT}
  else Perangkat sudah terdaftar (Challenge)
    Svc->>Redis: store_challenge(device.uid, user.id) -> nonce
    Svc-->>Ctrl: 202 {status: challenge_required, nonce}
    Ctrl-->>Rust: 202 nonce
    Rust->>Rust: sign_challenge("nonce:device_id:ts")
    Rust->>Ctrl: POST /api/auth/verify {device_id, ts, signature}
    Ctrl->>Svc: Auth::VerifyDeviceService.call(...)
    Svc->>Redis: consume_challenge(device_id)
    Svc->>DB: Verifikasi Ed25519 dgn device.public_key
    Svc-->>Ctrl: 200 {token: JWT}
  else Terdaftar di perangkat lain
    Svc-->>Ctrl: 409 device_not_registered
  end

  Ctrl-->>Rust: JWT Token
  Rust->>Rust: save_token() (Keyring)
  Rust-->>Client: AuthOutcome OK
  Client->>Ctrl: GET /api/users/me (Bearer JWT)
  Ctrl-->>Client: Profil User + Roles
  Client-->>UI: Session tersimpan, redirect sesuai role
```

---

## 2. Presensi Siswa (Check-In + Signed Request + Geofence)

```mermaid
sequenceDiagram
  autonumber
  actor Siswa
  participant UI as presensi/[id]/+page.svelte
  participant Rust as Tauri Rust (client.rs / auth.rs)
  participant MW as Middleware::Authenticate
  participant Ctrl as AttendanceController
  participant Sig as Helpers::RequestSignature
  participant Svc as Attendances::CheckInService
  participant Win as AttendanceWindow
  participant Geo as RoomGeoCache / Geofence
  participant DB as PostgreSQL

  Siswa->>UI: Tap Check-In (GPS lat, lon, accuracy)
  UI->>Rust: api_call(POST, /attendances, body)
  Rust->>Rust: SHA256(body) + Ed25519 sign headers
  Rust->>MW: POST /api/attendances (Bearer JWT + X-Device-*)
  MW->>Ctrl: Set auth.user & auth.device
  Ctrl->>Ctrl: authorize!("student")
  Ctrl->>Sig: verify(device, action, ts, nonce, sig, digest)
  Sig-->>Ctrl: Valid (nonce diklaim di Redis)

  Ctrl->>Svc: CheckInService.call(user, schedule_id, lat, lon, acc)
  Svc->>DB: Cek student, schedule aktif, & enrollment grup
  Svc->>Win: AttendanceWindow.for(date, start, end, now)
  Win-->>Svc: open? == true, status ("present" / "late")
  Svc->>DB: Cek belum ada Attendance aktif hari ini

  Svc->>Geo: RoomGeoCache.inside?(room_id, lat, lon, acc)
  alt Cache miss / Redis unavailable
    Svc->>Geo: Geofence.check(room_lat, room_lon, radius, ...)
  end
  Geo-->>Svc: :inside (atau :no_location)

  Svc->>DB: Attendance.create(attributes)
  DB-->>Svc: Attendance record
  Svc-->>Ctrl: Service::Result(success: true, status: 201)
  Ctrl-->>UI: 201 AttendanceSerializer JSON
  UI-->>Siswa: Tampilkan status Hadir / Terlambat
```

---

## 3. Pengajuan Izin/Sakit & Persetujuan Guru

```mermaid
sequenceDiagram
  autonumber
  actor Siswa
  actor Guru
  participant CtrlReq as AttendanceRequestController
  participant SvcReq as RequestCreateService
  participant Store as RequestFileStore
  participant CtrlRev as RequestReviewController
  participant SvcApp as ApproveRequestService
  participant Scope as Helpers::AccessScope
  participant Plan as RequestReviewPlan
  participant DB as PostgreSQL
  participant Comms as CommsEventEmitter <<comms>>

  Note over Siswa,Comms: Tahap 1 — Siswa Mengajukan Izin/Sakit
  Siswa->>CtrlReq: POST /api/attendance-requests (multipart + signed)
  CtrlReq->>SvcReq: RequestCreateService.call(user, params)
  SvcReq->>Store: save(upload) (cek <= 5MB & tipe)
  Store-->>SvcReq: basename file
  SvcReq->>DB: RequestAttendance.create(request_status: "on_review")
  SvcReq--)Comms: emit("request.created")
  SvcReq-->>CtrlReq: 201 RequestAttendance
  CtrlReq-->>Siswa: Pengajuan tercatat (Menunggu review)

  Note over Guru,Comms: Tahap 2 — Guru Menyetujui Pengajuan
  Guru->>CtrlRev: POST /api/teacher/requests/:id/approve
  CtrlRev->>SvcApp: ApproveRequestService.call(user, request_id)
  SvcApp->>Scope: AccessScope.new(user) -> teacher? & reviews_group?
  SvcApp->>DB: BEGIN TRANSACTION & SELECT ... FOR UPDATE
  SvcApp->>Plan: RequestReviewPlan.for(lessons, existing)
  Plan-->>SvcApp: daftar slot insert vs overwrite absent
  SvcApp->>DB: Insert Attendance baru & overwrite absent + AttendanceCorrection
  SvcApp->>DB: Update RequestAttendance (request_status: "accepted") & COMMIT
  SvcApp--)Comms: emit("request.closed")
  SvcApp-->>CtrlRev: 200 {request, written, kept}
  CtrlRev-->>Guru: Pengajuan disetujui
```
