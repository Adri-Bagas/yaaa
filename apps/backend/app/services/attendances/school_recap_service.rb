module Attendances
  # School-wide attendance rate for the active academic year, with per-class and
  # per-subject breakdowns. Optional filters narrow both the totals and the
  # breakdown, so the admin screen can drill into one class or one subject.
  class SchoolRecapService < Service
    include Concerns::Attributes

    def initialize(filters:)
      @filters = filters.is_a?(Hash) ? filters : {}
    end

    private

    def perform
      year = AcademicYear.active.first
      return failure('no_active_academic_year', status: 422) unless year

      group = filtered_group(year)
      return group if group.is_a?(Service::Result)

      subject = filtered_subject
      return subject if subject.is_a?(Service::Result)

      groups = StudyGroup.active
                         .where(academic_year_id: year.id)
                         .order(:grade_level, :name)
                         .all
      groups = groups.select { |candidate| candidate.id == group.id } if group

      schedules = Schedule.where(study_group_id: groups.map(&:id)).eager(:subject).all
      schedules = schedules.select { |schedule| schedule.subject_id == subject.id } if subject

      enrollment_pairs = StudentEnrollment.active
                                          .where(study_group_id: groups.map(&:id))
                                          .select_map(%i[study_group_id student_id])
      students_by_group = enrollment_pairs.group_by(&:first)
                                          .transform_values { |pairs| pairs.map(&:last) }
      student_ids = students_by_group.values.flatten.uniq

      rows = attendance_rows(schedules, student_ids)
      student_tallies = AttendanceRecap.new(rows).by_student(student_ids)

      success(
        {
          academic_year: { id: year.id, year: year.year },
          threshold: AttendanceRecap::THRESHOLD,
          overall: AttendanceRecap.tally(rows),
          students: {
            total: student_ids.size,
            under_threshold: student_tallies.count do |_student_id, tally|
              AttendanceRecap.under_threshold?(tally)
            end
          },
          classes: class_rows(groups, rows, students_by_group),
          subjects: subject_rows(schedules, rows),
          filters: { study_group_id: group&.id, subject_id: subject&.id }
        },
        status: 200
      )
    end

    def filtered_group(year)
      raw = @filters['study_group_id'].to_s.strip
      return nil if raw.empty?

      id = parse_integer_id(raw)
      group = id && StudyGroup.active.where(id: id, academic_year_id: year.id).first
      group || failure('group_not_found', status: 404)
    end

    def filtered_subject
      raw = @filters['subject_id'].to_s.strip
      return nil if raw.empty?

      id = parse_integer_id(raw)
      return failure('invalid_subject', status: 422) unless id

      Subject.active.where(id: id).first || failure('subject_not_found', status: 404)
    end

    # Attendance rows are tied to a schedule; the schedule is what places a row
    # in a class and a subject. Students come from active enrollments so a
    # transferred student's old rows do not inflate the current rate.
    def attendance_rows(schedules, student_ids)
      schedule_map = schedules.to_h { |schedule| [schedule.id, schedule] }
      return [] if schedule_map.empty? || student_ids.empty?

      Attendance.active
                .where(schedule_id: schedule_map.keys, student_id: student_ids)
                .select_map(%i[student_id schedule_id status])
                .filter_map do |student_id, schedule_id, status|
        schedule = schedule_map[schedule_id]
        next unless schedule

        {
          student_id: student_id,
          schedule_id: schedule_id,
          subject_id: schedule.subject_id,
          group_id: schedule.study_group_id,
          status: status
        }
      end
    end

    def class_rows(groups, rows, students_by_group)
      rows_by_group = rows.group_by { |row| row[:group_id] }

      groups.map do |group|
        group_rows = rows_by_group.fetch(group.id, [])
        student_ids = students_by_group.fetch(group.id, [])
        tallies = AttendanceRecap.new(group_rows).by_student(student_ids)

        {
          id: group.id,
          name: group.name,
          grade_level: group.grade_level,
          students: student_ids.size,
          attendance: AttendanceRecap.tally(group_rows),
          under_threshold_students: tallies.count do |_student_id, tally|
            AttendanceRecap.under_threshold?(tally)
          end
        }
      end
    end

    def subject_rows(schedules, rows)
      rows_by_subject = rows.group_by { |row| row[:subject_id] }
      subject_names = schedules.each_with_object({}) do |schedule, names|
        names[schedule.subject_id] ||= schedule.subject&.name
      end

      subject_names.map do |subject_id, name|
        {
          id: subject_id,
          name: name,
          attendance: AttendanceRecap.tally(rows_by_subject.fetch(subject_id, []))
        }
      end.sort_by { |subject| subject[:name].to_s }
    end
  end
end
