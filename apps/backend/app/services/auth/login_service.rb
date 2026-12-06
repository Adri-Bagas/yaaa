# app/services/auth/login_service.rb
module Auth
  class LoginService < Service
    def initialize(email:, password:, device_uid: nil)
      @email     = email
      @password  = password
      @device_uid = device_uid
    end

    private

    def perform
      user = User.active.where(email: @email).first
      return failure("invalid_credentials", status: 401) unless user&.check_password(@password)

      active_devices = Device.active.where(user_id: user.id)
      device = if @device_uid && !@device_uid.empty?
                 active_devices.where(uid: @device_uid).first
               end

      if device
        nonce = Helpers::TokenStore.store_challenge(device.uid, user.id)
        success({ status: "challenge_required", nonce: nonce }, status: 202)
      elsif active_devices.any?
        # The account is already bound to another device. It must be revoked
        # from that device before a new one can be enrolled.
        failure("device_not_registered", status: 409)
      else
        enrollment_token = Helpers::TokenStore.issue_enrollment(user.id)
        success({ status: "enroll_required", enrollment_token: enrollment_token }, status: 202)
      end
    end
  end
end
