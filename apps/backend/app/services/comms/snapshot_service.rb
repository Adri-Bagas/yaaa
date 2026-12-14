module Comms
  # Builds the directory + open leave-request snapshot consumed by apps/comms (Go).
  class SnapshotService < Service
    private

    def perform
      active_year = AcademicYear.active.first

      academic_years = AcademicYear.order(:id).all.map do |ay|
        {
          id: ay.id,
          year_label: ay.year_label,
          is_active: ay.is_active == true
        }
      end

      users = User.where(deleted_at: nil).eager(:roles, :student, :teacher).order(:id).all.map do |u|
        {
          user_id: u.id,
          name: u.name,
          roles: u.role_names.map { |r| r.to_s.downcase },
          student_id: u.student&.id,
          teacher_id: u.teacher&.id,
          is_active: u.is_active == true
        }
      end

      study_groups = StudyGroup.order(:id).all.map do |g|
        {
          id: g.id,
          academic_year_id: g.academic_year_id,
          name: g.name,
          grade_level: g.grade_level,
          homeroom_teacher_id: g.homeroom_teacher_id,
          is_deleted: !g.deleted_at.nil?
        }
      end

      enrollments = if active_year
        StudentEnrollment.where(academic_year_id: active_year.id, deleted_at: nil).order(:id).all.map do |e|
          {
            id: e.id,
            student_id: e.student_id,
            study_group_id: e.study_group_id,
            academic_year_id: e.academic_year_id,
            status: e.status
          }
        end
      else
        []
      end

      schedules = Schedule.eager(:subject).order(:id).all.map do |sc|
        {
          id: sc.id,
          study_group_id: sc.study_group_id,
          subject_id: sc.subject_id,
          subject_name: sc.subject&.name.to_s,
          teacher_id: sc.teacher_id,
          day_of_week: sc.day_of_week.to_i % 7,
          start_time: sc.start_time.respond_to?(:strftime) ? sc.start_time.strftime('%H:%M') : sc.start_time.to_s[0, 5],
          end_time: sc.end_time.respond_to?(:strftime) ? sc.end_time.strftime('%H:%M') : sc.end_time.to_s[0, 5],
          is_deleted: !sc.deleted_at.nil?
        }
      end

      open_requests = build_open_requests(active_year)

      success({
        academic_years: academic_years,
        users: users,
        study_groups: study_groups,
        enrollments: enrollments,
        schedules: schedules,
        open_requests: open_requests
      })
    end

    def build_open_requests(active_year)
      return [] unless active_year

      requests = RequestAttendance.active.where(request_status: 'on_review').eager(:student).order(:id).all
      group_by_student = StudentEnrollment.active
                                          .where(academic_year_id: active_year.id)
                                          .to_h { |e| [e.student_id, e.study_group_id] }

      requests.filter_map do |req|
        student = req.student
        group_id = group_by_student[req.student_id]
        next unless student && group_id

        {
          request_id: req.id,
          student_user_id: student.user_id,
          study_group_id: group_id,
          academic_year_id: active_year.id,
          kind: req.status,
          start_date: req.start_date&.iso8601,
          end_date: req.last_date&.iso8601,
          reason: req.request_reason,
          created_at: req.created_at&.iso8601
        }
      end
    end
  end
end
