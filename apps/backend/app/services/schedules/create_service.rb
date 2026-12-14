module Schedules
  # Creates a lesson slot after checking that neither the class nor the
  # teacher already has an overlapping lesson that day.
  class CreateService < Service
    include Concerns::Attributes
    include WriteSupport

    def initialize(attributes:)
      @attributes = attributes.is_a?(Hash) ? attributes : {}
    end

    private

    def perform
      attrs, error = schedule_attributes(@attributes)
      return error if error

      schedule = DB.transaction do
        ensure_references!(attrs)
        lock_slots(attrs)
        overlap!(attrs)
        Schedule.create(attrs)
      end

      Helpers::CommsEventEmitter.emit('directory.changed', { kind: 'schedule', id: schedule.id })
      success(ScheduleSerializer.render_as_hash(schedule), status: 201)
    rescue WriteError => e
      failure(e.message, status: e.status)
    rescue Sequel::ForeignKeyConstraintViolation
      failure('schedule_conflict', status: 409)
    rescue Sequel::ValidationFailed, Sequel::CheckConstraintViolation
      failure('invalid_schedule', status: 422)
    end
  end
end
