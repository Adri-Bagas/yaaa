# Controller for authentication-related endpoints
class AuthController < Controller
  # POST /api/auth/login
  def login
    payload = parse_json
    user = User.find_by(email: payload[:email])
    return halt_error(401, 'Invalid credentials') unless user&.authenticate(payload[:password])

    json_response(UserSerializer.render(user), status: 200)
  end
end
