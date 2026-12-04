# Controller for managing users
class UserController < Controller
  # GET /api/users
  def index
    authenticate!

    users = User.active.eager(:roles).all
    json_response({ users: UserSerializer.render_as_hash(users) })
  end

  # GET /api/users/:id
  def show(id = params[:id])
    authenticate!

    user = find_user(id)
    return halt_error(404, 'user_not_found') unless user

    json_response({ user: UserSerializer.render_as_hash(user) })
  end

  # GET /api/users/me
  def me
    authenticate!

    user = User.eager(
      :roles,
      teacher: :homeroom_groups,
      student: { student_enrollments: :study_group }
    ).where(id: current_user.id).first
    return halt_error(404, 'user_not_found') unless user

    access_scope = Helpers::AccessScope.new(user)
    json_response({ user: MeSerializer.render_as_hash(user, access_scope: access_scope) })
  end

  # POST /api/users
  def create
    authorize!('admin')
    payload = parse_json_object

    result = Users::CreateService.call(
      name:     payload['name'],
      email:    payload['email'],
      password: payload['password'],
      roles:    payload['roles']
    )
    render_user(result)
  end

  # PATCH /api/users/:id
  def update(id = params[:id])
    authenticate!

    user = find_user(id)
    return halt_error(404, 'user_not_found') unless user

    result = Users::UpdateService.call(
      actor:      current_user,
      user:       user,
      attributes: parse_json_object
    )
    render_user(result)
  end

  # PATCH /api/users/me
  def update_me
    authenticate!

    result = Users::UpdateService.call(
      actor:      current_user,
      user:       current_user,
      attributes: parse_json_object
    )
    render_user(result)
  end

  # DELETE /api/users/:id
  def destroy(id = params[:id])
    authorize!('admin')

    user = find_user(id)
    return halt_error(404, 'user_not_found') unless user

    result = Users::DeactivateService.call(actor: current_user, user: user)
    render_user(result)
  end

  # PATCH /api/users/:id/password
  def change_password(id = params[:id])
    authenticate!

    user = find_user(id)
    return halt_error(404, 'user_not_found') unless user

    payload = parse_json_object
    result = Users::ChangePasswordService.call(
      actor:            current_user,
      user:             user,
      current_password: payload['current_password'],
      new_password:     payload['new_password']
    )
    render_user(result)
  end

  private

  def find_user(id)
    User.eager(:roles).where(id: id).first
  end

  def render_user(result)
    if result.success?
      json_response({ user: UserSerializer.render_as_hash(result.data) }, status: result.status)
    else
      json_response({ errors: result.errors }, status: result.status)
    end
  end
end
