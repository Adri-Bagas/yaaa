require 'date'

# A teacher approves or rejects a student's excused/sick request.
#
# Approving writes an excused/sick attendance for each of the student's lessons on the requested dates:
#   - no record yet        -> insert it, linked to the request
#   - absent (auto-marked) -> change it, and log the change as a correction
#   - present, late, or already excused/sick -> leave it alone
class ReviewAttendanceRequestService
  MAX_REASON = 500

  # Pure: decides what to do for each lesson. `lessons` are [schedule_id, date] pairs,
  # `existing` maps [schedule_id, date] to the current status.
  def self.plan(lessons, existing)
    lessons.each_with_object({ insert: [], overwrite: [], keep: [] }) do |key, plan|
      case existing[key]
      when nil then plan[:insert] << key
      when 'absent' then plan[:overwrite] << key
      else plan[:keep] << key
      end
    end
  end

  def self.approve(scope:, request_id:, now: Time.now)
    new(scope, request_id, now).approve
  end

  def self.reject(scope:, request_id:, reason:, now: Time.now)
    new(scope, request_id, now).reject(reason)
  end

  def initialize(scope, request_id, now)
    @scope = scope
    @request_id = request_id
    @now = now
  end

  def approve
    within_open_request do |request, group_id|
      schedules = Schedule.for_group(group_id)
      lessons = request.dates.flat_map do |date|
        schedules.select { |s| s.on?(date) }.map { |s| [s.id, date] }
      end
      rows = Attendance.for_student(student_id: request.student_id, schedule_ids: schedules.map(&:id),
                                    dates: request.dates)
      by_key = rows.to_h { |a| [[a.schedule_id, a.attendance_date], a] }
      plan = self.class.plan(lessons, by_key.transform_values(&:status))
      kind = request.request_status
      note = "Pengajuan #{kind == 'sick' ? 'sakit' : 'izin'} disetujui"

      plan[:insert].each do |schedule_id, date|
        Attendance.dataset.insert_conflict.insert(
          student_id: request.student_id, schedule_id: schedule_id, attendance_date: date,
          status: kind, status_notes: note, request_attendance_id: request.id
        )
      end
      plan[:overwrite].each do |key|
        attendance = by_key.fetch(key)
        attendance.update(status: kind, status_notes: note, request_attendance_id: request.id)
        AttendanceCorrection.create(attendance_id: attendance.id, from_status: 'absent', to_status: kind,
                                    reason: "#{note}: #{request.request_reason}", corrected_by: @scope.user_id,
                                    request_attendance_id: request.id, created_at: @now)
      end

      request.update(status: 'accepted', closed_by: @scope.user_id, closed_at: @now)
      ServiceResult.ok({ request: request, written: plan[:insert].size + plan[:overwrite].size,
                         kept: plan[:keep].size })
    end
  end

  def reject(reason)
    reason = reason.to_s.strip
    return ServiceResult.fail(:invalid, 'Alasan penolakan wajib diisi') if reason.empty?
    return ServiceResult.fail(:invalid, "Alasan paling panjang #{MAX_REASON} karakter") if reason.length > MAX_REASON

    within_open_request do |request, _group_id|
      request.update(status: 'rejected', reject_reason: reason, closed_by: @scope.user_id, closed_at: @now)
      ServiceResult.ok({ request: request })
    end
  end

  private

  # Locks the request, checks it is still on review and that this teacher may review it
  def within_open_request
    DB.transaction do
      request = RequestAttendance.locked(@request_id)
      next ServiceResult.fail(:not_found, 'Pengajuan tidak ditemukan') unless request

      group_id = StudentEnrollment.active_group_id(request.student_id)
      next ServiceResult.fail(:forbidden, 'Siswa ini bukan di kelas yang kamu ajar') unless @scope.reviews_group?(group_id)
      next ServiceResult.fail(:conflict, 'Pengajuan ini sudah diproses') unless request.status == 'on_review'

      yield request, group_id
    end
  end
end
