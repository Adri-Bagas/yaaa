module Students
  # Full profile for one student: login account, school data, current class,
  # enrollment history and the class's weekly schedule.
  class ShowService < Service
    def initialize(id:)
      @id = id
    end

    private

    def perform
      student = Student.active.eager(:user).first(id: @id)
      return failure('student_not_found', status: 404) unless student

      enrollment = student.current_enrollment
      group = enrollment && StudyGroup.active
                                      .eager(:academic_year, :homeroom_teacher)
                                      .first(id: enrollment.study_group_id)
      schedules = group ? schedules_for(group) : []

      success(
        {
          account: student.user && AccountSerializer.render_as_hash(student.user),
          student: StudentSerializer.render_as_hash(
            student,
            active_groups_by_student_id: group ? { student.id => group } : {}
          ),
          class: group && class_hash(group, enrollment),
          enrollments: enrollments_for(student),
          schedules: ScheduleSerializer.render_as_hash(schedules),
          attendance: attendance_for(student, group)
        },
        status: 200
      )
    end

    # This year's attendance for the student's current class: overall tally plus
    # one tally per subject. Same rules as the wali recap and the student app.
    def attendance_for(student, group)
      empty = { overall: AttendanceRecap.tally([]), subjects: [], threshold: AttendanceRecap::THRESHOLD }
      return empty unless group

      schedules = Schedule.where(study_group_id: group.id).all
      schedule_map = schedules.to_h { |schedule| [schedule.id, schedule] }
      rows = Attendance.active
                       .where(student_id: student.id, schedule_id: schedules.map(&:id))
                       .select_map(%i[schedule_id status])
                       .filter_map do |schedule_id, status|
        schedule = schedule_map[schedule_id]
        next unless schedule

        {
          student_id: student.id,
          schedule_id: schedule_id,
          subject_id: schedule.subject_id,
          status: status
        }
      end

      subject_names = Subject.where(id: rows.map { |row| row[:subject_id] }.uniq)
                             .all
                             .to_h { |subject| [subject.id, subject.name] }

      subjects = rows.group_by { |row| row[:subject_id] }.map do |subject_id, subject_rows|
        { id: subject_id, name: subject_names[subject_id], tally: AttendanceRecap.tally(subject_rows) }
      end.sort_by { |subject| subject[:name].to_s }

      {
        overall: AttendanceRecap.tally(rows),
        subjects: subjects,
        threshold: AttendanceRecap::THRESHOLD
      }
    end

    def schedules_for(group)
      Schedule.active
               .where(study_group_id: group.id)
               .eager(:study_group, :subject, :teacher, :room)
               .order(:day_of_week, :start_time, :id)
               .all
    end

    def enrollments_for(student)
      StudentEnrollment.where(student_id: student.id)
                       .where(deleted_at: nil)
                       .eager(:study_group, :academic_year)
                       .order(Sequel.desc(:academic_year_id), Sequel.desc(:id))
                       .all
                       .map do |enrollment|
        {
          id: enrollment.id,
          academic_year: enrollment.academic_year&.year,
          study_group: enrollment.study_group&.name,
          study_group_id: enrollment.study_group_id,
          status: enrollment.status
        }
      end
    end

    def class_hash(group, enrollment)
      {
        id: group.id,
        name: group.name,
        grade_level: group.grade_level,
        academic_year: group.academic_year&.year,
        homeroom_teacher: group.homeroom_teacher&.name,
        students: StudentEnrollment.active.where(study_group_id: group.id).count,
        status: enrollment&.status
      }
    end
  end
end
