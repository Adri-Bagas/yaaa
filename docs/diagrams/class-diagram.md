# Class Diagram — yaaa (HadirKu)

Dokumen ini memuat class diagram proyek **yaaa (HadirKu)** yang dipecah menjadi diagram-diagram kecil per konteks (masing-masing 5–9 class) agar mudah dibaca dan siap dipakai di laporan.

> [!NOTE]
> **Konvensi notasi**
>
> | Notasi | Arti |
> |---|---|
> | `<\|--` | Inheritance (`class A < B` di Ruby, `extends` di TypeScript) |
> | `*--` | Composition (bagian tidak bisa berdiri sendiri tanpa pemiliknya) |
> | `o--` | Aggregation (bagian dikumpulkan pemilik, tapi tetap punya siklus hidup sendiri) |
> | `-->` / `--` | Association (referensi antar class) |
> | `..>` | Dependency (memanggil / memakai class lain) |
> | `..\|>` (`include`) | **Module Mixin** di Ruby (pengganti konsep `interface` karena Ruby memakai *duck typing*) |
> | `<<abstract>>` & `*` | Abstract class / method yang wajib di-override |
> | `$` | Class method (`def self.x`) |
> | `+` / `-` / `#` | public / private / protected |

> [!IMPORTANT]
> Bagian bertanda **`<<comms>>`** adalah modul mata kuliah lain (Jaringan Komputer). Ditampilkan ringkas untuk menunjukkan titik hubungnya saja.

---

## 1. Overview Antar-Layer

Gambaran alur hubungan antar-layer dalam satu request HTTP.

```mermaid
classDiagram
  direction LR

  class SveltePage["+page.svelte"]
  class ApiClient
  class Transport {
    <<abstract>>
  }
  class RustCore["Tauri Rust Core"]
  <<module>> RustCore
  class Authenticate["Middleware::Authenticate"]
  class RodaRoutes["App / *Routes < Roda"]
  class Controller {
    <<abstract>>
  }
  class Service {
    <<abstract>>
  }
  class SequelModel["Sequel::Model"]
  class Serializer["Blueprinter::Base"]

  SveltePage ..> ApiClient : memanggil
  ApiClient o-- Transport
  Transport ..> RustCore : Tauri invoke
  Transport ..> Authenticate : HTTPS + JWT
  RustCore ..> Authenticate : HTTPS + JWT
  Authenticate ..> RodaRoutes
  RodaRoutes ..> Controller : dispatch
  Controller ..> Service : Service.call
  Controller ..> Serializer : render_as_hash
  Service ..> SequelModel : baca/tulis DB
```

---

## 2. Domain Model (`Sequel::Model`)

Ke-17 model di `apps/backend/app/models/` dibagi menjadi 3 kelompok agar relasinya terlihat jelas tanpa garis saling silang. Semua model mewarisi `Sequel::Model`.

### 2a. Akun, Peran, Profil & Perangkat

```mermaid
classDiagram
  direction TB

  class User {
    +Integer id
    +String name
    +String email
    +String password_hash
    +Boolean is_active
    +check_password(plain) Boolean
    +has_role?(names) Boolean
    +role_names() Array
    +active()$ Dataset
  }
  class Role {
    +Integer id
    +String name
    +validate()
  }
  class UserRole {
    +Integer user_id
    +Integer role_id
  }
  class Device {
    +Integer id
    +String uid
    +String device_name
    +String public_key
    +revoke!()
    +active()$ Dataset
  }
  class Student {
    +Integer id
    +String national_student_id
    +String local_student_id
    +String name
    +current_enrollment() StudentEnrollment
    +current_study_group() StudyGroup
  }
  class Teacher {
    +Integer id
    +String employee_number
    +String name
    +String work_email
  }
  class Staff {
    +Integer id
    +String employee_number
    +String name
  }

  User "1" *-- "0..*" UserRole : user_roles
  Role "1" *-- "0..*" UserRole : user_roles
  User "0..*" -- "0..*" Role : roles
  User "1" -- "0..1" Device : device aktif
  User "1" -- "0..1" Student : profil
  User "1" -- "0..1" Teacher : profil
  User "1" -- "0..1" Staff : profil
```

