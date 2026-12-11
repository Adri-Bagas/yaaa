require 'set'

module Attendances
  # Marks every enrolled student with no record as absent once a lesson's
  # window is over. Run it from cron every few minutes through
  # `rake attendance:mark_absent`; a soft-deleted row does not block the insert
  # because the unique index only covers active rows.
  #
  # A missing row is written with no status note: an absent row does not say
  # whether the job or a teacher created it, and an accepted request may still
  # overwrite it later.
  class MarkAbsentService < Service
    include Concerns::Attributes

    def initialize(date: nil, now: Time.now)
      @date = date
      @now = now
    end

    private

    def perform
      date = resolve_date
      return date if date.is_a?(Service::Result)

      lessons = finished_lessons(date)
      return success({ date: date, lessons: 0, written: 0 }) if lessons.empty?

      enrolled = enrolled_by_group(lessons)
      rows = AbsencePlan.for(
        lessons: lesson_rows(lessons),
        enrolled: enrolled,
        existing: existing_pairs(lessons, date),
        covered: covered_students(enrolled, date),
        date: date
      )

      success({ date: date, lessons: lessons.size, written: insert(rows) })
    end

    def resolve_date
      return @now.to_date if @date.nil?

      parse_date(@date) || failure('invalid_date', status: 422)
    end

    # Lessons on the date whose window is already over. A past date is over
    # whatever the clock says, so the same query works for a manual backfill.
    def finished_lessons(date)
      Schedule.active
              .where(day_of_week: weekdays(date))
              .all
              .select { |schedule| schedule.on?(date) && schedule.window_state(date, @now) == 'over' }
    end

    # Sunday is stored as 0 or 7 depending on where the row came from.
    def weekdays(date)
      date.wday.zero? ? [0, 7] : [date.wday]
    end

    def lesson_rows(lessons)
      lessons.map do |schedule|
        { schedule_id: schedule.id, study_group_id: schedule.study_group_id }
      end
    end

    def enrolled_by_group(lessons)
      StudentEnrollment.active
                       .where(study_group_id: lessons.map(&:study_group_id).uniq)
                       .select_map(%i[study_group_id student_id])
                       .group_by(&:first)
                       .transform_values { |pairs| pairs.map(&:last) }
    end

    def existing_pairs(lessons, date)
      Attendance.active
                .where(schedule_id: lessons.map(&:id), attendance_date: date)
                .select_map(%i[schedule_id student_id])
                .to_set
    end

    def covered_students(enrolled, date)
      student_ids = enrolled.values.flatten.uniq
      return Set.new if student_ids.empty?

      RequestAttendance.covering(date)
                       .where(student_id: student_ids)
                       .select_map(:student_id)
                       .to_set
    end

    def insert(rows)
      return 0 if rows.empty?

      Attendance.dataset.insert_conflict.multi_insert(rows, return: :primary_key).size
    end
  end
end
