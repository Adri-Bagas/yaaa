module Teachers
  # Full profile for one teacher: login account, school data, homeroom groups,
  # classes taught and the weekly teaching schedule.
  class ShowService < Service
    def initialize(id:)
      @id = id
    end

    private

    def perform
      teacher = Teacher.active.eager(:user).first(id: @id)
      return failure('teacher_not_found', status: 404) unless teacher

      schedules = schedules_for(teacher)
      homeroom_groups = StudyGroup.active
                                   .where(homeroom_teacher_id: teacher.id)
                                   .all
      classes = classes_for(teacher, schedules, homeroom_groups)

      success(
        {
          account: teacher.user && AccountSerializer.render_as_hash(teacher.user),
          teacher: TeacherSerializer.render_as_hash(
            teacher,
            lesson_counts: { teacher.id => schedules.size },
            homeroom_names_by_teacher_id: { teacher.id => homeroom_groups.map(&:name).sort }
          ),
          classes: classes,
          schedules: ScheduleSerializer.render_as_hash(schedules)
        },
        status: 200
      )
    end

    def schedules_for(teacher)
      Schedule.active
               .where(teacher_id: teacher.id)
               .eager(:study_group, :subject, :teacher, :room)
               .order(:day_of_week, :start_time, :id)
               .all
    end

    def classes_for(teacher, schedules, homeroom_groups)
      group_ids = (schedules.map(&:study_group_id) + homeroom_groups.map(&:id)).uniq
      return [] if group_ids.empty?

      groups = StudyGroup.active
                         .where(id: group_ids)
                         .eager(:academic_year, :homeroom_teacher)
                         .order(:grade_level, :name)
                         .all
      enrollment_pairs = StudentEnrollment.active
                                          .where(study_group_id: group_ids)
                                          .select_map(%i[study_group_id student_id])
      students_by_group = enrollment_pairs.group_by(&:first)
                                          .transform_values { |pairs| pairs.map(&:last) }
      attendance_by_group = attendance_for_groups(group_ids, students_by_group.values.flatten.uniq)

      groups.map do |group|
        group_rows = attendance_by_group.fetch(group.id, [])
        student_tallies = AttendanceRecap.new(group_rows).by_student(students_by_group.fetch(group.id, []))

        {
          id: group.id,
          name: group.name,
          grade_level: group.grade_level,
          academic_year: group.academic_year&.year,
          homeroom_teacher: group.homeroom_teacher&.name,
          students: students_by_group.fetch(group.id, []).size,
          homeroom: group.homeroom_teacher_id == teacher.id,
          attendance: AttendanceRecap.tally(group_rows),
          under_threshold_students: student_tallies.count do |_student_id, tally|
            AttendanceRecap.under_threshold?(tally)
          end
        }
      end
    end

    # Attendance rows for every lesson of these classes, grouped by class so the
    # profile can show each class's rate without a query per class.
    def attendance_for_groups(group_ids, student_ids)
      schedules = Schedule.where(study_group_id: group_ids).all
      schedule_group = schedules.to_h { |schedule| [schedule.id, schedule.study_group_id] }
      rows = Attendance.active
                       .where(schedule_id: schedule_group.keys, student_id: student_ids)
                       .select_map(%i[student_id schedule_id status])

      rows.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |(student_id, schedule_id, status), by_group|
        group_id = schedule_group[schedule_id]
        next unless group_id

        by_group[group_id] << { student_id: student_id, schedule_id: schedule_id, status: status }
      end
    end
  end
end
