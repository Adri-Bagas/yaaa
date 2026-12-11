require 'date'

module Homeroom
  # Attendance recap of one group over a date range, with per-student,
  # per-subject and per-date tallies.
  class RecapService < Service
    include Concerns::Attributes

    MAX_RANGE_DAYS = 366

    def initialize(user:, group_id:, from: nil, to: nil, subject_id: nil, now: Time.now)
      @user = user
      @group_id = group_id
      @from = from
      @to = to
      @subject_id = subject_id
      @now = now
    end

    private

    def perform
      group = find_group
      return group if group.is_a?(Service::Result)

      from = parse_from
      return from if from.is_a?(Service::Result)

      to = parse_to
      return to if to.is_a?(Service::Result)

      subject_id = parse_subject_id
      return subject_id if subject_id.is_a?(Service::Result)

      return failure('invalid_date_range', status: 422) if to < from
      return failure('date_range_too_long', status: 422) if (to - from).to_i > MAX_RANGE_DAYS

      success(recap(group, from, to, subject_id))
    end

    def find_group
      group = StudyGroup.active.where(id: @group_id).first
      return failure('group_not_found', status: 404) unless group

      scope = Helpers::AccessScope.new(@user)
      return failure('forbidden', status: 403) unless scope.homeroom_of?(group)

      group
    end

    def parse_from
      raw = @from.to_s.strip
      return semester_start(@now.to_date) if raw.empty?

      parse_date(raw) || failure('invalid_date', status: 422)
    end

    def parse_to
      raw = @to.to_s.strip
      return @now.to_date if raw.empty?

      parse_date(raw) || failure('invalid_date', status: 422)
    end

    def parse_subject_id
      raw = @subject_id.to_s.strip
      return nil if raw.empty?

      parse_integer_id(raw) || failure('invalid_subject', status: 422)
    end

    # The semester the date falls in starts on 1 July (Ganjil) or 1 January (Genap).
    def semester_start(date)
      Date.new(date.year, date.month >= 7 ? 7 : 1, 1)
    end

    def recap(group, from, to, subject_id)
      schedules = Schedule.where(study_group_id: group.id)
                          .eager(:subject, :teacher)
                          .all
      schedules_by_id = schedules.to_h { |schedule| [schedule.id, schedule] }
      students = StudentEnrollment.active
                                  .where(study_group_id: group.id)
                                  .eager(:student)
                                  .all
                                  .map(&:student)
                                  .compact
                                  .sort_by(&:name)

      rows = attendance_rows(students, schedules, from, to, schedules_by_id)
      subject_rows = subject_id ? rows.select { |row| row[:subject_id] == subject_id } : rows
      recap = AttendanceRecap.new(subject_rows)
      all_rows = AttendanceRecap.new(rows)
      tallies = recap.by_student(students.map(&:id))
      subject_tallies = all_rows.by_subject

      {
        group: { id: group.id, name: group.name },
        from: from,
        to: to,
        subject_id: subject_id,
        threshold: AttendanceRecap::THRESHOLD,
        students: student_list(students, tallies),
        subjects: subject_list(schedules, subject_tallies),
        dates: all_rows.by_date.sort_by { |date, _| date }.reverse.map do |date, tally|
          { date: date, tally: tally }
        end
      }
    end

    def attendance_rows(students, schedules, from, to, schedules_by_id)
      Attendance.active
                .where(
                  schedule_id: schedules.map(&:id),
                  student_id: students.map(&:id),
                  attendance_date: from..to
                )
                .select_map(%i[student_id schedule_id attendance_date status])
                .map do |student_id, schedule_id, date, status|
                  {
                    student_id: student_id,
                    schedule_id: schedule_id,
                    subject_id: schedules_by_id.fetch(schedule_id).subject_id,
                    date: date,
                    status: status
                  }
                end
    end

    def student_list(students, tallies)
      students.map do |student|
        tally = tallies.fetch(student.id)
        {
          id: student.id,
          nis: student.local_student_id,
          name: student.name,
          tally: tally,
          under_threshold: AttendanceRecap.under_threshold?(tally)
        }
      end.sort_by do |student|
        [student[:under_threshold] ? 0 : 1, student[:tally]['percent'] || 101, student[:name]]
      end
    end

    def subject_list(schedules, subject_tallies)
      schedules.group_by(&:subject_id).map do |subject_id, lessons|
        {
          id: subject_id,
          name: lessons.first.subject&.name,
          teachers: lessons.map { |schedule| schedule.teacher&.name }.compact.uniq,
          tally: subject_tallies.fetch(subject_id) { AttendanceRecap.tally([]) }
        }
      end.sort_by { |subject| subject[:name].to_s }
    end
  end
end
