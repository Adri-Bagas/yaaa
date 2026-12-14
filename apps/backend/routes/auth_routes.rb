class AuthRoutes < Roda
  plugin :json
  plugin :halt
  plugin :all_verbs

  route do |r|
    controller = AuthController.new(r, response, r.params)

    # POST /api/auth/login
    r.post 'login' do
      controller.login
    end

    # POST /api/auth/verify
    r.post 'verify' do
      controller.verify
    end

    # /api/auth/devices
    r.on 'devices' do
      # POST /api/auth/devices (enroll the current device)
      r.post do
        controller.enroll_device
      end

      # GET /api/auth/devices (the current device)
      r.get do
        controller.show_device
      end

      # DELETE /api/auth/devices/:user_id (admin-only lost-device recovery)
      r.delete Integer do |user_id|
        controller.reset_user_device(user_id)
      end

      # DELETE /api/auth/devices (revoke the current device)
      r.delete do
        controller.revoke_device
      end
    end
  end
end
