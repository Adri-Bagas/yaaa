module Admin
  # Controller for listing students in the admin panel.
  class StudentsController < Controller
    include Searchable

    SEARCH_COLUMNS = %i[name local_student_id national_student_id].freeze
    LIST_LIMIT = 200

    # GET /api/admin/students
    def index
      authorize!('admin')

      dataset = apply_search(Student.active, search_query, SEARCH_COLUMNS)
      students = dataset.eager(:user).order(:name).limit(LIST_LIMIT).all
      return json_response([]) if students.empty?

      active_groups = load_active_groups_by_student_id(students.map(&:id))
      json_response(
        Admin::StudentSerializer.render_as_hash(students, active_groups_by_student_id: active_groups)
      )
    end

    private

    def load_active_groups_by_student_id(student_ids)
      active_year = AcademicYear.active.first
      return {} unless active_year

      StudentEnrollment.active
                       .where(academic_year_id: active_year.id, student_id: student_ids)
                       .eager(:study_group)
                       .all
                       .each_with_object({}) do |enrollment, map|
                         group = enrollment.study_group
                         map[enrollment.student_id] = group if group && group.deleted_at.nil?
                       end
    end
  end
end
