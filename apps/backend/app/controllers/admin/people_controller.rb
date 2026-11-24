module Admin
  # Students and teachers, for lists and pickers
  class PeopleController < BaseController
    # GET /api/admin/students?q=
    def students
      year = AcademicYear.active
      list = Student.where(deleted_at: nil).order(:name)
      list = search(list, :name, :local_student_id)
      students = list.limit(200).all
      groups = year ? StudentEnrollment.active.where(academic_year_id: year.id, student_id: students.map(&:id))
                                       .eager(:study_group).all.to_h { |e| [e.student_id, e.study_group] } : {}
      emails = User.where(id: students.map(&:user_id).compact).to_hash(:id, :email)
      json_response(students.map do |s|
        g = groups[s.id]
        { id: s.id, name: s.name, nis: s.local_student_id, nisn: s.national_student_id, cohort_year: s.cohort_year,
          email: emails[s.user_id], user_id: s.user_id, study_group: g&.name, study_group_id: g&.id }
      end)
    end

    # GET /api/admin/teachers?q=
    def teachers
      list = search(Teacher.where(deleted_at: nil).order(:name), :name, :employee_number)
      teachers = list.all
      lessons = Schedule.live.where(teacher_id: teachers.map(&:id)).group_and_count(:teacher_id).to_hash(:teacher_id, :count)
      homeroom = StudyGroup.live.where(homeroom_teacher_id: teachers.map(&:id)).select_map(%i[homeroom_teacher_id name])
                           .group_by(&:first).transform_values { |l| l.map(&:last) }
      json_response(teachers.map do |t|
        { id: t.id, name: t.name, employee_number: t.employee_number, email: t.work_email, user_id: t.user_id,
          lessons: lessons.fetch(t.id, 0), homeroom_of: homeroom.fetch(t.id, []) }
      end)
    end

    action :students, :teachers

    private

    def search(dataset, *columns)
      q = request.params['q'].to_s.strip
      return dataset if q.empty?

      pattern = "%#{dataset.escape_like(q)}%"
      dataset.where(Sequel.|(*columns.map { |c| Sequel.ilike(c, pattern) }))
    end
  end
end
