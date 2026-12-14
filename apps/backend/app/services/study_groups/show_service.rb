module StudyGroups
  # One class: profile data, enrolled students with their attendance, the weekly
  # schedule and the class attendance rate overall and per subject.
  class ShowService < Service
    def initialize(id:)
      @id = id
    end

    private

    def perform
      group = StudyGroup.active.eager(:academic_year, :homeroom_teacher).first(id: @id)
      return failure('group_not_found', status: 404) unless group

      enrollments = StudentEnrollment.active
                                     .where(study_group_id: group.id)
                                     .eager(student: :user)
                                     .all
      students = enrollments.map(&:student).compact.sort_by(&:name)
      schedules = Schedule.where(study_group_id: group.id)
                          .eager(:subject, :teacher, :room, :study_group)
                          .order(:day_of_week, :start_time, :id)
                          .all
      rows = attendance_rows(schedules, students.map(&:id))
      student_tallies = AttendanceRecap.new(rows).by_student(students.map(&:id))

      success(
        {
          group: group_hash(group, students.size),
          students: students.map { |student| student_row(student, student_tallies.fetch(student.id)) },
          schedules: ScheduleSerializer.render_as_hash(schedules.select { |schedule| schedule.deleted_at.nil? }),
          attendance: {
            overall: AttendanceRecap.tally(rows),
            subjects: subject_tallies(schedules, rows),
            threshold: AttendanceRecap::THRESHOLD
          }
        },
        status: 200
      )
    end

    def group_hash(group, student_count)
      {
        id: group.id,
        name: group.name,
        grade_level: group.grade_level,
        academic_year: group.academic_year&.year,
        academic_year_id: group.academic_year_id,
        homeroom_teacher: group.homeroom_teacher&.name,
        homeroom_teacher_id: group.homeroom_teacher_id,
        students: student_count
      }
    end

    def student_row(student, tally)
      {
        id: student.id,
        nis: student.local_student_id,
        name: student.name,
        email: student.user&.email,
        attendance: tally,
        under_threshold: AttendanceRecap.under_threshold?(tally)
      }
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
          status: status
        }
      end
    end

    def subject_tallies(schedules, rows)
      rows_by_subject = rows.group_by { |row| row[:subject_id] }
      subject_names = schedules.each_with_object({}) do |schedule, names|
        names[schedule.subject_id] ||= schedule.subject&.name
      end

      subject_names.map do |subject_id, name|
        { id: subject_id, name: name, tally: AttendanceRecap.tally(rows_by_subject.fetch(subject_id, [])) }
      end.sort_by { |subject| subject[:name].to_s }
    end
  end
end
