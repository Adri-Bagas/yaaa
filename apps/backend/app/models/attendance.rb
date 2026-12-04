class Attendance < Sequel::Model
  plugin :timestamps

  many_to_one :student
  many_to_one :schedule
  many_to_one :request_attendance
  one_to_many :corrections, class: :AttendanceCorrection, key: :attendance_id

  dataset_module do
    def active
      where(deleted_at: nil)
    end
  end
end
