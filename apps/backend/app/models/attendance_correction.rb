class AttendanceCorrection < Sequel::Model
  many_to_one :attendance
  many_to_one :corrector, class: :User, key: :corrected_by
  many_to_one :request_attendance
end
