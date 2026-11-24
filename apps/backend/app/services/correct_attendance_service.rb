require 'date'

# A teacher changes one student's status for one lesson on one date.
# The reason is required, and every change writes an AttendanceCorrection row (who, when, from, to, why).
class CorrectAttendanceService
  STATUSES = %w[present late excused sick absent].freeze
  MAX_REASON = 500

  def self.call(scope:, params:, now: Time.now)
    new(scope, params, now).call
  end

  def initialize(scope, params, now)
    @scope = scope
    @params = params
    @now = now
  end

  def call
    status = @params['status'].to_s
    return fail(:invalid, 'Pilih status yang benar') unless STATUSES.include?(status)

    reason = @params['reason'].to_s.strip
    return fail(:invalid, 'Alasan perubahan wajib diisi') if reason.empty?
    return fail(:invalid, "Alasan paling panjang #{MAX_REASON} karakter") if reason.length > MAX_REASON

    date = parse_date(@params['date'])
    return fail(:invalid, 'Tanggal tidak valid') unless date
    return fail(:invalid, 'Tanggal belum terjadi') if date > @now.to_date

    schedule = Schedule.find_live(@params['schedule_id'].to_i)
    return fail(:not_found, 'Jadwal tidak ditemukan') unless schedule
    return fail(:forbidden, 'Kamu bukan pengajar atau wali kelas ini') unless @scope.manages_schedule?(schedule)
    return fail(:invalid, 'Pelajaran ini tidak ada di tanggal itu') unless schedule.on?(date)

    student_id = @params['student_id'].to_i
    return fail(:invalid, 'Siswa tidak terdaftar di kelas ini') unless schedule.active_student_ids.include?(student_id)

    DB.transaction do
      attendance = Attendance.locked(student_id: student_id, schedule_id: schedule.id, date: date)
      from = attendance&.status
      next @result = fail(:invalid, 'Status sudah sama, tidak ada yang diubah') if from == status

      if attendance
        attendance.update(status: status, status_notes: reason)
      else
        attendance = Attendance.create(student_id: student_id, schedule_id: schedule.id,
                                       attendance_date: date, status: status, status_notes: reason)
      end
      correction = AttendanceCorrection.create(attendance_id: attendance.id, from_status: from, to_status: status,
                                               reason: reason, corrected_by: @scope.user_id, created_at: @now)
      @result = ServiceResult.ok({ attendance: attendance, correction: correction })
    end

    @result
  rescue Sequel::UniqueConstraintViolation
    fail(:conflict, 'Siswa baru saja absen. Muat ulang lalu coba lagi')
  end

  private

  def parse_date(value)
    value.to_s.empty? ? @now.to_date : Date.iso8601(value.to_s)
  rescue Date::Error
    nil
  end

  def fail(code, message) = ServiceResult.fail(code, message)
end
