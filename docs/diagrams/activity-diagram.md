# Activity Diagram — Alur Teknikal Penting

Dokumen ini berisi **activity diagram** (dalam bentuk flowchart aksi teknikal dengan *swimlane* / subgraph per komponen) untuk alur-alur teknikal utama di sistem **yaaa (HadirKu)**.

---

## 1. Autentikasi, Device Binding & Challenge-Response (Ed25519)

Alur ini dijalankan saat pengguna masuk melalui `ApiClient.login()`, melewati `TauriTransport` (Rust `client.rs` & `auth.rs`) atau `HttpTransport` (`device-login.ts`), menuju `AuthController` dan service auth di backend.

```mermaid
flowchart TD
  Start(["Mulai: User submit email & password"]) --> LoadID["Client/Rust: Muat atau buat device_id & keypair Ed25519"]
  LoadID --> PostLogin["POST /api/auth/login {email, password, uid}"]

  subgraph Backend_Login["Backend: Auth::LoginService"]
    PostLogin --> FindUser["Cari User.active berdasarkan email & cek BCrypt"]
    FindUser -->|Salah / tidak aktif| Err401(["401 invalid_credentials"])
    FindUser -->|Cocok| CheckDev["Cek Device.active milik user"]
    CheckDev -->|Cocok dengan uid| StoreChal["TokenStore.store_challenge: simpan nonce di Redis"]
    StoreChal --> ResChal["202 challenge_required + nonce"]
    CheckDev -->|Punya device lain| Err409(["409 device_not_registered"])
    CheckDev -->|Belum punya device| StoreEnroll["TokenStore.issue_enrollment: simpan token di Redis"]
    StoreEnroll --> ResEnroll["202 enroll_required + enrollment_token"]
  end

  ResEnroll --> SignEnroll["Client/Rust: Siapkan device_id, public_key Ed25519, device_name"]
  SignEnroll --> PostEnroll["POST /api/auth/devices (Bearer enrollment_token)"]

  subgraph Backend_Enroll["Backend: Auth::EnrollService"]
    PostEnroll --> ConsumeEnroll["TokenStore.consume_enrollment dari Redis"]
    ConsumeEnroll -->|Tidak valid / expired| ErrEnroll(["401 invalid_or_expired_enrollment_token"])
    ConsumeEnroll -->|Valid| VerifyKey["Validasi Ed25519::VerifyKey & simpan Device di DB"]
    VerifyKey --> IssueJWT1["Helpers::JwtHelper.issue(user, device)"]
    IssueJWT1 --> Res201(["201 token JWT + device_uid"])
  end

  ResChal --> SignChal["Client/Rust: Tanda tangani 'nonce:device_id:timestamp' dgn private key"]
  SignChal --> PostVerify["POST /api/auth/verify {device_id, timestamp, signature}"]

  subgraph Backend_Verify["Backend: Auth::VerifyDeviceService"]
    PostVerify --> CheckSkew{"Selisih timestamp <= 30 dtk?"}
    CheckSkew -->|Tidak| ErrSkew(["401 stale_timestamp"])
    CheckSkew -->|Ya| ConsumeChal["TokenStore.consume_challenge dari Redis"]
    ConsumeChal -->|Tidak ada| ErrNonce(["401 invalid_or_expired_nonce"])
    ConsumeChal -->|Ada| VerifySig["Verifikasi signature Ed25519 pakai device.public_key"]
    VerifySig -->|Gagal| ErrSig(["401 invalid_signature"])
    VerifySig -->|Sah| UpdateLogin["Update last_used_at & last_login_at (DB.transaction)"]
    UpdateLogin --> IssueJWT2["Helpers::JwtHelper.issue(user, device)"]
    IssueJWT2 --> Res200(["200 token JWT"])
  end

  Res201 --> SaveJWT(["Client/Rust: Simpan JWT ke Keyring / Session"])
  Res200 --> SaveJWT
```

---

## 2. Presensi Siswa (Check-In + Signed Request + Geofence)

Menunjukkan bagaimana request presensi ditandatangani di sisi klien, diverifikasi oleh `Controller#verify_signed_request!`, lalu diproses `Attendances::CheckInService` menggunakan `AttendanceWindow`, `Helpers::RoomGeoCache` (Redis), dan fallback `Geofence`.

