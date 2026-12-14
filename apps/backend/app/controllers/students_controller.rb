# Controller for listing students in the admin panel.
class StudentsController < Controller
  # GET /api/admin/students
  def index
    authorize!('admin', 'staff')

    dataset = Helpers::Searchable.apply(Student.active, request.params['q'], Student::SEARCH_COLUMNS)
    students = dataset.eager(:user).order(:name).all
    return json_response([]) if students.empty?

    active_groups = load_active_groups_by_student_id(students.map(&:id))
    json_response(
      StudentSerializer.render_as_hash(students, active_groups_by_student_id: active_groups)
    )
  end

  # GET /api/admin/students/:id
  def show(id = params[:id])
    authorize!('admin', 'staff')
    render_service(Students::ShowService.call(id: id))
  end

  # PUT /api/admin/students/:id
  def update(id = params[:id])
    authorize!('admin', 'staff')
    render_service(Students::UpdateService.call(id: id, attributes: parse_json_object))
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