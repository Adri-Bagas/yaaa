# Entity Relationship Diagram (ERD) — PostgreSQL (`yaaa_db`)

Skema basis data utama di `apps/backend/db/migrations/` (PostgreSQL 18) dipecah menjadi 2 bagian agar mudah dibaca.

> [!NOTE]
> Hampir semua tabel memakai *soft delete* (`deleted_at`) dan `timestamps` (`created_at`, `updated_at`), ditambah tabel konfigurasi berdiri sendiri (`configs`).

---

## 1. Akun, Peran, Perangkat & Akademik

```mermaid
erDiagram
  users ||--o{ user_roles : "memiliki"
  roles ||--o{ user_roles : "dimiliki"
  users ||--o| user_devices : "terikat pada"
  users ||--o| students : "profil"
  users ||--o| teachers : "profil"
  users ||--o| staffs : "profil"

  academic_years ||--o{ study_groups : "memiliki"
  academic_years ||--o{ student_enrollments : "mencatat"
  teachers |o--o{ study_groups : "wali kelas"
  study_groups ||--o{ student_enrollments : "beranggotakan"
  students ||--o{ student_enrollments : "terdaftar di"

  users {
    bigint id PK
    string name
    string email UK
    string password_hash
    boolean is_active
    datetime last_login_at
    datetime deleted_at
  }
  roles {
    bigint id PK
    string name UK
  }
  user_roles {
    bigint user_id FK
    bigint role_id FK
  }
  user_devices {
    bigint id PK
    bigint user_id FK
    string uid UK
    string device_name
    string public_key UK
    datetime last_used_at
    datetime deleted_at
  }
  students {
    bigint id PK
    bigint user_id FK
    string national_student_id UK
    string local_student_id UK
    string name
    string cohort_year
  }
  teachers {
    bigint id PK
    bigint user_id FK
    string employee_number UK
    string name
    string work_email UK
    string phone_number UK
  }
  staffs {
    bigint id PK
    bigint user_id FK
    string employee_number UK
    string name
  }
  academic_years {
    bigint id PK
    string year
    boolean is_active
  }
  study_groups {
    bigint id PK
    bigint academic_year_id FK
    bigint homeroom_teacher_id FK
    string name
    int grade_level
  }
  student_enrollments {
    bigint id PK
    bigint student_id FK
    bigint study_group_id FK
    bigint academic_year_id FK
    enum status
  }
```

---

## 2. Ruang, Jadwal, Presensi, Koreksi & Pengajuan Izin

```mermaid
erDiagram
  venues ||--o{ rooms : "memiliki"
  rooms ||--o{ schedules : "dipakai"
  subjects ||--o{ schedules : "diajarkan"
  teachers ||--o{ schedules : "mengajar"
  study_groups ||--o{ schedules : "memiliki jadwal"

  schedules ||--o{ attendances : "dicatat pada"
  students ||--o{ attendances : "melakukan"
  students ||--o{ request_attendances : "mengajukan"
  request_attendances |o--o{ attendances : "menutupi"
  users |o--o{ request_attendances : "closed_by"

  attendances ||--o{ attendance_corrections : "riwayat koreksi"
  users ||--o{ attendance_corrections : "corrected_by"
  request_attendances |o--o{ attendance_corrections : "berasal dari"

  venues {
    bigint id PK
    string name
    point location
    int radius
  }
  rooms {
    bigint id PK
    bigint venue_id FK
    string name
    point location
    int radius
  }
  subjects {
    bigint id PK
    string name
    int grade_level
  }
  schedules {
    bigint id PK
    bigint study_group_id FK
    bigint room_id FK
    bigint subject_id FK
    bigint teacher_id FK
    smallint day_of_week
    time start_time
    time end_time
  }
  attendances {
    bigint id PK
    bigint student_id FK
    bigint schedule_id FK
    bigint request_attendance_id FK
    date attendance_date
    time check_in_time
    point check_in_loc
    enum status
    string status_notes
  }
  request_attendances {
    bigint id PK
    bigint student_id FK
    bigint closed_by FK
    date start_date
    date end_date
    enum status
    enum request_status
    string request_reason
    string file_url
    string reject_reason
    datetime closed_at
  }
  attendance_corrections {
    bigint id PK
    bigint attendance_id FK
    bigint corrected_by FK
    bigint request_attendance_id FK
    enum from_status
    enum to_status
    string reason
    datetime created_at
  }
```
