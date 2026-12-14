# Controller for authentication-related endpoints
class AuthController < Controller
  # POST /api/auth/login
  def login
    payload = parse_json

    email = payload['email'].to_s.strip.downcase
    password = payload['password'].to_s
    device_uid = payload['uid'].to_s.strip

    result = Auth::LoginService.call(
      email: email,
      password: password,
      device_uid: device_uid
    )

    render_service(result)
  end


  # POST /api/auth/enroll
  def enroll_device
    payload   = parse_json
    bearer = request.env["HTTP_AUTHORIZATION"].to_s.delete_prefix("Bearer ").strip

    result = Auth::EnrollService.call(
      bearer_token: bearer,
      device_id:    payload["device_id"],
      public_key:   payload["public_key"],
      device_name:  payload["device_name"]
    )
    render_service(result)
  end

  # POST /auth/verify
  def verify
    body = parse_json

    result = Auth::VerifyDeviceService.call(
      device_id: body["device_id"],
      timestamp: body["timestamp"],
      signature: body["signature"]
    )
    render_service(result)
  end

  # GET /auth/devices
  def show_device
    authenticate!

    json_response(
      {
        device_uid:   current_device.uid,
        device_name:  current_device.device_name,
        last_used_at: current_device.last_used_at&.iso8601,
        created_at:   current_device.created_at&.iso8601
      },
      status: 200
    )
  end

  # DELETE /auth/devices
  def revoke_device
    authenticate!

    current_device.revoke!
    Helpers::CommsEventEmitter.emit('device.reset', { user_id: current_user.id })
    json_response({ status: "revoked", device_uid: current_device.uid }, status: 200)
  end

  # DELETE /auth/devices/:user_id
  # Admin-only recovery path for a lost/broken device.
  def reset_user_device(user_id)
    authorize!('admin')

    user = User.active.where(id: user_id).first
    return halt_error(404, 'user_not_found') unless user

    device = Device.active.where(user_id: user.id).first
    return halt_error(404, 'device_not_found') unless device

    device.revoke!
    Helpers::CommsEventEmitter.emit('device.reset', { user_id: user.id })
    json_response(
      { status: 'revoked', user_id: user.id, device_uid: device.uid },
      status: 200
    )
  end
end
