# Diagram Penerapan Prinsip SOLID — yaaa (HadirKu)

Dokumen ini memvisualisasikan penerapan prinsip desain **SOLID** langsung dari class nyata di kode, untuk mendukung penjelasan pada laporan (Soal 1b — minimal 3 prinsip SOLID).

---

## 1. Single Responsibility Principle (SRP)

Setiap class memegang tepat satu tanggung jawab. Pada alur check-in presensi, `Attendances::CheckInService` tidak menghitung jarak GPS, tidak mengatur aturan jam buka-tutup, dan tidak memformat JSON sendiri — masing-masing didelegasikan ke class khusus.

```mermaid
classDiagram
  direction LR

  class AttendanceController {
    <<HTTP & Auth>>
    +create()
  }
  class RequestSignature["Helpers::RequestSignature"] {
    <<Verifikasi Ed25519 & Nonce>>
    +verify()$
  }
  class CheckInService["Attendances::CheckInService"] {
    <<Orkestrasi Check-In>>
    -perform()
  }
  class AttendanceWindow {
    <<Aturan Jendela Waktu>>
    +open?()
    +status()
  }
  class Geofence {
    <<Hitung Jarak Haversine>>
    +check()$
  }
  class RoomGeoCache["Helpers::RoomGeoCache"] {
    <<Cache Geospasial Redis>>
    +inside?()
  }
  class AttendanceSerializer {
    <<Format Output JSON>>
    +render_as_hash()$
  }

  AttendanceController ..> RequestSignature : verifikasi tanda tangan
  AttendanceController ..> CheckInService : jalankan bisnis
  AttendanceController ..> AttendanceSerializer : serialisasi JSON
  CheckInService ..> AttendanceWindow : cek waktu
  CheckInService ..> RoomGeoCache : cek radius Redis
  CheckInService ..> Geofence : fallback perhitungan
```

**Alasan desain:** Jika aturan jarak radius berubah, hanya `Geofence`/`RoomGeoCache` yang disentuh; jika aturan keterlambatan berubah, hanya `AttendanceWindow` yang berubah tanpa merusak `CheckInService` maupun `AttendanceController`.

---

## 2. Open/Closed Principle (OCP) & Liskov Substitution Principle (LSP)

### 2a. Di Backend (Ruby): Abstract Class `Service`

Base class `Service` **tertutup untuk modifikasi** (`Service.call`, `#call`, `rescue Sequel::ValidationFailed`, `success`/`failure`), namun **terbuka untuk ekstensi** dengan membuat subclass baru yang meng-override `#perform`. Setiap subclass mengembalikan `Service::Result` sehingga dapat saling menggantikan saat dipanggil oleh `Controller#render_service` (**LSP**).

```mermaid
classDiagram
  direction TB

  class Controller {
    #render_service(result)
  }
  class Service {
    <<abstract>>
    +call(args, kwargs)$ Result
    +call() Result
    -perform()* Result
  }
  class CheckInService["Attendances::CheckInService"] {
    -perform() Result
  }
  class ApproveRequestService["Attendances::ApproveRequestService"] {
    -perform() Result
  }
  class MarkAbsentService["Attendances::MarkAbsentService"] {
    -perform() Result
  }
  class CreateSchedule["Schedules::CreateService"] {
    -perform() Result
  }

  Controller ..> Service : bergantung pada kontrak Service Result
  Service <|-- CheckInService
  Service <|-- ApproveRequestService
  Service <|-- MarkAbsentService
  Service <|-- CreateSchedule
```

### 2b. Di Frontend (TypeScript): Abstract Class `Transport`

`Transport` dapat diperluas dengan media komunikasi baru (mis. `TauriTransport` untuk desktop/Android, `HttpTransport` untuk preview web) tanpa mengubah satu baris pun di `ApiClient` (**OCP**), dan keduanya sepenuhnya dapat dipertukarkan (**LSP**).

---

## 3. Dependency Inversion Principle (DIP)

### 3a. Di Frontend (TypeScript): `ApiClient` ↔ `Transport`

Modul tingkat tinggi (`ApiClient`) tidak bergantung langsung pada implementasi detail tingkat rendah (`fetch` maupun `Tauri invoke`). Keduanya bergantung pada abstraksi `Transport`, yang disuntikkan lewat constructor (*Dependency Injection*).

