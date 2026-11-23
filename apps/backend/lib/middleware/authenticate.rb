require 'jwt'

# Middleware for authenticating requests with a JWT from /api/auth/login
class Authenticate
  def initialize(app, role: nil)
    @app = app
    @role = role
  end

  def call(env)
    token = env['HTTP_AUTHORIZATION']&.split(' ')&.last
    payload, = JWT.decode(token, AuthController.secret, true, algorithm: 'HS256')
    env['yaaa.user_id'] = payload['sub']

    @app.call(env)
  rescue JWT::DecodeError
    [
      401,
      { 'content-type' => 'application/json' },
      [{ error: 'Unauthorized: Missing or invalid token' }.to_json]
    ]
  end
end
