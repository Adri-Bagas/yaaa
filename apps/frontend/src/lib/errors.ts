// Backend error codes → human-readable Indonesian.
//
// The API answers with one of these shapes:
//   { "errors": ["code", ...] }   // service validation
//   { "error": "code" }           // halted request
//
// Components should not print a raw code. Use `errorMessage(body)` for one line
// or `errorMessages(body)` when a form wants to list every problem. Unknown
// codes fall back to a generic sentence so English or snake_case never reaches
// the user.

export type ErrorBody = { errors?: unknown; error?: unknown };

// Keep sentences short, sentence case, and without a trailing period, matching
// the wording used across the app.
export const ERROR_MESSAGES: Record<string, string> = {
  academic_year_exists: "Tahun ajaran itu sudah ada",
  academic_year_fixed: "Tahun ajaran aktif tidak bisa diubah",
  academic_year_not_found: "Tahun ajaran tidak ditemukan",
  account_not_found: "Akun tidak ditemukan",
  attendance_already_recorded: "Absensi untuk pelajaran ini sudah tercatat",
  attendance_conflict: "Absensi bertabrakan dengan data lain",
  attendance_invalid: "Data absensi tidak valid",
  attendance_not_today: "Hanya absensi hari ini yang bisa diubah",
  attendance_window_closed: "Waktu absen sudah ditutup",
  cannot_deactivate_self: "Kamu tidak bisa menonaktifkan akunmu sendiri",
  cohort_year_required: "Angkatan wajib diisi",
  current_password_required: "Kata sandi sekarang wajib diisi",
  date_range_too_long: "Rentang tanggal terlalu panjang",
  device_id_required: "ID perangkat wajib diisi",
  device_not_active: "Perangkat ini sudah tidak aktif",
  device_not_found: "Perangkat tidak ditemukan",
  device_not_registered: "Perangkat belum terdaftar",
  device_or_key_already_exists: "Perangkat atau kunci ini sudah terdaftar",
  email_already_exists: "Email itu sudah dipakai akun lain",
  email_required: "Email wajib diisi",
  employee_number_required: "Nomor pegawai wajib diisi",
  employee_number_taken: "Nomor pegawai itu sudah dipakai",
  enrollment_already_exists: "Siswa sudah terdaftar di kelas ini",
  enrollment_not_found: "Data kelas siswa tidak ditemukan",
  field_requires_admin: "Hanya admin yang boleh mengubah kolom itu",
  file_not_found: "Berkas tidak ditemukan",
  file_too_large: "Ukuran berkas terlalu besar. Maksimal 5 MB",
  file_type_not_allowed: "Jenis berkas tidak didukung. Gunakan PDF, JPG atau PNG",
  forbidden: "Kamu tidak punya akses ke bagian ini",
  future_date: "Tanggal tidak boleh di masa depan",
  group_not_found: "Kelas tidak ditemukan",
  homeroom_teacher_not_found: "Guru wali kelas tidak ditemukan",
  invalid_academic_year: "Tahun ajaran tidak valid",
  invalid_credentials: "Email atau kata sandi salah",
  invalid_current_password: "Kata sandi sekarang salah",
  invalid_date: "Tanggal tidak valid",
  invalid_date_range: "Rentang tanggal tidak valid",
  invalid_day_of_week: "Hari tidak valid",
  invalid_ed25519_public_key: "Kunci perangkat tidak valid",
  invalid_email: "Format email tidak valid",
  invalid_end_date: "Tanggal selesai tidak valid",
  invalid_grade_level: "Tingkat kelas tidak valid",
  invalid_is_active: "Status aktif tidak valid",
  invalid_json: "Data yang dikirim tidak valid",
  invalid_json_body: "Data yang dikirim tidak valid",
  invalid_kind: "Jenis pengajuan tidak valid",
  invalid_nonce: "Sesi keamanan tidak valid",
  invalid_or_expired_enrollment_token: "Tautan pendaftaran perangkat sudah kedaluwarsa",
  invalid_or_expired_nonce: "Sesi keamanan sudah kedaluwarsa",
  invalid_request_kind: "Jenis pengajuan tidak valid",
  invalid_schedule: "Jadwal tidak valid",
  invalid_signature: "Tanda tangan perangkat tidak valid",
  invalid_start_date: "Tanggal mulai tidak valid",
  invalid_status: "Status tidak valid",
  invalid_subject: "Mata pelajaran tidak valid",
  invalid_time: "Jam tidak valid",
  invalid_timestamp: "Waktu perangkat tidak valid",
  last_admin_required: "Harus ada minimal satu admin",
  lesson_not_on_date: "Pelajaran tidak berlangsung pada tanggal itu",
  local_student_id_required: "NIS wajib diisi",
  location_inaccurate: "Akurasi lokasi terlalu rendah",
  location_outside_radius: "Kamu berada di luar area absen",
  location_required: "Lokasi wajib diaktifkan untuk absen",
  name_required: "Nama wajib diisi",
  national_student_id_required: "NISN wajib diisi",
  network_error: "Tidak bisa terhubung ke server. Periksa koneksimu lalu coba lagi",
  not_enrolled: "Akun ini belum terdaftar di sekolah",
  not_found: "Data yang diminta tidak ditemukan",
  no_updatable_fields: "Tidak ada data yang bisa diubah",
  no_active_academic_year: "Belum ada tahun ajaran aktif. Aktifkan tahun ajaran terlebih dahulu",
  password_too_short: "Kata sandi minimal 8 karakter",
  password_unchanged: "Kata sandi baru harus berbeda dari yang sekarang",
  public_key_required: "Kunci perangkat wajib diisi",
  reason_required: "Alasan wajib diisi",
  reason_too_long: "Alasan terlalu panjang",
  request_already_processed: "Pengajuan ini sudah diproses",
  request_invalid: "Pengajuan tidak valid",
  request_not_found: "Pengajuan tidak ditemukan",
  request_reason_required: "Alasan pengajuan wajib diisi",
  request_reason_too_long: "Alasan pengajuan terlalu panjang",
  request_replayed: "Permintaan yang sama sudah pernah dikirim",
  role_already_exists: "Peran itu sudah ada",
  role_name_required: "Nama peran wajib diisi",
  role_not_found: "Peran tidak ditemukan",
  roles_must_be_array: "Daftar peran tidak valid",
  room_already_exists: "Ruang itu sudah ada",
  room_in_use: "Ruang masih dipakai jadwal",
  room_name_required: "Nama ruang wajib diisi",
  room_not_found: "Ruang tidak ditemukan",
  schedule_conflict: "Jadwal bertabrakan dengan pelajaran lain",
  schedule_not_found: "Jadwal tidak ditemukan",
  signature_required: "Tanda tangan perangkat wajib dikirim",
  signature_verification_unavailable: "Verifikasi perangkat sedang tidak tersedia",
  staff_not_found: "Data staff tidak ditemukan",
  stale_timestamp: "Waktu perangkat sudah kedaluwarsa",
  status_unchanged: "Status tidak berubah",
  student_not_enrolled: "Siswa belum terdaftar di kelas",
  student_not_found: "Siswa tidak ditemukan",
  student_number_taken: "NIS atau NISN itu sudah dipakai",
  student_profile_not_found: "Profil siswa tidak ditemukan",
  study_group_name_taken: "Nama kelas itu sudah dipakai",
  study_group_not_found: "Kelas tidak ditemukan",
  subject_already_exists: "Mata pelajaran itu sudah ada",
  subject_in_use: "Mata pelajaran masih dipakai jadwal",
  subject_name_required: "Nama mata pelajaran wajib diisi",
  subject_not_found: "Mata pelajaran tidak ditemukan",
  teacher_not_found: "Guru tidak ditemukan",
  teacher_profile_not_found: "Profil guru tidak ditemukan",
  unauthorized: "Kamu perlu masuk terlebih dahulu",
  unknown_roles: "Ada peran yang tidak dikenal",
  unsupported_upload: "Jenis unggahan ini belum didukung",
  user_already_has_bound_device: "Akun ini sudah terhubung ke perangkat lain",
  user_already_inactive: "Akun ini sudah nonaktif",
  user_does_not_have_role: "Akun ini tidak punya peran tersebut",
  user_id_not_editable: "Akun pemilik data tidak bisa diubah dari sini",
  user_inactive: "Akun ini sedang nonaktif",
  user_not_found: "Akun tidak ditemukan",
  venue_name_required: "Nama gedung wajib diisi",
  venue_not_found: "Gedung tidak ditemukan",
  year_required: "Tahun ajaran wajib diisi",
};

