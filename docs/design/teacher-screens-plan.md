# Teacher, homeroom and admin screens: design plan

Same world as the student app (DESIGN.md, "Papan Jadwal Pelajaran"): green band header, rows on 1px rules, the 68px time column with `ke-N`, status by shape (`StatusMark`) and label, Lexend, flat, light and dark. Nothing here adds a new colour, shadow or motion.

## Shell and navigation

- **Phone (< 1024px):** the band header and a fixed text-only bottom nav, as for students. Teacher tabs: *Hari ini*, *Pengajuan*, *Wali kelas* (only for a homeroom teacher), *Saya*.
- **Desktop (>= 1024px):** the band runs full width and carries the same tabs as a text row on its right (active tab: Chalk text with the 3px Action marker under it, the band's equivalent of the bottom-nav marker). The bottom nav is hidden. Content uses a real two-pane or table layout instead of a centred phone column.
- **Admin:** a desktop-first area at `/admin`. On desktop a left column lists the sections as 56px link rows (Tahun ajaran, Kelas, Siswa, Guru, Mapel, Ruang, Jadwal, Akun); on phone the same list is the `/admin` index and each section is its own page with a back header.
- **Routing after login:** the login response carries `roles`. Students go to `/beranda`, teachers (subject or homeroom) to `/guru`, admin-only accounts to `/admin`. A teacher who is also admin finds *Kelola data sekolah* under *Saya*.

## 1. Guru mapel, while teaching

**Hari ini (`/guru`)**
- First: band with the date, "Sekarang 07.32 · Jam ke-2 (7A) absen dibuka", and how many lessons today.
- Timetable rows: time column (`ke-N` of the kelas' own day, so it matches what students see), subject + karton tag, "7A · R. 12 · Absen dibuka" meta line, the lesson's `WindowStrip` when the window is open, and four counts as a line of chips: Hadir, Terlambat, Izin/Sakit, Belum absen (and Alpa once the window is over). Counts poll every 20s while any lesson is open.
- Phone: tapping a row opens the roster page. Desktop: the timetable column sits on the left (420px) and the selected lesson's roster fills the right; the open lesson is selected by default.
- States: loading line, error alert, empty state ("Tidak ada jadwal mengajar hari ini" plus a short line that schedules come from TU), a teacher with no schedules at all.

**Roster (`/guru/pelajaran/[id]?tanggal=`)**
- First: band with subject, kelas, time and window state; under it the counts and a `Segmented` filter: Semua, Belum, Hadir, Terlambat, Izin/Sakit, Alpa.
- Rows: NIS in the left column (tabular, Ink 3), name (bold, wraps to two lines then truncates), status chip with mark at right, "Belum absen" rendered as a dashed outline chip with no mark fill so it is a state of its own. Check-in time under the name.
- A row opens the correction panel inline (phone: expands under the row; desktop: same, inside the right pane): status choice as a radio group of chips, a required reason textarea, *Simpan perubahan*. The row then shows the trail: "Diubah oleh Bu Sari, 07.41: Belum absen ke Sakit · Surat dokter" for every correction, newest first.
- Live: polls every 20s while the window is open; a correction in progress is never overwritten by a poll.
- Date: a date input in the band lets a teacher open an earlier meeting of the same lesson; future dates are refused.

## 2. Approving izin/sakit (`/guru/pengajuan`)

- First: count of requests waiting, `Segmented` *Menunggu* / *Selesai*.
- List rows (68px column holds the date range start: day + month), student name, "7A · Sakit · 2 hari", reason truncated to one line, "Ada bukti" text when a file is attached.
- Phone: a row opens `/guru/pengajuan/[id]`. Desktop: list left (420px), detail right.
- Detail: student, NIS, kelas, kind chip, dates written out, reason, the proof (image inline; PDF in an embedded viewer with *Buka file* as the fallback), and two actions: *Setujui* (primary) and *Tolak* (secondary destructive, opens a required reason field). After approval the panel states how many lesson records were written and how many were left alone because the student was present or late.
- States: loading, empty ("Tidak ada pengajuan yang menunggu"), file missing on disk, already reviewed by someone else (409 with who closed it).
- Student side: a *Pengajuanmu* list under the request form's link in *Saya*, showing each request with Menunggu / Disetujui / Ditolak and the reject reason.

## 3. Wali kelas (`/guru/wali`)

- First: band with "Kelas 7A · Wali kelas", the date range (two date inputs, default: the current semester to today) and *Unduh CSV*.
- Summary line in the band: number of students, how many are under 75%.
- `Segmented` view switch: *Siswa*, *Mapel*, *Tanggal*.
  - **Siswa:** a table (desktop) / rows (phone): NIS, name, attendance %, hadir, terlambat, izin, sakit, alpa. Students under 75% sort first and carry a "Di bawah 75%" chip in Absent tones (text, not colour alone). Percent = (hadir + terlambat) / pertemuan tercatat, the same rule students see.
  - **Mapel:** each subject of the kelas with teacher, meetings recorded and kelas-wide %. Selecting a subject filters the Siswa table to it.
  - **Tanggal:** the days in range that have records, newest first, each with counts; a day opens a grid of students by lessons with status marks.
- Desktop: the table is full width with sticky header row; phone: two-line rows with % at right.
- States: not a homeroom teacher (the tab is hidden and the route explains it), no records in range, overlong names truncate with the full name in `title`.

## 4. Admin / TU (`/admin`)

- Each section is a list on rules plus a form. Desktop: section nav left, list centre, form right ("Tambah" or the selected row's edit). Phone: list, then the form below it.
- **Tahun ajaran:** list with the active one marked; *Jadikan aktif* (only one active, enforced in a transaction).
- **Kelas:** per active year: name, tingkat, wali kelas (select from teachers), student count.
- **Siswa:** search, create (name, NIS, NISN, angkatan, email, password), enrol into a kelas of the active year, move or remove.
- **Guru:** list, create (name, NIP, email, password).
- **Mapel** and **Ruang:** name + tingkat / name.
- **Jadwal:** pick a kelas, see its week as day columns (desktop) or a day `Segmented` (phone); add a lesson (day, start, end, mapel, guru, ruang). The server refuses overlaps for the kelas or the teacher.
- **Akun:** search users, set active/inactive, reset password (admin types a new temporary password; it is shown once).
- Forms follow DESIGN.md inputs: 48px fields, label above, errors as the Absent Soft alert under the form.

## Backend shape

- `AccessScope` decides what a user may see: taught study groups (from schedules), homeroom groups, admin. Every teacher/homeroom/admin controller asks it, and answers 403 otherwise.
- Services with tests: `CorrectAttendanceService`, `ReviewAttendanceRequestService`, `AttendanceRecap`, `CreateScheduleService` (overlap rule), `AccessScope`.
- Migrations: `attendance_corrections` (append-only, a trigger refuses UPDATE and DELETE), `study_groups.homeroom_teacher_id`, venue/room location columns nullable until location verification exists, seed roles.
