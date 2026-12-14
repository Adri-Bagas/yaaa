module Teaching
  # The caller's own attendance analytics: the classes they teach and the
  # classes they are wali of, with the same overall / per-class / per-subject
  # breakdown the admin attendance screen shows. Optional filters narrow both
  # the totals and the breakdown.
  class RecapService < Service
    include Concerns::Attributes

    def initialize(user:, filters: {})
      @user = user
      @filters = filters.is_a?(Hash) ? filters : {}
    end

    private

    def perform
      scope = Helpers::AccessScope.new(@user)
      return failure('teacher_profile_not_found', status: 403) unless scope.teacher?

      year = AcademicYear.active.first
      return failure('no_active_academic_year', status: 422) unless year

      homeroom_ids = scope.homeroom_group_ids
      visible_groups = StudyGroup.active
                                  .where(academic_year_id: year.id, id: scope.visible_group_ids)
                                  .order(:grade_level, :name)
                                  .all
      group = filtered_group(visible_groups)
      return group if group.is_a?(Service::Result)

      scoped_schedules = schedules_for(visible_groups, homeroom_ids, scope.teacher)
      subject = filtered_subject(scoped_schedules)
      return subject if subject.is_a?(Service::Result)

      groups = group ? [group] : visible_groups
      schedules = group ? scoped_schedules.select { |schedule| schedule.study_group_id == group.id } : scoped_schedules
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
          classes: class_rows(groups, rows, students_by_group, homeroom_ids),
          subjects: subject_rows(schedules, rows),
          filters: { study_group_id: group&.id, subject_id: subject&.id },
          options: {
            classes: visible_groups.map do |candidate|
              { id: candidate.id, name: candidate.name, homeroom: homeroom_ids.include?(candidate.id) }
            end,
            subjects: scoped_schedules.map { |schedule| schedule.subject }.compact
                                      .uniq(&:id)
                                      .sort_by(&:name)
                                      .map { |scoped_subject| { id: scoped_subject.id, name: scoped_subject.name } }
          }
        },
        status: 200
      )
    end

    # A teacher sees every subject of a class they are wali of, but only their
    # own lessons in the other classes they teach.
    def schedules_for(groups, homeroom_ids, teacher)
      return [] if groups.empty?

      Schedule.active
              .where(study_group_id: groups.map(&:id))
              .eager(:subject)
              .all
              .select do |schedule|
                schedule.teacher_id == teacher.id || homeroom_ids.include?(schedule.study_group_id)
              end
    end

    def filtered_group(groups)
      raw = @filters['study_group_id'].to_s.strip
      return nil if raw.empty?

      id = parse_integer_id(raw)
      group = id && groups.find { |candidate| candidate.id == id }
      group || failure('group_not_found', status: 404)
    end

    def filtered_subject(schedules)
      raw = @filters['subject_id'].to_s.strip
      return nil if raw.empty?

      id = parse_integer_id(raw)
      return failure('invalid_subject', status: 422) unless id

      allowed = schedules.map(&:subject_id).uniq
      return failure('subject_not_found', status: 404) unless allowed.include?(id)

      Subject.active.where(id: id).first || failure('subject_not_found', status: 404)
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

    def class_rows(groups, rows, students_by_group, homeroom_ids)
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
          homeroom: homeroom_ids.include?(group.id),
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
      end.sort_by { |entry| entry[:name].to_s }
    end
  end
end
