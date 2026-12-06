module Schedules
  class ScheduleOverlap
    def self.error(schedules, attrs, excluding: nil)
      same_day = schedules.where(day_of_week: attrs[:day_of_week])
      same_day = same_day.exclude(id: excluding) if excluding
      overlapping = same_day.where(
        Sequel.lit('start_time < ? AND end_time > ?', attrs[:end_time], attrs[:start_time])
      )
      return 'schedule_overlaps_group' if overlapping.where(study_group_id: attrs[:study_group_id]).any?
      return 'schedule_overlaps_teacher' if overlapping.where(teacher_id: attrs[:teacher_id]).any?
    end
  end
end
