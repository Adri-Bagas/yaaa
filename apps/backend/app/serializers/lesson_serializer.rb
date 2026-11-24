# Plain hash for one lesson on one date, as teacher screens show it
class LessonSerializer
  def self.render(schedule, date:, now:, period: nil)
    {
      id: schedule.id,
      subject: schedule.subject&.name,
      study_group: schedule.study_group&.name,
      study_group_id: schedule.study_group_id,
      room: schedule.room&.name,
      teacher: schedule.teacher&.name,
      day_of_week: schedule.day_of_week % 7,
      start_time: schedule.start_time.strftime('%H:%M'),
      end_time: schedule.end_time.strftime('%H:%M'),
      period: period,
      date: date.iso8601,
      window: schedule.window_state(date, now)
    }
  end

  # Present / late / excused / sick / absent / none counts for one lesson's roster
  def self.counts(student_ids, statuses)
    counts = Hash.new(0)
    student_ids.each { |id| counts[statuses[id] || 'none'] += 1 }
    { total: student_ids.size }.merge(%w[present late excused sick absent none].to_h { |s| [s.to_sym, counts[s]] })
  end
end
