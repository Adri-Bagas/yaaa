require 'date'

module Attendances
  # Creates one excused/sick request for the logged-in student.
  class RequestCreateService < Service
    # TECH DEBT(configs): request kinds and the reason length limit belong in
    # the configs table.
    KINDS = %w[excused sick].freeze
    MAX_REASON_LENGTH = 500

    def initialize(user:, params:)
      @user = user
      @params = params
      @file_store = RequestFileStore.new
    end

    private

    def perform
      student = @user.student
      return failure('student_profile_not_found', status: 403) unless student

      kind = value('kind')
      return failure('invalid_request_kind', status: 422) unless KINDS.include?(kind)

      start_date = parse_date(value('start_date'))
      return failure('invalid_start_date', status: 422) unless start_date

      raw_end_date = value('end_date')
      end_date = raw_end_date.empty? ? start_date : parse_date(raw_end_date)
      return failure('invalid_end_date', status: 422) unless end_date
      return failure('invalid_date_range', status: 422) if end_date < start_date

      reason = value('reason')
      return failure('request_reason_required', status: 422) if reason.empty?
      return failure('request_reason_too_long', status: 422) if reason.length > MAX_REASON_LENGTH

      basename = @file_store.save(file)
      request = RequestAttendance.create(
        student_id: student.id,
        start_date: start_date,
        end_date: end_date,
        request_reason: reason,
        file_url: basename,
        request_status: 'on_review',
        status: kind
      )

      active_year = AcademicYear.active.first
      group_id = active_year && StudentEnrollment.active.where(student_id: student.id, academic_year_id: active_year.id).get(:study_group_id)
      if active_year && group_id
        Helpers::CommsEventEmitter.emit('request.created', {
          request_id: request.id,
          student_user_id: @user.id,
          student_name: @user.name,
          study_group_id: group_id,
          academic_year_id: active_year.id,
          kind: kind,
          start_date: start_date.iso8601,
          end_date: end_date.iso8601,
          reason: reason
        })
      end

      success(request, status: 201)
    rescue RequestFileStore::InvalidFile => e
      failure(e.code, status: 422)
    rescue Sequel::ValidationFailed
      @file_store.delete(basename) if basename
      failure('request_invalid', status: 422)
    rescue StandardError
      @file_store.delete(basename) if basename
      raise
    end

    def value(key)
      @params[key].to_s.strip
    end

    def file
      @params['file']
    end

    def parse_date(raw)
      return nil if raw.empty?

      Date.iso8601(raw)
    rescue Date::Error
      nil
    end
  end
end
