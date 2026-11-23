# Controller for managing users
class UserController < Controller
  # GET /api/users
  def index
    users = User.all
    json_response(UserSerializer.render(users))
  end

  # GET /api/users/:id
  def show
    user = User[params[:id]]
    return halt_error(404, 'User not found') unless user

    json_response(UserSerializer.render(user))
  end

  # POST /api/users
  def create
    payload = parse_json
    result = CreateUserService.call(payload)

    if result.success?
      json_response(UserSerializer.render(result.user), status: 201)
    else
      halt_error(422, result.errors)
    end
  end

  # GET /api/users/me
  # The logged-in user, plus student details when the user is a student.
  def me
    user = User[params[:id]]
    return halt_error(404, 'User not found') unless user

    student = user.student
    enrollment = student && StudentEnrollment.where(student_id: student.id, status: 'active', deleted_at: nil)
                                             .eager(:study_group).first
    json_response(UserSerializer.render_as_hash(user).merge(
      student: student && {
        local_student_id: student.local_student_id,
        national_student_id: student.national_student_id,
        study_group: enrollment&.study_group&.name
      }
    ))
  end
end