```mermaid
classDiagram
  direction TB

  class ApiClient {
    <<High-Level Module>>
    -Transport transport
    -Session session
    +constructor(transport, session)
    +request(path, init)
    +login(email, password)
  }
  class Transport {
    <<abstract>>
    +send(path, init, token)*
    +download(path, token)*
    +login(email, password)*
    +logout()*
  }
  class TauriTransport {
    <<Low-Level: Desktop & Mobile>>
    +send(path, init)
    +login(email, password)
  }
  class HttpTransport {
    <<Low-Level: Preview Web>>
    +send(path, init, token)
    +login(email, password)
  }

  ApiClient --> Transport : bergantung pada abstraksi
  Transport <|-- TauriTransport : mengimplementasikan
  Transport <|-- HttpTransport : mengimplementasikan
```

**Alasan desain:** Kode UI SvelteKit cukup memanggil `client.request(...)` tanpa perlu `if (isTauri)` di setiap halaman, sekaligus memudahkan pengujian dengan *mock* `Transport`.

### 3b. Di Backend (Ruby): `RoomGeoCache` & `Middleware::Authenticate`

Di Ruby, DIP diterapkan melalui *constructor injection* terhadap kontrak *duck-typed*:
- `Helpers::RoomGeoCache` menerima `pool` (objek apa pun yang menyediakan `.with { |redis| ... }`) alih-alih mengunci diri pada instance `REDIS` global.
- `Middleware::Authenticate` menerima `app` (objek apa pun yang memenuhi kontrak Rack `#call(env)`) alih-alih bergantung langsung pada class `App < Roda`.

```mermaid
classDiagram
  direction TB

  class RoomGeoCache["Helpers::RoomGeoCache"] {
    <<High-Level Module>>
    -pool
    +initialize(pool, ttl)
    +inside?(room_id, lat, lon, acc)
  }
  class PoolContract["Kontrak ConnectionPool (duck-typed)"] {
    <<abstraction>>
    +with(block)*
  }
  class RedisPool["REDIS (ConnectionPool)"] {
    <<Production>>
    +with(block)
  }
  class FakePool["Stub / Fake Pool"] {
    <<Unit Test>>
    +with(block)
  }

  RoomGeoCache --> PoolContract : bergantung pada kontrak .with
  PoolContract <|.. RedisPool
  PoolContract <|.. FakePool

  class Authenticate["Middleware::Authenticate"] {
    <<High-Level Module>>
    -app
    +initialize(app)
    +call(env)
  }
  class RackApp["Kontrak Rack App (duck-typed)"] {
    <<abstraction>>
    +call(env)*
  }
  class App["App < Roda"] {
    <<Production>>
    +call(env)
  }

  Authenticate --> RackApp : bergantung pada kontrak #call
  RackApp <|.. App
```

**Alasan desain:** `RoomGeoCache` dan `Middleware::Authenticate` dapat diuji secara terisolasi (*unit test*) dengan menyuntikkan *stub/fake object* tanpa perlu menjalankan server Redis atau seluruh stack Roda.

---

## 4. Interface Segregation Principle (ISP) — Gaya Ruby (Module Mixin)

Karena Ruby memakai *duck typing* tanpa keyword `interface`, pemisahan kontrak perilaku diterapkan dengan memecah **module mixin** menjadi unit-unit kecil sesuai kebutuhan, bukan satu module raksasa yang memaksa semua class mewarisi method yang tidak dipakai.

```mermaid
classDiagram
  direction TB

  class Authenticable["Modules::Authenticable"] {
    <<module>>
    +authenticate!()
    +authorize!(roles)
  }
  class ConcernsAttributes["Concerns::Attributes"] {
    <<module>>
    +parse_date()
    +parse_integer_id()
  }
  class WriteSupport["Schedules::WriteSupport"] {
    <<module>>
    +lock_slots()
    +overlap!()
  }
  class RoleAssignment["Users::RoleAssignment"] {
    <<module>>
    +sync_roles!()
    +last_admin?()
  }

  class Controller
  class SchCreate["Schedules::CreateService"]
  class UsrCreate["Users::CreateService"]
  class MarkAbsent["Attendances::MarkAbsentService"]

  Controller ..|> Authenticable : include
  SchCreate ..|> ConcernsAttributes : include
  SchCreate ..|> WriteSupport : include
  UsrCreate ..|> RoleAssignment : include
  MarkAbsent ..|> ConcernsAttributes : include
```

**Alasan desain:** `Users::CreateService` hanya mengambil `RoleAssignment` tanpa dibebani method *advisory lock* milik `WriteSupport`, sedangkan `MarkAbsentService` hanya mengambil `Concerns::Attributes`.