### 2b. Akademik, Ruang & Jadwal Pelajaran

```mermaid
classDiagram
  direction TB

  class AcademicYear {
    +Integer id
    +String year
    +Boolean is_active
    +valid_label?(value)$ Boolean
    +active()$ Dataset
  }
  class StudyGroup {
    +Integer id
    +String name
    +Integer grade_level
    +GRADE_RANGE$
  }
  class StudentEnrollment {
    +Integer id
    +String status
    +active_group_id(student_id)$ Integer
  }
  class Venue {
    +Integer id
    +String name
    +Point location
    +Integer radius
  }
  class Room {
    +Integer id
    +String name
    +Point location
    +Integer radius
    +after_save()
    +coordinates() Array
  }
  class Subject {
    +Integer id
    +String name
    +Integer grade_level
  }
  class Schedule {
    +Integer id
    +Integer day_of_week
    +Time start_time
    +Time end_time
    +on?(date) Boolean
    +window_on(date, now) AttendanceWindow
    +window_state(date, now) String
    +periods_on(schedules, date)$ Hash
  }
  class Teacher {
    +Integer id
    +String name
  }

  AcademicYear "1" o-- "0..*" StudyGroup : study_groups
  AcademicYear "1" o-- "0..*" StudentEnrollment
  StudyGroup "1" o-- "0..*" StudentEnrollment
  Teacher "0..1" -- "0..*" StudyGroup : homeroom_teacher
  Venue "1" o-- "0..*" Room : rooms
  StudyGroup "1" o-- "0..*" Schedule : schedules
  Room "1" -- "0..*" Schedule
  Subject "1" -- "0..*" Schedule
  Teacher "1" -- "0..*" Schedule : mengajar
```

### 2c. Presensi, Koreksi & Pengajuan Izin

```mermaid
classDiagram
  direction TB

  class Student {
    +Integer id
    +String name
  }
  class Schedule {
    +Integer id
    +Integer day_of_week
    +Time start_time
    +Time end_time
  }
  class Attendance {
    +Integer id
    +Date attendance_date
    +Time check_in_time
    +Point check_in_loc
    +String status
    +String status_notes
    +active()$ Dataset
  }
  class AttendanceCorrection {
    +Integer id
    +String from_status
    +String to_status
    +String reason
    +Integer corrected_by
  }
  class RequestAttendance {
    +Integer id
    +Date start_date
    +Date end_date
    +String request_status
    +String status
    +String request_reason
    +String file_url
    +dates() Array~Date~
    +covering(date)$ Dataset
  }
  class User {
    +Integer id
    +String name
  }

  Student "1" -- "0..*" Attendance
  Schedule "1" -- "0..*" Attendance
  Student "1" o-- "0..*" RequestAttendance
  RequestAttendance "0..1" -- "0..*" Attendance : menutupi
  Attendance "1" *-- "0..*" AttendanceCorrection : corrections
  AttendanceCorrection "0..*" --> "1" User : corrector
  AttendanceCorrection "0..*" --> "0..1" RequestAttendance
  RequestAttendance "0..*" --> "0..1" User : closed_by_user
```

---

## 3. Controller Layer & Mixin `Authenticable`

Semua controller mewarisi base class `Controller` dan berbagi otentikasi/otorisasi lewat mixin `Modules::Authenticable`. Diagram menampilkan class utama sebagai perwakilan pola.

