module Schedules
  class RemoveService < Service
    def initialize(id:)
      @id = id
    end

    private

    def perform
      schedule = Schedule.active.first(id: @id)
      return failure('schedule_not_found', status: 404) unless schedule

      schedule.update(deleted_at: Time.now)
      success(status: 204)
    end
  end
end
