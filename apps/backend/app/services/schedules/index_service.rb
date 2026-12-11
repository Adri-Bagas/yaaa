module Schedules
  # Admin list for GET /api/admin/schedules, optionally filtered by class or
  # teacher. A malformed id is refused instead of silently returning [].
  class IndexService < Service
    include Concerns::Attributes

    FILTER_CODES = {
      'study_group_id' => 'invalid_study_group_id',
      'teacher_id' => 'invalid_teacher_id'
    }.freeze

    def initialize(filters:)
      @filters = filters.is_a?(Hash) ? filters : {}
    end

    private

    def perform
      schedules = Schedule.active
      FILTER_CODES.each do |key, code|
        raw = @filters[key].to_s.strip
        next if raw.empty?

        id = parse_integer_id(raw)
        return failure(code, status: 422) unless id

        schedules = schedules.where(key.to_sym => id)
      end

      schedules = schedules.order(:day_of_week, :start_time, :id)
                           .eager(:study_group, :teacher, :subject, :room)
      success(ScheduleSerializer.render_as_hash(schedules.all))
    end
  end
end
