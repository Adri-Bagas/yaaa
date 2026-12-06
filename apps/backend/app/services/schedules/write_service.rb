module Schedules
  class WriteService < Service
    def initialize(action, id: nil, body: {})
      @action = action
      @id = id
      @body = body
    end

    def self.list(filters)
      schedules = Schedule.active
      %w[study_group_id teacher_id].each do |key|
        next if filters[key].to_s.empty?

        id = Integer(filters[key].to_s, 10, exception: false)
        schedules = id ? schedules.where(key.to_sym => id) : schedules.where(Sequel.lit('FALSE'))
      end
      schedules.order(:day_of_week, :start_time, :id).eager(:study_group, :teacher, :subject, :room)
    end

    private

    def perform
      @action == :destroy ? destroy : save
    rescue Sequel::ValidationFailed, Sequel::CheckConstraintViolation
      failure("invalid_schedule", status: 422)
    rescue Sequel::UniqueConstraintViolation, Sequel::ForeignKeyConstraintViolation
      failure("schedule_conflict", status: 409)
    end

    def dataset
      Schedule.active
    end

    def save
      day = integer(@body['day_of_week'])
      return failure('invalid_day_of_week', status: 422) unless (1..7).cover?(day)

      times = ScheduleTime.range(@body['start_time'], @body['end_time'])
      return failure('invalid_time', status: 422) unless times

      DB.transaction do
        record = dataset.for_update.first(id: @id) if @id
        return failure('schedule_not_found', status: 404) if @id && !record
        attrs = { day_of_week: day, start_time: times[0], end_time: times[1] }
        { study_group: StudyGroup, subject: Subject, teacher: Teacher, room: Room }.each do |name, model|
          key = :"#{name}_id"
          id = integer(@body[key.to_s])
          return failure("#{name}_not_found", status: 404) unless id && model.active.lock_style('FOR SHARE').first(id: id)

          attrs[key] = id
        end

        DB.run(Sequel.lit('SELECT pg_advisory_xact_lock(hashtext(?), hashtext(?))', 'yaaa:schedule:group', "#{attrs[:study_group_id]}:#{day}"))
        DB.run(Sequel.lit('SELECT pg_advisory_xact_lock(hashtext(?), hashtext(?))', 'yaaa:schedule:teacher', "#{attrs[:teacher_id]}:#{day}"))
        error = ScheduleOverlap.error(dataset, attrs, excluding: record&.id)
        return failure(error, status: 409) if error

        record ||= Schedule.new
        record.set(attrs).save
        success(ScheduleSerializer.render_as_hash(record), status: @id ? 200 : 201)
      end
    end

    def destroy
      DB.transaction do
        record = dataset.for_update.first(id: @id)
        return failure('schedule_not_found', status: 404) unless record
        record.update(deleted_at: Time.now)
        success(status: 204)
      end
    end

    def integer(value)
      return value if value.is_a?(Integer)
      return unless value.is_a?(String) && value.match?(/\A[+-]?\d+\z/)

      Integer(value, 10, exception: false)
    end
  end
end
