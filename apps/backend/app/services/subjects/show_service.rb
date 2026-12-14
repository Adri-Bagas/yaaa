module Subjects
  # One subject: its profile data, the classes that study it, the teachers who
  # teach it, the weekly lessons and the attendance rate per class and overall.
  class ShowService < Service
    def initialize(id:)
      @id = id
    end

    private

    def perform
      subject = Subject.active.first(id: @id)
      return failure('subject_not_found', status: 404) unless subject

      schedules = Schedule.where(subject_id: subject.id)
                          .eager(:study_group, :teacher, :room, :subject)
                          .order(:day_of_week, :start_time, :id)
                          .all
      groups = StudyGroup.active
                         .where(id: schedules.map(&:study_group_id).uniq)
                         .eager(:academic_year)
                         .order(:grade_level, :name)
                         .all
      enrollment_pairs = StudentEnrollment.active
                                          .where(study_group_id: groups.map(&:id))
                                          .select_map(%i[study_group_id student_id])
      students_by_group = enrollment_pairs.group_by(&:first)
                                          .transform_values { |pairs| pairs.map(&:last) }
      rows = attendance_rows(schedules, students_by_group.values.flatten.uniq)

      success(
        {
          subject: SubjectSerializer.render_as_hash(subject),
          classes: class_rows(groups, schedules, rows, students_by_group),
          schedules: ScheduleSerializer.render_as_hash(schedules.select { |schedule| schedule.deleted_at.nil? }),
          teachers: schedules.map { |schedule| schedule.teacher&.name }.compact.uniq.sort,
          attendance: {
            overall: AttendanceRecap.tally(rows),
            threshold: AttendanceRecap::THRESHOLD
          }
        },
        status: 200
      )
    end

    def class_rows(groups, schedules, rows, students_by_group)
      rows_by_group = rows.group_by { |row| row[:group_id] }
      schedules_by_group = schedules.group_by(&:study_group_id)

      groups.map do |group|
        group_rows = rows_by_group.fetch(group.id, [])
        student_ids = students_by_group.fetch(group.id, [])
        tallies = AttendanceRecap.new(group_rows).by_student(student_ids)
        teachers = schedules_by_group.fetch(group.id, [])
                                      .map { |schedule| schedule.teacher&.name }
                                      .compact
                                      .uniq

        {
          id: group.id,
          name: group.name,
          grade_level: group.grade_level,
          academic_year: group.academic_year&.year,
          students: student_ids.size,
          teachers: teachers,
          attendance: AttendanceRecap.tally(group_rows),
          under_threshold_students: tallies.count do |_student_id, tally|
            AttendanceRecap.under_threshold?(tally)
          end
        }
      end
    end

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
  end
end
