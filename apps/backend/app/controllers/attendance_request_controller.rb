# Controller for excused/sick requests
class AttendanceRequestController < Controller
  # POST /api/attendance-requests (multipart form: kind, start_date, end_date, reason, file)
  def create
    result = CreateAttendanceRequestService.call(user_id: params[:user_id], params: request.params)

    if result.success?
      json_response(serialize(result.request), status: 201)
    else
      halt_error(422, result.errors)
    end
  end

  # GET /api/attendance-requests
  def index
    student = Student.for_user(params[:user_id])
    return halt_error(403, 'Only students have requests') unless student

    requests = RequestAttendance.where(student_id: student.id, deleted_at: nil).reverse(:created_at).all
    json_response(requests.map { |r| serialize(r) })
  end

  private

  def serialize(req)
    {
      id: req.id,
      kind: req.request_status,
      start_date: req.start_date.iso8601,
      end_date: req.end_date&.iso8601,
      reason: req.request_reason,
      status: req.status,
      reject_reason: req.reject_reason
    }
  end
end