```mermaid
classDiagram
  direction TB

  class Authenticable["Modules::Authenticable"] {
    <<module>>
    +current_user() User
    +current_device() Device
    +authenticate!()
    +authorize!(allowed_roles)
  }

  class Controller {
    <<abstract>>
    +request
    +response
    +params
    +initialize(request, response, params)
    #parse_json_object() Hash
    #verify_signed_request!(action, content_digest)
    #json_response(data, status)
    #halt_error(status, message)
    #render_service(result)
  }

  Controller ..|> Authenticable : include

  class AuthController {
    +login()
    +enroll_device()
    +verify()
    +revoke_device()
  }
  class AttendanceController {
    +index()
    +create()
  }
  class RequestReviewController {
    +index()
    +show()
    +file()
    +approve()
    +reject()
  }
  class TeachingController {
    +today()
    +roster(id)
    +correct()
    +recap()
  }
  class HomeroomController {
    +groups()
    +day(id, date)
    +recap()
    +recap_csv()
  }
  class SchedulesController {
    +index()
    +create()
    +update()
    +destroy()
  }

  Controller <|-- AuthController
  Controller <|-- AttendanceController
  Controller <|-- RequestReviewController
  Controller <|-- TeachingController
  Controller <|-- HomeroomController
  Controller <|-- SchedulesController
```

> [!NOTE]
> Controller lain dengan pola identik (`< Controller`): `UserController`, `AttendanceRequestController`, `StudentSchedulesController`, `AcademicYearsController`, `AccountsController`, `StudentsController`, `TeachersController`, `StaffsController`, `StudyGroupsController`, `EnrollmentsController`, `SubjectsController`, `RoomsController`, `AttendanceRecapsController`, `RoleController`, serta `InternalCommsController` (`<<comms>>`).
> Di depannya ada kelas-kelas `Roda` (`App`, `AuthRoutes`, `AttendanceRoutes`, `TeacherRoutes`, `HomeroomRoutes`, `AdminRoutes`, dll.) yang menginstansiasi controller per route.

---

## 4. Service Layer (`Service` Abstract Class & Polymorphism)

`Service` menerapkan pola **Template Method**: `Service.call(...)` memanggil `#call`, yang memanggil `#perform` (di base class melempar `NotImplementedError`). Setiap subclass meng-override `#perform`.

### 4a. Base Class & Mixin Utama

```mermaid
classDiagram
  direction TB

  class Service {
    <<abstract>>
    +call(args, kwargs)$ Result
    +call() Result
    -perform()* Result
    -success(data, status) Result
    -failure(errors, status) Result
  }
  class Result["Service::Result (Struct)"] {
    +Boolean success?
    +Object data
    +Array errors
    +Integer status
    +failure?() Boolean
  }
  class ConcernsAttributes["Concerns::Attributes"] {
    <<module>>
    +parse_date(value) Date
    +parse_integer_id(value) Integer
    +attr_str(attributes, key) String
  }
  class WriteSupport["Schedules::WriteSupport"] {
    <<module>>
    +ensure_references!(attrs)
    +lock_slots(attrs)
    +overlap!(attrs, excluding)
  }
  class RoleAssignment["Users::RoleAssignment"] {
    <<module>>
    +sync_roles!(user, names)
    +last_admin?(user) Boolean
  }

  Service *-- Result : mengembalikan
```

### 4b. Service Alur Inti (Auth, Presensi, Pengajuan & Guru)

```mermaid
classDiagram
  direction TB

  class Service {
    <<abstract>>
    -perform()* Result
  }

  class LoginService["Auth::LoginService"] {
    -perform() Result
  }
  class EnrollService["Auth::EnrollService"] {
    -perform() Result
  }
  class VerifyDeviceService["Auth::VerifyDeviceService"] {
    -perform() Result
  }
  class CheckInService["Attendances::CheckInService"] {
    -perform() Result
    -location_state(room) Symbol
  }
  class MarkAbsentService["Attendances::MarkAbsentService"] {
    -perform() Result
  }
  class RequestCreateService["Attendances::RequestCreateService"] {
    -perform() Result
  }
  class ApproveRequestService["Attendances::ApproveRequestService"] {
    -perform() Result
  }
  class CorrectAttendanceService["Teaching::CorrectAttendanceService"] {
    -perform() Result
  }
  class HomeroomRecap["Homeroom::RecapService"] {
    -perform() Result
  }

  Service <|-- LoginService
  Service <|-- EnrollService
  Service <|-- VerifyDeviceService
  Service <|-- CheckInService
  Service <|-- MarkAbsentService
  Service <|-- RequestCreateService
  Service <|-- ApproveRequestService
  Service <|-- CorrectAttendanceService
  Service <|-- HomeroomRecap
```

