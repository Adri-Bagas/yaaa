require 'date'
require 'blueprinter'

# JSON shape shared by the student request list and the teacher review screens.
class AttendanceRequestSerializer < Blueprinter::Base
  identifier :id

  field :kind do |request|
    request.status
  end

  field :start_date do |request|
    request.start_date&.iso8601
  end

  field :end_date do |request|
    (request.end_date || request.start_date)&.iso8601
  end

  field :days do |request|
    finish = request.end_date || request.start_date
    next 0 unless request.start_date && finish

    (finish - request.start_date).to_i + 1
  end

  field :reason do |request|
    request.request_reason
  end

  field :status do |request|
    request.request_status
  end

  field :reject_reason

  field :has_file do |request|
    !request.file_url.to_s.empty?
  end

  field :file_type do |request|
    Attendances::RequestFileStore.type_for(request.file_url)
  end

  field :created_at do |request|
    request.created_at&.iso8601
  end

  field :closed_at do |request|
    request.closed_at&.iso8601
  end

  field :closed_by do |request|
    request.closed_by_user&.name
  end

  # The student screen does not need these, but the shared ReviewRequest shape
  # declares them. Teacher endpoints can fill them in later.
  field :student do |_request|
    nil
  end

  field :study_group do |_request|
    nil
  end
end
