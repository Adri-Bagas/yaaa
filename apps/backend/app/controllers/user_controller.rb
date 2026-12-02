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
end