export const GENERIC_ERROR = "Terjadi kesalahan. Coba lagi";

// Fallback when the body carries no code we know, chosen from the HTTP status
// so an empty 403 or a 500 still says something useful.
export const STATUS_MESSAGES: Record<number, string> = {
  400: "Data yang dikirim tidak valid",
  401: "Kamu perlu masuk terlebih dahulu",
  403: "Kamu tidak punya akses ke bagian ini",
  404: "Data yang diminta tidak ditemukan",
  409: "Data ini sudah ada atau sudah diproses",
  413: "Data yang dikirim terlalu besar",
  422: "Data yang dikirim belum lengkap atau tidak valid",
  429: "Terlalu banyak percobaan. Coba lagi nanti",
  500: "Server sedang bermasalah. Coba lagi nanti",
  502: "Server sedang bermasalah. Coba lagi nanti",
  503: "Server sedang bermasalah. Coba lagi nanti",
  504: "Server sedang bermasalah. Coba lagi nanti",
};

export function statusMessage(status: number): string {
  return STATUS_MESSAGES[status] ?? GENERIC_ERROR;
}

function collectCodes(value: unknown): string[] {
  if (typeof value === "string") return value.trim() ? [value.trim()] : [];
  if (Array.isArray(value)) return value.flatMap(collectCodes);
  return [];
}

// Reads either backend shape and returns its codes in order, without duplicates.
export function errorCodes(body: unknown): string[] {
  if (!body || typeof body !== "object") return [];
  const record = body as ErrorBody;
  const codes = [...collectCodes(record.errors), ...collectCodes(record.error)];
  return [...new Set(codes)];
}

// The first known code wins, so a form shows the most relevant sentence.
export function errorMessage(body: unknown, fallback = GENERIC_ERROR): string {
  for (const code of errorCodes(body)) {
    const message = ERROR_MESSAGES[code];
    if (message) return message;
  }
  return fallback;
}

// Every known code translated once, for forms that want to list all problems.
export function errorMessages(body: unknown, fallback = GENERIC_ERROR): string[] {
  const messages = errorCodes(body)
    .map((code) => ERROR_MESSAGES[code])
    .filter((message): message is string => Boolean(message));
  return messages.length > 0 ? [...new Set(messages)] : [fallback];
}
