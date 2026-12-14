# Student attendance-request endpoints.
class AttendanceRequestController < Controller
  # GET /api/attendance-requests
  def index
    authorize!("student")

    result = Attendances::RequestListService.call(user: current_user)
    return render_service(result) if result.failure?

    json_response(AttendanceRequestSerializer.render_as_hash(result.data))
  end

  # POST /api/attendance-requests/:id/cancel
  def cancel(id = params[:id])
    authorize!("student")

    result = Attendances::RequestCancelService.call(user: current_user, request_id: id)
    return render_service(result) if result.failure?

    json_response(AttendanceRequestSerializer.render_as_hash(result.data[:request]), status: result.status)
  end

  # POST /api/attendance-requests (multipart)
  def create
    authorize!("student")
    verify_signed_request!(
      action: Helpers::RequestSignature::ACTION_REQUEST_CREATE,
      content_digest: Attendances::RequestSignature.digest(params)
    )

    result = Attendances::RequestCreateService.call(user: current_user, params: params)
    return render_service(result) if result.failure?

    json_response(AttendanceRequestSerializer.render_as_hash(result.data), status: result.status)
  end
end
