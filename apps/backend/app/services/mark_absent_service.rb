# Marks enrolled students with no check-in as absent once a schedule's window is over
class MarkAbsentService
  def self.call(now: Time.now)
    today = now.to_date
    count = 0

    Schedule.where(deleted_at: nil).all.each do |schedule|
      next unless schedule.on?(today) && schedule.window_on(today).over?(now)

      schedule.active_student_ids.each do |student_id|
        # Unique (student, schedule, date) skips students who already have a row
        count += Attendance.dataset.insert_conflict.insert(
          student_id: student_id,
          schedule_id: schedule.id,
          attendance_date: today,
          status: 'absent'
        ) ? 1 : 0
      end
    end

    count
  end
end
