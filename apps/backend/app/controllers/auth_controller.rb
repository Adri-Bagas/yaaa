require 'jwt'

# Controller for authentication-related endpoints
class AuthController < Controller
  TOKEN_TTL = 7 * 24 * 60 * 60

  def self.secret
    ENV.fetch('JWT_SECRET')
  end

  # POST /api/auth/login
  def login
    payload = parse_json
    user = User.first(email: payload['email'], is_active: true, deleted_at: nil)
    return halt_error(401, 'Invalid credentials') unless user&.authenticate(payload['password'].to_s)

    user.update(last_login_at: Time.now)
    token = JWT.encode({ sub: user.id, exp: Time.now.to_i + TOKEN_TTL }, self.class.secret, 'HS256')
    json_response({ token: token, user: UserSerializer.render_as_hash(user) })
  end
end