```mermaid
flowchart TD
  Start(["Mulai: Siswa tap Check-In"]) --> GetLoc["Frontend: Ambil koordinat GPS (lat, lon, accuracy)"]
  GetLoc --> SignReq["Client/Rust: Hitung SHA256(body) & tanda tangani Ed25519\nHeader: X-Device-Timestamp, X-Device-Nonce, X-Device-Signature"]
  SignReq --> PostCheckIn["POST /api/attendances"]

  subgraph Auth_Verify["Middleware & AttendanceController"]
    PostCheckIn --> MwAuth["Middleware::Authenticate: verifikasi JWT -> set auth.user & auth.device"]
    MwAuth --> AuthRole["authorize!('student')"]
    AuthRole --> VerifySig["RequestSignature.verify: cek skew 30 dtk, klaim nonce di Redis, verifikasi Ed25519"]
    VerifySig -->|Gagal| ErrSig(["401 / 422 signature error"])
  end

  VerifySig -->|Sah| CallSvc["Attendances::CheckInService.call"]

  subgraph CheckIn_Service["Attendances::CheckInService"]
    CallSvc --> CheckProf["Cek profil student, schedule aktif, & enrollment grup"]
    CheckProf -->|Tidak valid| ErrScope(["403 / 404"])
    CheckProf -->|Valid| CheckDay{"Jadwal berjalan hari ini?\nruns_on?(date)"}
    CheckDay -->|Tidak| ErrDay(["422 attendance_not_today"])
    CheckDay -->|Ya| CheckWin["AttendanceWindow.for(...).open?"]
    CheckWin -->|Tutup| ErrWin(["422 attendance_window_closed"])
    CheckWin -->|Buka| CheckDup{"Sudah ada record\nAttendance aktif?"}
    CheckDup -->|Ya| ErrDup(["409 attendance_already_recorded"])
    CheckDup -->|Belum| CheckRoomLoc{"Room punya koordinat?"}
    CheckRoomLoc -->|Tidak| SaveAtt["Simpan Attendance (status: present/late)"]
    CheckRoomLoc -->|Ya| CheckGeoRedis["Helpers::RoomGeoCache.inside? (Redis GEO)"]
    CheckGeoRedis -->|Cache miss / Redis down| FallbackGeo["Fallback: Geofence.check (Haversine)"]
    CheckGeoRedis -->|Hasil tersedia| EvalLoc
    FallbackGeo --> EvalLoc{"Hasil lokasi?"}
    EvalLoc -->|":outside / :inaccurate / :invalid_location"| ErrLoc(["422 location error"])
    EvalLoc -->|":inside"| SaveAtt
    SaveAtt --> Res201(["201 AttendanceSerializer JSON"])
  end
```

---

## 3. Pengajuan Izin/Sakit & Persetujuan Guru

Alur ini mencakup dua tahap: pengajuan oleh siswa (`RequestCreateService`) dan persetujuan oleh guru (`ApproveRequestService`), termasuk transaksi database, pencatatan `AttendanceCorrection`, dan *emit* event ke Comms Server.

```mermaid
flowchart TD
  subgraph Submit["Tahap 1: Pengajuan Siswa (RequestCreateService)"]
    S1(["Siswa kirim form + file bukti"]) --> S2["Controller: authorize!('student') & verify_signed_request!"]
    S2 --> S3["Validasi kind (excused/sick), rentang tanggal, panjang alasan <= 500"]
    S3 -->|Tidak valid| S_Err(["422 validation error"])
    S3 -->|Valid| S4["RequestFileStore.save(upload): cek ukuran <= 5MB & tipe file"]
    S4 -->|InvalidFile| S_Err
    S4 -->|OK| S5["Simpan RequestAttendance (request_status: 'on_review')"]
    S5 --> S6["CommsEventEmitter.emit('request.created') <<comms>>\n(fail-open jika comms mati)"]
    S6 --> S7(["201 RequestAttendance dibuat"])
  end

  subgraph Approve["Tahap 2: Persetujuan Guru (ApproveRequestService)"]
    A1(["Guru klik Setujui"]) --> A2["RequestReviewController#approve: authorize!('teacher')"]
    A2 --> A3["AccessScope.new(user): pastikan punya profil teacher"]
    A3 --> A4["DB.transaction: lock baris RequestAttendance (.for_update)"]
    A4 --> A5{"AccessScope.reviews_group? dan status == 'on_review'?"}
    A5 -->|Tidak| A_Err(["403 / 404 / 409"])
    A5 -->|Ya| A6["Kumpulkan semua (schedule_id, date) selama rentang izin"]
    A6 --> A7["RequestReviewPlan.for: pisahkan slot kosong vs sudah ada Attendance"]
    A7 --> A8["Insert Attendance baru untuk slot kosong"]
    A8 --> A9["Overwrite Attendance berstatus 'absent' -> buat record AttendanceCorrection"]
    A9 --> A10["Biarkan Attendance 'present'/'late' yang sudah ada"]
    A10 --> A11["Update RequestAttendance (request_status: 'accepted', closed_by)"]
    A11 --> A12["CommsEventEmitter.emit('request.closed') <<comms>>"]
    A12 --> A13(["200 Request disetujui + jumlah written/kept"])
  end
```

