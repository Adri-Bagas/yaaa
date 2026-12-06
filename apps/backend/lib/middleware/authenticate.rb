module Middleware
  # Middleware to help authentication
  class Authenticate
    def initialize(app)
      @app = app
    end

    def call(env)
      header = env["HTTP_AUTHORIZATION"].to_s
      if header.start_with?("Bearer ")
        token   = header.delete_prefix("Bearer ").strip
        session = Helpers::JwtHelper.authenticate(token)

        if session
          env["auth.user"]   = session[:user]
          env["auth.device"] = session[:device]
        end
      end

      @app.call(env)
    end
  end
end
