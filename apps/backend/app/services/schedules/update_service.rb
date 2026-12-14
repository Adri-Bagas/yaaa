module Schedules
  # Updates a lesson slot, ignoring the row itself in the overlap check.
  class UpdateService < Service
    include Concerns::Attributes
    include WriteSupport

    def initialize(id:, attributes:)
      @id = id
      @attributes = attributes.is_a?(Hash) ? attributes : {}
    end

    private

    def perform
      attrs, error = schedule_attributes(@attributes)
      return error if error

      schedule = DB.transaction do
        record = Schedule.active.for_update.first(id: @id)
        raise WriteError.new('schedule_not_found', status: 404) unless record

        ensure_references!(attrs)
        lock_slots(attrs)
        overlap!(attrs, excluding: record.id)
        record.update(attrs)
        record
      end

      Helpers::CommsEventEmitter.emit('directory.changed', { kind: 'schedule', id: schedule.id })
      success(ScheduleSerializer.render_as_hash(schedule), status: 200)
    rescue WriteError => e
      failure(e.message, status: e.status)
    rescue Sequel::ForeignKeyConstraintViolation
      failure('schedule_conflict', status: 409)
    rescue Sequel::ValidationFailed, Sequel::CheckConstraintViolation
      failure('invalid_schedule', status: 422)
    end
  end
end
