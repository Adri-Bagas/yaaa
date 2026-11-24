require 'jwt'

# Controller for authentication-related endpoints
class AuthController < Controller
  TOKEN_TTL = 7 * 24 * 60 * 60

  def self.secret
    ENV.fetch('JWT_SECRET')
  end

  # POST /api/auth/login
  # Returns the token and the user with their roles, so the app can open the right home screen.
  def login
    payload = parse_json
    email = payload['email'].to_s.strip.downcase
    user = User.where(Sequel.function(:lower, :email) => email, is_active: true, deleted_at: nil).first
    return halt_error(401, 'Invalid credentials') unless user&.authenticate(payload['password'].to_s)

    user.update(last_login_at: Time.now)
    token = JWT.encode({ sub: user.id, exp: Time.now.to_i + TOKEN_TTL }, self.class.secret, 'HS256')
    roles = AccessScope.for(user.id).roles
    json_response({ token: token, user: UserSerializer.render_as_hash(user).merge(roles: roles) })
  end
end
