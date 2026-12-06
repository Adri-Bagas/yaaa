module Modules
  module Authenticable
    def current_user
      request.env["auth.user"]
    end

    def current_device
      request.env["auth.device"]
    end

    def authenticate!
      return if current_user && current_device

      halt_error(401, "unauthorized")
    end

    def authorize!(*allowed_roles)
      authenticate!
      return if allowed_roles.empty? || current_user.has_role?(*allowed_roles)

      halt_error(403, "forbidden")
    end
  end
end
