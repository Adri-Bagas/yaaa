# Controller for managing users
class UserController < Controller
  # GET /api/users (admin)
  def index
    return halt_error(403, 'Hanya TU yang bisa melihat semua akun') unless scope.admin?

    json_response(UserSerializer.render(User.where(deleted_at: nil).order(:name).all))
  end

  # GET /api/users/:id (admin)
  def show
    return halt_error(403, 'Hanya TU yang bisa melihat akun lain') unless scope.admin?

    user = User[params[:id]]
    return halt_error(404, 'User not found') unless user

    json_response(UserSerializer.render(user))
  end

  # POST /api/users (admin)
  def create
    return halt_error(403, 'Hanya TU yang bisa membuat akun') unless scope.admin?

    render_result(CreateAccountService.call(parse_json), status: 201) { |user| UserSerializer.render_as_hash(user) }
  end

  # GET /api/users/me
  # The logged-in user with roles, plus student or teacher details.
  def me
    user = User[params[:user_id]]
    return halt_error(404, 'User not found') unless user

    student = user.student
    enrollment = student && StudentEnrollment.active.where(student_id: student.id).eager(:study_group).first
    teacher = user.teacher
    homeroom = teacher && StudyGroup.live.where(homeroom_teacher_id: teacher.id).order(:name).all
    json_response(UserSerializer.render_as_hash(user).merge(
      roles: scope.roles,
      student: student && {
        local_student_id: student.local_student_id,
        national_student_id: student.national_student_id,
        study_group: enrollment&.study_group&.name
      },
      teacher: teacher && {
        employee_number: teacher.employee_number,
        homeroom_groups: homeroom.map { |g| { id: g.id, name: g.name } }
      }
    ))
  end
end