### 4c. Pola Service CRUD Admin (Perwakilan & Mixin)

Seluruh service CRUD admin menggunakan pola yang sama: mewarisi `Service` dan meng-`include` module mixin per domain.

```mermaid
classDiagram
  direction TB

  class Service {
    <<abstract>>
    -perform()* Result
  }
  class ConcernsAttributes["Concerns::Attributes"] {
    <<module>>
  }
  class WriteSupport["Schedules::WriteSupport"] {
    <<module>>
  }
  class RoleAssignment["Users::RoleAssignment"] {
    <<module>>
  }
  class Lookup["Enrollments::Lookup"] {
    <<module>>
  }

  class Sch_Create["Schedules::CreateService"] {
    -perform() Result
  }
  class Usr_Create["Users::CreateService"] {
    -perform() Result
  }
  class Enr_Create["Enrollments::CreateService"] {
    -perform() Result
  }
  class AY_Create["AcademicYears::CreateService"] {
    -perform() Result
  }

  Service <|-- Sch_Create
  Service <|-- Usr_Create
  Service <|-- Enr_Create
  Service <|-- AY_Create

  Sch_Create ..|> ConcernsAttributes : include
  Sch_Create ..|> WriteSupport : include
  Usr_Create ..|> RoleAssignment : include
  Enr_Create ..|> Lookup : include
  AY_Create ..|> ConcernsAttributes : include
```

<details>
<summary>Daftar lengkap service lain yang mengikuti pola ini</summary>

- **Auth & Akun**: `Accounts::CreateService`, `Accounts::CreateProfileService`, `Accounts::ResetPasswordService`, `Accounts::SetActiveService`, `Users::UpdateService`, `Users::DeactivateService`, `Users::ChangePasswordService`, `Roles::CreateService`, `Roles::AssignService`, `Roles::EnsureAssignedService`, `Roles::RevokeService`.
- **Master Akademik**: `AcademicYears::ActivateService`, `StudyGroups::CreateService`/`UpdateService`/`ShowService` (`include StudyGroups::Validation`), `Enrollments::UpdateService`/`RemoveService`, `Subjects::CreateService`/`UpdateService`/`IndexService`/`ShowService`/`RemoveService` (`include Subjects::Attributes`), `Rooms::CreateService`/`UpdateService`/`IndexService`/`RemoveService` (`include Rooms::Attributes`), `Schedules::UpdateService`/`IndexService`/`DetailService`/`ListService`/`TodayService`/`RemoveService`.
- **Profil**: `Students::ShowService`/`UpdateService`, `Teachers::ShowService`/`UpdateService`, `Staffs::IndexService`/`ShowService`/`UpdateService`.
- **Presensi & Laporan**: `Attendances::HistoryService`, `Attendances::RequestListService`, `Attendances::RequestCancelService`, `Attendances::ReviewListService`, `Attendances::ReviewDetailService`, `Attendances::RejectRequestService`, `Attendances::SchoolRecapService`, `Teaching::TodayService`/`RosterService`/`RecapService`, `Homeroom::GroupListService`/`DayService`.
- **Comms (`<<comms>>`)**: `Comms::SnapshotService`.

</details>

---

## 5. Domain Logic, Helpers & Exceptions (`lib/`)

### 5a. Aturan Presensi, Jadwal & Geofence

