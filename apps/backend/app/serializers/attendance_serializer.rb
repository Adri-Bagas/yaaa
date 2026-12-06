require 'time'
require 'blueprinter'

# JSON shape for one attendance row.
class AttendanceSerializer < Blueprinter::Base
  identifier :id

  fields :schedule_id, :status

  field :subject do |attendance|
    attendance.schedule&.subject&.name
  end

  field :attendance_date do |attendance|
    attendance.attendance_date&.iso8601
  end

  field :check_in_time do |attendance|
    attendance.check_in_time&.iso8601
  end
end
