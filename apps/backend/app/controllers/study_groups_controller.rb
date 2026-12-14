# Controller for managing study groups (rombel) and viewing their enrolled students.
class StudyGroupsController < Controller
  # GET /api/admin/study-groups/:id
  def show(id = params[:id])
    authorize!('admin', 'staff')
    render_service(StudyGroups::ShowService.call(id: id))
  end

  # GET /api/admin/study-groups
  def index
    authorize!('admin', 'staff')

    year_id = params[:academic_year_id].to_s.strip
    academic_year = if year_id.empty?
                      AcademicYear.active.first
                    elsif year_id.match?(/\A\d+\z/)
                      AcademicYear.where(id: year_id.to_i).first
                    end
    return json_response({ errors: ['no_active_academic_year'] }, status: 422) unless academic_year

    groups = StudyGroup.active
                       .where(academic_year_id: academic_year.id)
                       .eager(:homeroom_teacher)
                       .order(:grade_level, :name)
                       .all
    return json_response([]) if groups.empty?

    student_counts = StudentEnrollment.active
                                      .where(study_group_id: groups.map(&:id))
                                      .group_and_count(:study_group_id)
                                      .naked
                                      .as_hash(:study_group_id, :count)

    json_response(
      StudyGroupSerializer.render_as_hash(groups, student_counts: student_counts)
    )
  end

  # POST /api/admin/study-groups
  def create
    authorize!('admin', 'staff')
    render_service(StudyGroups::CreateService.call(attributes: parse_json_object))
  end

  # PUT /api/admin/study-groups/:id
  def update(id = params[:id])
    authorize!('admin', 'staff')
    render_service(StudyGroups::UpdateService.call(id: id, attributes: parse_json_object))
  end

  # GET /api/admin/study-groups/:id/students
  def students(id = params[:id])
    authorize!('admin', 'staff')

    group = StudyGroup.active.where(id: id).first
    return json_response({ errors: ['study_group_not_found'] }, status: 404) unless group

    enrollments = StudentEnrollment.active
                                   .where(study_group_id: group.id)
                                   .association_join(:student)
                                   .where(Sequel[:students][:deleted_at] => nil)
                                   .order(Sequel[:students][:name])
                                   .select_all(:student_enrollments)
                                   .eager(:student)
                                   .all

    json_response(GroupStudentSerializer.render_as_hash(enrollments))
  end
end