```mermaid
classDiagram
  direction TB

  class AttendanceWindow {
    +OPEN_BEFORE_SECONDS$
    +LATE_AFTER_START_SECONDS$
    +LATE_AFTER_END_SECONDS$
    +for(date, start_time, end_time, now)$ AttendanceWindow
    +state() Symbol
    +status() String
    +open?() Boolean
  }
  class Geofence {
    +EARTH_RADIUS_METERS$
    +MAX_ACCURACY_METERS$
    +distance_meters(lat_a, lon_a, lat_b, lon_b)$ Float
    +check(room_latitude, room_longitude, radius, latitude, longitude, accuracy)$ Symbol
  }
  class RoomGeoCache["Helpers::RoomGeoCache"] {
    +warm!()
    +upsert(room)
    +remove(room_id)
    +inside?(room_id, latitude, longitude, accuracy) Symbol
    +parse_point(value)$ Array
  }
  class AbsencePlan {
    +for(lessons, enrolled, existing, covered, date)$ Array
  }
  class RequestReviewPlan {
    +for(lessons, existing)$ Hash
  }
  class AttendanceRecap {
    +THRESHOLD$
    +percent(counts)$ Integer
    +by_student(student_ids)
    +by_subject()
    +by_date()
  }
  class AttendanceStats {
    +meetings() Integer
    +attended() Integer
    +percent() Integer
  }

  class CheckInService["Attendances::CheckInService"]
  class MarkAbsentService["Attendances::MarkAbsentService"]
  class ApproveRequestService["Attendances::ApproveRequestService"]

  CheckInService ..> AttendanceWindow
  CheckInService ..> RoomGeoCache
  CheckInService ..> Geofence : fallback jika Redis miss
  MarkAbsentService ..> AbsencePlan
  ApproveRequestService ..> RequestReviewPlan
```

### 5b. Keamanan, Otorisasi & Custom Exceptions

```mermaid
classDiagram
  direction TB

  class Authenticate["Middleware::Authenticate"] {
    +call(env)
  }
  class AccessScope["Helpers::AccessScope"] {
    +admin?() Boolean
    +teacher?() Boolean
    +homeroom?() Boolean
    +visible_group_ids() Array
    +manages_schedule?(schedule) Boolean
    +reviews_group?(group) Boolean
  }
  class RequestSignature["Helpers::RequestSignature"] {
    +ACTION_CHECK_IN$
    +ACTION_REQUEST_CREATE$
    +verify(device, action, timestamp, nonce, signature, content_digest)$
  }
  class TokenStore["Helpers::TokenStore"] {
    <<module>>
    +issue_enrollment(user_id)$ String
    +consume_enrollment(token)$ String
    +store_challenge(device_uid, user_id)$ String
    +consume_challenge(device_uid)$ Array
    +claim_request_nonce(device_uid, nonce, ttl)$ Boolean
  }
  class JwtHelper["Helpers::JwtHelper"] {
    <<module>>
    +issue(user, device)$ String
    +authenticate(token)$ Hash
  }
  class StandardError {
    <<ruby>>
  }
  class InvalidFile["Attendances::RequestFileStore::InvalidFile"] {
    +code
  }
  class WriteError["Schedules::WriteError"] {
    +status
  }
  class RequestFileStore["Attendances::RequestFileStore"] {
    +MAX_BYTES$
    +save(upload) String
    +delete(basename)
  }

  Authenticate ..> JwtHelper
  RequestSignature ..> TokenStore : claim nonce
  StandardError <|-- InvalidFile
  StandardError <|-- WriteError
  RequestFileStore ..> InvalidFile : raise
```

### 5c. Serializer (`Blueprinter::Base`)

Semua serializer mewarisi `Blueprinter::Base` untuk memformat model menjadi JSON.

```mermaid
classDiagram
  direction TB
  class BlueprinterBase["Blueprinter::Base"] {
    <<library>>
    +render_as_hash(obj, options)$ Hash
  }
  class UserSerializer
  class AttendanceSerializer
  class AttendanceRequestSerializer
  class ScheduleSerializer
  class TodayLessonSerializer
  class RecapSerializer

  BlueprinterBase <|-- UserSerializer
  BlueprinterBase <|-- AttendanceSerializer
  BlueprinterBase <|-- AttendanceRequestSerializer
  BlueprinterBase <|-- ScheduleSerializer
  BlueprinterBase <|-- TodayLessonSerializer
  BlueprinterBase <|-- RecapSerializer
```

> [!NOTE]
> Serializer lain (`< Blueprinter::Base`): `MeSerializer`, `AccountSerializer`, `StudentSerializer`, `TeacherSerializer`, `StaffSerializer`, `AcademicYearSerializer`, `StudyGroupSerializer`, `GroupStudentSerializer`, `HomeroomGroupSerializer`, `SubjectSerializer`, `RoomSerializer`, `ScheduleSummarySerializer`, `TeacherLessonSerializer`, `CorrectionSerializer`.

