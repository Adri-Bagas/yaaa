module Admin
  class ScheduleService < TimetableService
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

    def resource
      'schedule'
    end

    def dataset
      Schedule.active
    end

    def save(record)
      day = integer(@body['day_of_week'])
      return failure('invalid_day_of_week', status: 422) unless (1..7).cover?(day)

      times = ScheduleTime.range(@body['start_time'], @body['end_time'])
      return failure('invalid_time', status: 422) unless times

      attrs = { day_of_week: day, start_time: times[0], end_time: times[1] }
      { study_group: StudyGroup, subject: Subject, teacher: Teacher, room: Room }.each do |name, model|
        key = :"#{name}_id"
        id = integer(@body[key.to_s])
        return failure("#{name}_not_found", status: 404) unless id && model.active.first(id: id)

        attrs[key] = id
      end

      error = ScheduleOverlap.error(dataset, attrs, excluding: record&.id)
      return failure(error, status: 409) if error

      record ||= Schedule.new
      record.set(attrs).save
      saved(ScheduleSerializer.render_as_hash(record))
    end

    def destroy(record)
      soft_delete(record)
    end
  end
end
