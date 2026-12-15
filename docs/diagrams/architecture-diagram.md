# Diagram Arsitektur Keseluruhan — yaaa (HadirKu)

Dokumen ini menggambarkan arsitektur sistem **yaaa (HadirKu)** secara menyeluruh, mulai dari layer client (Tauri + SvelteKit / preview web), Backend API (Ruby Roda + Sequel), penyimpanan utama (PostgreSQL & Redis), hingga integrasi dengan Comms Server (Go + SQLite).

> [!NOTE]
> Komponen bertanda **`<<comms>>`** adalah bagian dari mata kuliah lain (Jaringan Komputer) dan ditampilkan untuk melengkapi peta arsitektur secara keseluruhan.

---

## 1. Arsitektur Keseluruhan Sistem

```mermaid
flowchart TB
  subgraph Client["Client App (apps/frontend — Desktop / Mobile / Preview)"]
    UI["SvelteKit UI (+page.svelte, Tailwind CSS)"]
    ApiClient["ApiClient & Session"]
    HttpTr["HttpTransport (WebCrypto / fetch)\nmode preview browser"]
    TauriTr["TauriTransport\nmode desktop & Android"]

    subgraph TauriRust["Tauri Rust Core (src-tauri)"]
      RustCmd["commands.rs & client.rs\n(HTTP client + Ed25519 request signing)"]
      RustAuth["auth.rs & Keyring\n(device_id, Ed25519 keypair, JWT)"]
      RustComms["CommsManager <<comms>>\n(TCP/UDP client)"]
    end

    CommsStore["CommsStore <<comms>>"]
    UI --> ApiClient
    ApiClient --> HttpTr
    ApiClient --> TauriTr
    TauriTr -->|"Tauri IPC invoke()"| RustCmd
    RustCmd --> RustAuth
    UI -.-> CommsStore
    CommsStore -.->|"Tauri IPC <<comms>>"| RustComms
  end

  subgraph Backend["Backend API (apps/backend — Ruby, Puma, Roda, Sequel)"]
    MW["Middleware::Authenticate\n(verifikasi JWT Bearer)"]
    Roda["App & *Routes (Roda)"]
    Ctrl["Controller (verify_signed_request!, authorize!)"]
    Svc["Service Layer (Service subclasses)"]
    Domain["Domain Logic & Helpers\n(AttendanceWindow, Geofence, AccessScope, RoomGeoCache)"]
    Model["Sequel::Model & Blueprinter Serializers"]
    Emitter["Helpers::CommsEventEmitter <<comms>>"]
    Cron["Rake Task: attendance:mark_absent\n(Attendances::MarkAbsentService)"]

    MW --> Roda --> Ctrl --> Svc
    Svc --> Domain
    Svc --> Model
    Svc -.->|"setelah commit DB"| Emitter
    Cron --> Svc
  end

  subgraph DataStore["Data & Cache Utama (Docker Compose)"]
    PG[("PostgreSQL 18\n(yaaa_db: users, devices, schedules,\nattendances, request_attendances, ...)")]
    Redis[("Redis 7.4\n(yaaa:geo:rooms GEO cache,\nenrollment/challenge/nonce TTL)")]
    FileStore["Local Storage\n(bukti file izin/sakit)"]
  end

  subgraph Comms["Comms Server <<comms>> (apps/comms — Go)"]
    GoTCP["TCP Server (:9000)\n& UDP Server (:9001)"]
    GoSync["Internal Sync TCP (:9002)\n& syncer.Syncer"]
    GoHub["hub.Hub & service.Service"]
    SQLite[("SQLite (comms.db)\nvia sqlc (Queries)\n+ upload storage")]

    GoTCP --> GoHub
    GoSync --> SQLite
    GoHub --> SQLite
  end

  HttpTr -->|"HTTPS / JSON + JWT"| MW
  RustCmd -->|"HTTPS / JSON + JWT + X-Device-Signature"| MW

  Model -->|"Sequel ORM (TCP 5432)"| PG
  Domain -->|"Redis Pool (TCP 6379)"| Redis
  Svc -->|"Baca/simpan lampiran"| FileStore

  Emitter -.->|"TCP NDJSON (127.0.0.1:9002)\nfail-open"| GoSync
  GoSync -.->|"HTTP GET /api/internal/comms/snapshot"| Roda
  RustComms -.->|"Raw TCP :9000 / UDP :9001"| GoTCP
```

---

## 2. Ringkasan Tanggung Jawab Tiap Node

| Komponen | Teknologi | Peran Utama |
|---|---|---|
| **Frontend UI** | SvelteKit 5 + Tailwind CSS | Menampilkan layar (Siswa, Guru, Wali Kelas, Admin) dan validasi awal tanpa logika bisnis |
| **Tauri Rust Core** | Rust (Tauri v2, `ed25519-dalek`, `reqwest`) | Menyimpan private key perangkat & JWT, menandatangani challenge login serta request presensi |
| **Backend API** | Ruby, Roda, Sequel, Blueprinter | Autentikasi JWT & signature, RBAC (`AccessScope`), aturan bisnis di `Service`, akses DB & cache |
| **PostgreSQL** | PostgreSQL 18 | Sumber kebenaran utama data akademik, perangkat, jadwal, presensi, koreksi, dan pengajuan |
| **Redis** | Redis 7.4 | Menyimpan *one-time* token/nonce (`TokenStore`) dengan TTL serta index geospasial ruang (`RoomGeoCache`) |
| **File Storage** | Filesystem lokal | Menyimpan lampiran bukti surat izin/sakit (`RequestFileStore`, maks 5 MB) |
| **Comms Server** *(matkul lain)* | Go, SQLite (`sqlc`) | Server pesan/notifikasi TCP/UDP yang disinkronkan dari backend Ruby lewat snapshot HTTP & event TCP |
