module Schedules
  class ScheduleTime
    def self.normalize(value)
      return unless value.is_a?(String)

      time = value.strip.tr('.', ':')
      time if time.match?(/\A(?:[01]\d|2[0-3]):[0-5]\d\z/)
    end

    def self.range(start_time, end_time)
      start_time = normalize(start_time)
      end_time = normalize(end_time)
      [start_time, end_time] if start_time && end_time && start_time < end_time
    end
  end
end