---

## 4. Penandaan Alpa Otomatis (`Attendances::MarkAbsentService`)

Dijalankan secara berkala lewat `rake attendance:mark_absent` untuk mengisi status `absent` pada pelajaran yang jendela waktunya sudah lewat (`over`).

```mermaid
flowchart TD
  Start(["Rake task: attendance:mark_absent"]) --> ResolveDate["Resolve tanggal target (default: hari ini) & validasi format"]
  ResolveDate -->|Tanggal invalid| ErrDate(["Failure 422 invalid_date"])
  ResolveDate -->|Valid| FindLessons["Schedule.active pada hari tersebut yang window_state == 'over'"]
  FindLessons --> HasLessons{"Ada pelajaran selesai?"}
  HasLessons -->|Tidak| DoneZero(["Success: lessons=0, written=0"])
  HasLessons -->|Ya| LoadEnrolled["Ambil StudentEnrollment.active per study_group_id"]
  LoadEnrolled --> LoadExisting["Ambil pasangan (schedule_id, student_id) yang sudah punya Attendance"]
  LoadExisting --> LoadCovered["Ambil RequestAttendance.covering(date) yang berstatus 'accepted'"]
  LoadCovered --> BuildPlan["AbsencePlan.for: filter siswa belum absen & tidak tertutup izin diterima"]
  BuildPlan --> InsertRows["Bulk insert baris Attendance (status: 'absent')"]
  InsertRows --> Done(["Success: jumlah lessons & written"])
```

---

## 5. Pembuatan Jadwal & Anti-Bentrok (`Schedules::CreateService`)

Menunjukkan bagaimana `Schedules::WriteSupport` dan PostgreSQL *advisory lock* mencegah bentrok jadwal guru, ruang, atau rombel saat beberapa admin menyimpan bersamaan.

```mermaid
flowchart TD
  Start(["Admin POST /api/admin/schedules"]) --> Auth["SchedulesController: authorize!('admin', 'staff')"]
  Auth --> Parse["WriteSupport#schedule_attributes: normalisasi waktu & atribut"]
  Parse --> CheckRefs["ensure_references!: cek StudyGroup, Room, Subject, Teacher ada"]
  CheckRefs -->|Tidak ditemukan| Err404(["404 *_not_found"])
  CheckRefs -->|Ada| Tx["DB.transaction"]
  Tx --> AdvLock["lock_slots: pg_advisory_xact_lock untuk study_group, room, teacher"]
  AdvLock --> CheckOverlap["ScheduleOverlap.error: cek irisan waktu pada hari yang sama"]
  CheckOverlap -->|Bentrok| Err409(["409 *_conflict (rollback)"])
  CheckOverlap -->|Aman| Insert["Schedule.create(attrs)"]
  Insert --> Emit["CommsEventEmitter.emit('schedule.upserted') <<comms>>"]
  Emit --> Res201(["201 ScheduleSerializer JSON"])
```

---

## 6. Sinkronisasi Backend Ruby ↔ Comms Server (`<<comms>>`)

> [!NOTE]
> Alur ini milik integrasi dengan modul Jaringan Komputer (`apps/comms`). Ditampilkan ringkas untuk melengkapi konteks arsitektur.

```mermaid
flowchart LR
  RubyEvent["Service/Controller Ruby\n(setelah commit DB)"] -->|"TCP NDJSON (port 9002)\nfail-open timeout 0.5s"| InternalSync["Comms: server/internal_sync.go"]
  InternalSync --> HandleEv["syncer.HandleEvent -> update SQLite & broadcast Hub"]
  CommsBoot["Comms Start / Periodic 60s / Cache Miss"] -->|"HTTP GET /api/internal/comms/snapshot"| SnapshotCtrl["InternalCommsController -> Comms::SnapshotService"]
  SnapshotCtrl -->|"JSON snapshot"| ApplySnap["syncer.ApplySnapshot -> rekonsiliasi SQLite"]
```
