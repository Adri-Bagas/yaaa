module Schedules
  # Shared parsing and slot guards for schedule create/update.
  #
  # The overlap rule is check-then-write, so the check and the write have to
  # share one transaction; the advisory locks make two requests for the same
  # class/day (or teacher/day) take turns, while different slots do not wait.
  module WriteSupport
    private

    # Resolved on use so loading this file does not require the models (tests
    # that only exercise routing load it without a database).
    def reference_models
      { study_group_id: StudyGroup, subject_id: Subject, teacher_id: Teacher, room_id: Room }
    end

    def schedule_attributes(body)
      day = parse_integer_id(body['day_of_week'])
      return [nil, failure('invalid_day_of_week', status: 422)] unless (1..7).cover?(day)

      times = ScheduleTime.range(body['start_time'], body['end_time'])
      return [nil, failure('invalid_time', status: 422)] unless times

      attrs = { day_of_week: day, start_time: times[0], end_time: times[1] }
      reference_models.each_key do |key|
        id = parse_integer_id(body[key.to_s])
        return [nil, failure(not_found_code(key), status: 404)] unless id

        attrs[key] = id
      end

      [attrs, nil]
    end

    def ensure_references!(attrs)
      reference_models.each do |key, model|
        next if model.active.where(id: attrs[key]).any?

        raise WriteError.new(not_found_code(key), status: 404)
      end
    end

    def lock_slots(attrs)
      lock('yaaa:schedule:group', "#{attrs[:study_group_id]}:#{attrs[:day_of_week]}")
      lock('yaaa:schedule:teacher', "#{attrs[:teacher_id]}:#{attrs[:day_of_week]}")
    end

    def overlap!(attrs, excluding: nil)
      error = ScheduleOverlap.error(Schedule.active, attrs, excluding: excluding)
      raise WriteError.new(error, status: 409) if error
    end

    def lock(namespace, value)
      DB.run(Sequel.lit('SELECT pg_advisory_xact_lock(hashtext(?), hashtext(?))', namespace, value))
    end

    def not_found_code(key)
      "#{key.to_s.delete_suffix('_id')}_not_found"
    end
  end
end