---

## 6. Frontend (TypeScript) & Tauri (Rust)

### 6a. Layer Transport & Client (Polymorphism di Frontend)

`Transport` adalah **abstract class** dengan dua implementasi (`HttpTransport` dan `TauriTransport`). `ApiClient` menerima `Transport` lewat *dependency injection*.

```mermaid
classDiagram
  direction TB

  class Transport {
    <<abstract>>
    +send(path, init, token)* Promise~Reply~
    +download(path, token)* Promise~Reply~
    +login(email, password)* Promise~Reply~
    +logout()* Promise~void~
  }
  class HttpTransport {
    -String base
    +send(path, init, token) Promise~Reply~
    +download(path, token) Promise~Reply~
    +login(email, password) Promise~Reply~
    +logout()
  }
  class TauriTransport {
    +send(path, init) Promise~Reply~
    +download(path) Promise~Reply~
    +login(email, password) Promise~Reply~
    +logout()
  }
  class ApiClient {
    -Transport transport
    -Session session
    +request(path, init, token) Promise~T~
    +download(path) Promise~Blob~
    +me(token) Promise~Me~
    +login(email, password) Promise~Me~
    +logout()
  }
  class Session {
    -String token
    -User user
    +signedIn Boolean
    +save(user, token)
    +clear()
  }
  class Error {
    <<builtin>>
  }
  class ApiError {
    +Number status
    +String[] codes
  }
  class DeviceLoginError

  Transport <|-- HttpTransport
  Transport <|-- TauriTransport
  ApiClient o-- Transport : dependency injection
  ApiClient o-- Session
  ApiClient ..> ApiError : throw
  Error <|-- ApiError
  Error <|-- DeviceLoginError
```

### 6b. Tauri Rust Core (`src-tauri/src`)

```mermaid
classDiagram
  direction LR

  class TauriCommands["commands.rs"] {
    <<module>>
    +login_and_enroll()
    +restore_session()
    +logout()
    +api_call()
    +submit_attendance_request()
    +download_file()
  }
  class RustClient["client.rs"] {
    <<module>>
    +login_flow()
    +refresh_session()
    +request()
    +download_file()
    -signed_headers()
  }
  class RustAuth["auth.rs"] {
    <<module>>
    +device_id()
    +build_enrollment_payload()
    +sign_challenge(nonce)
    +sign_request(action, digest)
    +save_token() / load_token()
  }
  class AuthState["state.rs AuthState"] {
    <<struct>>
    +Credentials credentials
  }
  class CommsManager["comms/manager.rs"] {
    <<comms>>
  }

  TauriCommands ..> RustClient
  TauriCommands ..> AuthState
  RustClient ..> RustAuth : Ed25519 sign
```

---

## 7. Comms Server (Go) — `<<comms>>`

> [!NOTE]
> Modul mata kuliah lain (Jaringan Komputer). Hanya ditampilkan ringkas untuk menunjukkan hubungannya dengan backend dan client.

```mermaid
classDiagram
  direction LR
  class TCPServer {
    <<comms>>
  }
  class UDPServer {
    <<comms>>
  }
  class InternalSync["server/internal_sync.go"] {
    <<comms>>
  }
  class Hub["hub.Hub"] {
    <<comms>>
  }
  class CommsService["service.Service"] {
    <<comms>>
    +Dispatch()
  }
  class Syncer["syncer.Syncer"] {
    <<comms>>
    +PullSnapshot()
    +HandleEvent()
  }
  class Queries["sqlcgen.Queries"] {
    <<comms>>
  }
  class Querier["sqlcgen.Querier"] {
    <<interface>>
  }

  TCPServer ..> Hub
  UDPServer ..> Hub
  TCPServer ..> CommsService : Dispatch
  InternalSync ..> Syncer : HandleEvent
  CommsService ..> Queries
  Syncer ..> Queries
  Querier <|.. Queries
```
