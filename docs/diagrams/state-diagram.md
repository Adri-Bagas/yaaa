# State Diagram — Siklus Hidup Objek Utama

Dokumen ini menggambarkan perubahan status (*state machine*) pada tiga entitas/objek utama yang memiliki siklus hidup jelas di **yaaa (HadirKu)**.

---

## 1. Siklus Jendela Presensi (`AttendanceWindow`)

Aturan waktu berasal dari `apps/backend/lib/attendance_window.rb` (selalu memakai jam server):
- Dibuka **10 menit sebelum** `starts_at` (`OPEN_BEFORE_SECONDS`)
- Status `present` sebelum `starts_at`, lalu `late` sampai **15 menit setelah** `starts_at` (`LATE_AFTER_START_SECONDS`)
- Ditutup selama pelajaran berlangsung (`closed`)
- Dibuka kembali saat `ends_at` selama **10 menit** untuk presensi terlambat (`LATE_AFTER_END_SECONDS`)
- Setelah itu berstatus `over`, sehingga siswa tanpa catatan akan ditandai `absent` oleh `Attendances::MarkAbsentService`.

```mermaid
stateDiagram-v2
  [*] --> upcoming : Jadwal hari ini belum dibuka

  upcoming --> open_present : now >= starts_at - 10 mnt
  state "open (status: present)" as open_present
  state "open (status: late)" as open_late_start
  state "open (status: late)" as open_late_end

  open_present --> open_late_start : now >= starts_at
  open_late_start --> closed : now >= starts_at + 15 mnt\n(dan < ends_at)
  open_late_start --> open_late_end : pelajaran singkat selesai\n(now >= ends_at)
  closed --> open_late_end : now >= ends_at
  open_late_end --> over : now >= ends_at + 10 mnt

  over --> [*] : MarkAbsentService mengisi\nstatus 'absent' bagi yang belum hadir
```

---

## 2. Siklus Pengajuan Izin / Sakit (`RequestAttendance`)

Status dikelola oleh `RequestCreateService`, `RequestCancelService`, `ApproveRequestService`, dan `RejectRequestService`.

```mermaid
stateDiagram-v2
  [*] --> on_review : Siswa kirim form + bukti\n(RequestCreateService)

  on_review --> accepted : Guru menyetujui\n(ApproveRequestService)\n+ tulis/koreksi Attendance
  on_review --> rejected : Guru menolak + alasan\n(RejectRequestService)
  on_review --> cancelled : Siswa membatalkan sendiri\n(RequestCancelService, soft-delete)

  accepted --> [*]
  rejected --> [*]
  cancelled --> [*]
```

---

## 3. Siklus Perangkat Terikat (`Device`)

Satu akun `User` hanya boleh terikat pada satu `Device` aktif pada satu waktu.

```mermaid
stateDiagram-v2
  [*] --> unregistered : User belum punya Device aktif

  unregistered --> enrolling : LoginService menerbitkan\nenrollment_token (Redis TTL)
  enrolling --> unregistered : Token kedaluwarsa / gagal enroll
  enrolling --> active : EnrollService memverifikasi\nEd25519 public_key & simpan Device

  active --> challenging : Login ulang dari device sama\n(nonce disimpan di Redis TTL 60 dtk)
  challenging --> active : VerifyDeviceService valid -> JWT baru\n(atau nonce gagal/expired)

  active --> revoked : User revoke sendiri\natau Admin reset device (revoke!)
  revoked --> unregistered : user_id dikosongkan,\nuser boleh enroll device baru
```
