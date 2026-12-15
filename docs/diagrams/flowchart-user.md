# Flowchart Alur Pengguna (Generic)

Dokumen ini menggambarkan alur pengguna (*user flow*) secara umum dari membuka aplikasi sampai menjalankan fitur utama sesuai peran masing-masing (`student`, `teacher`/`homeroom`, dan `admin`/`staff`).

---

## 1. Alur Masuk & Pengarahan Peran (*Entry & Role Routing*)

```mermaid
flowchart TD
  Start(["Buka Aplikasi HadirKu"]) --> Splash["Layar Splash (/)"]
  Splash --> CheckSession{"Sudah login\n(session.signedIn)?"}
  CheckSession -->|Belum| CheckOnboard{"Sudah selesai\nonboarding?"}
  CheckOnboard -->|Belum| Onboard["Halaman Mulai (/mulai)"]
  Onboard --> Login
  CheckOnboard -->|Sudah| Login["Halaman Login (/login)"]
  Login --> SubmitLogin["Masukkan email & kata sandi"]
  SubmitLogin --> LoginOK{"Berhasil masuk?"}
  LoginOK -->|Gagal| ShowErr["Tampilkan pesan error\n(salah sandi / perangkat lain)"]
  ShowErr --> Login
  LoginOK -->|Berhasil| RouteRole

  CheckSession -->|Sudah| RouteRole{"Cek role pengguna\n(homeFor(roles))"}
  RouteRole -->|student| HomeStudent(["Beranda Siswa (/beranda)"])
  RouteRole -->|teacher / homeroom| HomeTeacher(["Beranda Guru (/guru)"])
  RouteRole -->|admin / staff| HomeAdmin(["Dashboard Admin (/admin)"])
```

---

## 2. Alur Pengguna: Siswa

```mermaid
flowchart TD
  Home(["Beranda Siswa (/beranda)"]) --> Nav{"Pilih menu"}

  Nav -->|"Hari ini (/beranda)"| ViewToday["Lihat jadwal pelajaran hari ini & status jendela presensi"]
  ViewToday --> TapLesson["Pilih pelajaran yang jendelanya terbuka"]
  TapLesson --> CheckIn["Halaman Presensi (/presensi/[id])"]
  CheckIn --> GPS["Ambil lokasi GPS perangkat & kirim Check-In"]
  GPS --> CheckInOK{"Validasi waktu &\nradius lokasi OK?"}
  CheckInOK -->|Gagal| ErrCheckIn["Tampilkan alasan penolakan (luar radius / waktu tutup)"]
  CheckInOK -->|Berhasil| DoneCheckIn["Status tercatat (Hadir / Terlambat)"]

  Nav -->|"Jadwal (/kelas)"| ViewClass["Lihat daftar mata pelajaran & detail kelas (/kelas/[id])"]
  Nav -->|"Izin (/pengajuan, /izin)"| ReqList["Lihat daftar pengajuan izin/sakit"]
  ReqList --> ReqAction{"Aksi?"}
  ReqAction -->|Ajukan baru| FillReq["Isi jenis (Izin/Sakit), tanggal, alasan & unggah bukti"]
  FillReq --> ReqSent["Status pengajuan: Menunggu review"]
  ReqAction -->|Batalkan| CancelReq["Batalkan pengajuan yang masih on_review"]

  Nav -->|"Rekap (/statistik)"| ViewStats["Lihat statistik & riwayat presensi (/riwayat, /statistik/semester)"]
  Nav -->|"Pesan (/pesan) <<comms>>"| Chat["Buka kanal pengumuman & pesan kelas"]
  Nav -->|"Saya (/profil)"| Profile["Lihat profil, status perangkat, & pengaturan (/profil/pengaturan)"]
```

---

## 3. Alur Pengguna: Guru & Wali Kelas

```mermaid
flowchart TD
  Home(["Beranda Guru (/guru)"]) --> Nav{"Pilih menu"}

  Nav -->|"Hari ini (/guru)"| TodayTeach["Lihat jadwal mengajar hari ini"]
  TodayTeach --> Roster["Buka daftar hadir kelas (/guru/pelajaran/[id])"]
  Roster --> Correct{"Perlu koreksi status\nkehadiran siswa?"}
  Correct -->|Ya| FillReason["Pilih status baru & isi alasan koreksi"]
  FillReason --> SavedCorr["Status diperbarui & tercatat di riwayat koreksi"]

  Nav -->|"Pengajuan (/guru/pengajuan)"| ReviewList["Lihat daftar pengajuan izin/sakit siswa"]
  ReviewList --> ReviewDetail["Buka detail & lampiran bukti (/guru/pengajuan/[id])"]
  ReviewDetail --> Decision{"Keputusan guru?"}
  Decision -->|Setujui| Approved["Izin disetujui; kehadiran pada rentang tanggal otomatis diperbarui"]
  Decision -->|Tolak| RejectReason["Isi alasan penolakan -> pengajuan ditolak"]

  Nav -->|"Rekap (/guru/rekap)"| TeachRecap["Lihat rekap kehadiran per kelas yang diajar"]

  Nav -->|"Wali Kelas (/guru/wali)\n(khusus role homeroom)"| HomeroomGroups["Pilih kelas perwalian"]
  HomeroomGroups --> HomeroomAction{"Pilih tampilan?"}
  HomeroomAction -->|Harian| DayView["Lihat kehadiran harian kelas (/guru/wali/hari/[date])"]
  HomeroomAction -->|Rekap & Ekspor| ExportCSV["Lihat rekap semester & unduh CSV"]

  Nav -->|"Pesan (/pesan) <<comms>>"| Chat["Kirim pengumuman / diskusi kelas"]
  Nav -->|"Saya (/guru/saya)"| Profile["Lihat profil & pengaturan akun"]
```

---

## 4. Alur Pengguna: Admin & Staff TU

```mermaid
flowchart TD
  Home(["Dashboard Admin (/admin)"]) --> Nav{"Pilih modul pengelolaan"}

  Nav -->|Akademik| Acad["Kelola Tahun Ajaran (/admin/tahun-ajaran)\n& aktivasi tahun ajaran aktif"]
  Nav -->|Rombel & Jadwal| Rombel["Kelola Kelas/Rombel (/admin/kelas),\nEnrollment siswa, & Jadwal Pelajaran (/admin/jadwal)"]
  Nav -->|Data Master| Master["Kelola Mata Pelajaran (/admin/mapel)\n& Ruang + Titik Lokasi/Radius (/admin/ruang)"]
  Nav -->|Pengguna| Users["Kelola Akun (/admin/akun), Siswa (/admin/siswa),\nGuru (/admin/guru), Staff (/admin/staff),\ndan reset perangkat user yang hilang/ganti HP"]
  Nav -->|Kehadiran| Recap["Pantau rekap kehadiran sekolah (/admin/kehadiran)"]
  Nav -->|"Pesan (/pesan) <<comms>>"| Chat["Moderasi / pantau kanal komunikasi sekolah"]
```
