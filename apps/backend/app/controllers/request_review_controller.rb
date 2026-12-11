# A teacher reviews excused/sick requests from students they teach.
class RequestReviewController < Controller
  # GET /api/teacher/requests?status=on_review|closed
  def index
    authorize!('teacher')

    result = Attendances::ReviewListService.call(user: current_user, status: params['status'])
    return render_service(result) if result.failure?

    json_response(
      AttendanceRequestSerializer.render_as_hash(
        result.data[:requests],
        group_names: result.data[:group_names]
      )
    )
  end

  # GET /api/teacher/requests/:id
  def show
    authorize!('teacher')

    result = Attendances::ReviewDetailService.call(user: current_user, request_id: params[:id])
    return render_service(result) if result.failure?

    json_response(render_request(result.data))
  end

  # GET /api/teacher/requests/:id/file
  def file
    authorize!('teacher')

    result = Attendances::ReviewDetailService.call(user: current_user, request_id: params[:id])
    return render_service(result) if result.failure?

    proof = Attendances::RequestProof.new(result.data[:request].file_url)
    return halt_error(404, 'file_not_found') unless proof.exists?

    response['Content-Type'] = proof.content_type || 'application/octet-stream'
    response['Content-Disposition'] = %(inline; filename="bukti-#{result.data[:request].id}#{File.extname(proof.path)}")
    response['Cache-Control'] = 'private, no-store'
    response['X-Content-Type-Options'] = 'nosniff'
    File.binread(proof.path)
  end

  # POST /api/teacher/requests/:id/approve
  def approve
    authorize!('teacher')

    result = Attendances::ApproveRequestService.call(user: current_user, request_id: params[:id])
    return render_service(result) if result.failure?

    json_response(
      render_request(result.data).merge(
        written: result.data[:written],
        kept: result.data[:kept]
      )
    )
  end

  # POST /api/teacher/requests/:id/reject  { reason }
  def reject
    authorize!('teacher')

    result = Attendances::RejectRequestService.call(
      user: current_user,
      request_id: params[:id],
      reason: parse_json_object['reason']
    )
    return render_service(result) if result.failure?

    json_response(render_request(result.data))
  end

  private

  def render_request(data)
    AttendanceRequestSerializer.render_as_hash(
      data[:request],
      student: data[:request].student,
      study_group: data[:study_group]
    )
  end
end
