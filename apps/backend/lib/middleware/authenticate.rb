# Middleware for authenticating requests
class Authenticate
  def initialize(app, role: nil)
    @app = app
    @role = role
  end

  def call(env)
    token = env['HTTP_AUTHORIZATION']&.split(' ')&.last

    if token.nil? || token != ENV.fetch('API_SECRET_TOKEN', 'dev_token')
      return [
        401,
        { 'content-type' => 'application/json' },
        [{ error: 'Unauthorized: Missing or invalid token' }.to_json]
      ]
    end

    @app.call(env)
  end
end
