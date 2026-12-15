# Use Case Diagram — yaaa (HadirKu)

Diagram ini memetakan seluruh aktor (`Pengguna`, `Siswa`, `Guru`, `Wali Kelas`, `Admin / Staff TU`, dan `Scheduler / Cron`) beserta fitur utama yang dapat diakses.

> [!NOTE]
> Aktor **Pengguna** adalah generalisasi untuk fitur bersama (*Login/Enroll Device*, *Profil*, dan *Pesan `<<comms>>`*). Aktor **Wali Kelas** merupakan spesialisasi dari **Guru** (memiliki role tambahan `homeroom`).

```mermaid
flowchart LR
  subgraph Actors["Aktor"]
    direction TB
    Pengguna(["👤 Pengguna"])
    Siswa(["👤 Siswa"])
    Guru(["👤 Guru"])
    Wali(["👤 Wali Kelas"])
    Admin(["👤 Admin / Staff TU"])
    Cron(["⚙️ Scheduler / Cron"])

    Siswa -.->|generalisasi| Pengguna
    Guru -.->|generalisasi| Pengguna
    Admin -.->|generalisasi| Pengguna
    Wali -.->|generalisasi| Guru
  end

  subgraph System["Sistem Presensi yaaa (HadirKu)"]
    direction TB

    subgraph G_Umum["Umum"]
      UC_Auth(["Login, Enroll Device & Profil"])
      UC_Comms(["Pesan & Pengumuman <<comms>>"])
    end

    subgraph G_Siswa["Siswa"]
      UC_Jadwal(["Lihat Jadwal & Daftar Kelas"])
      UC_CheckIn(["Check-In Presensi (GPS + Signed)"])
      UC_Izin(["Ajukan / Batalkan Izin & Sakit"])
      UC_Stat(["Lihat Riwayat & Statistik"])
    end

    subgraph G_Guru["Guru & Wali Kelas"]
      UC_Roster(["Lihat Roster & Koreksi Kehadiran"])
      UC_Review(["Setujui / Tolak Pengajuan Izin"])
      UC_RecapGuru(["Lihat Rekap Kelas yang Diajar"])
      UC_Wali(["Pantau Harian & Ekspor CSV Wali Kelas"])
    end

    subgraph G_Admin["Admin & Staff TU"]
      UC_Master(["Kelola Tahun Ajaran, Rombel, Mapel & Ruang"])
      UC_Sched(["Kelola Jadwal Pelajaran"])
      UC_Users(["Kelola Akun, Enrollment & Reset Device"])
      UC_RecapAll(["Pantau Rekap Kehadiran Sekolah"])
    end

    subgraph G_Auto["Otomatis"]
      UC_Absent(["Tandai Alpa Otomatis (MarkAbsentService)"])
    end
  end

  Pengguna --> UC_Auth
  Pengguna -.-> UC_Comms

  Siswa --> UC_Jadwal
  Siswa --> UC_CheckIn
  Siswa --> UC_Izin
  Siswa --> UC_Stat

  Guru --> UC_Roster
  Guru --> UC_Review
  Guru --> UC_RecapGuru
  Wali --> UC_Wali

  Admin --> UC_Master
  Admin --> UC_Sched
  Admin --> UC_Users
  Admin --> UC_RecapAll

  Cron --> UC_Absent
```
