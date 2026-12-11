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

  # The student screen does not need these; teacher endpoints pass the eager
  # loaded student and group names so one serializer serves both screens.
  field :student do |request, options|
    student = options[:student] || request.associations[:student]
    student && { id: student.id, name: student.name, nis: student.local_student_id }
  end

  field :study_group do |request, options|
    if options.key?(:study_group)
      options[:study_group]
    else
      options[:group_names]&.[](request.student_id)
    end
  end
end
