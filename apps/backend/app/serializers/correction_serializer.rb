require 'blueprinter'

# One entry of a student's attendance correction trail.
class CorrectionSerializer < Blueprinter::Base
  identifier :id

  fields :from_status, :to_status, :reason, :request_attendance_id

  field :by do |correction|
    correction.corrector&.name
  end

  field :at do |correction|
    correction.created_at&.iso8601
  end
end
