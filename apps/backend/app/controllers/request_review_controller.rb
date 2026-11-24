# Teachers review excused/sick requests from students in the groups they teach or are wali of
class RequestReviewController < Controller
  # GET /api/teacher/requests?status=on_review|closed
  def index
    return halt_error(403, 'Hanya guru yang bisa melihat pengajuan') unless scope.teacher?

    statuses = request.params['status'] == 'closed' ? %w[accepted rejected] : %w[on_review]
    enrollments = StudentEnrollment.active.where(study_group_id: scope.visible_group_ids).eager(:study_group).all
    group_of = enrollments.to_h { |e| [e.student_id, e.study_group&.name] }
    requests = RequestAttendance.where(student_id: group_of.keys, status: statuses, deleted_at: nil)
                                .eager(:student, :closer)
    requests = statuses == %w[on_review] ? requests.order(:created_at) : requests.order(Sequel.desc(:closed_at)).limit(100)

    json_response(requests.all.map { |r| RequestSerializer.render(r, student: r.student, study_group: group_of[r.student_id]) })
  end

  # GET /api/teacher/requests/:id
  def show
    req, error = find_visible
    return error if error

    json_response(RequestSerializer.render(req, student: req.student, study_group: group_name(req)))
  end

  # GET /api/teacher/requests/:id/file
  # Streams the proof from UPLOAD_DIR, only to teachers of the student's group.
  def file
    req, error = find_visible
    return error if error
    return halt_error(404, 'Pengajuan ini tidak punya bukti') if req.file_url.to_s.empty?

    # Only the stored file name is used, so a crafted file_url cannot leave UPLOAD_DIR
    path = File.join(CreateAttendanceRequestService.upload_dir, File.basename(req.file_url))
    return halt_error(404, 'File bukti tidak ditemukan di server') unless File.file?(path)

    response['content-type'] = RequestSerializer.file_type(path) || 'application/octet-stream'
    response['content-disposition'] = %(inline; filename="bukti-#{req.id}#{File.extname(path)}")
    response['cache-control'] = 'private, no-store'
    response['x-content-type-options'] = 'nosniff'
    File.binread(path)
  end

  # POST /api/teacher/requests/:id/approve
  def approve
    result = ReviewAttendanceRequestService.approve(scope: scope, request_id: params[:id])
    render_result(result) do |value|
      req = value[:request]
      RequestSerializer.render(req, student: req.student, study_group: group_name(req))
                       .merge(written: value[:written], kept: value[:kept])
    end
  end

  # POST /api/teacher/requests/:id/reject  { reason }
  def reject
    result = ReviewAttendanceRequestService.reject(scope: scope, request_id: params[:id], reason: parse_json['reason'])
    render_result(result) do |value|
      req = value[:request]
      RequestSerializer.render(req, student: req.student, study_group: group_name(req))
    end
  end

  private

  def find_visible
    return [nil, halt_error(403, 'Hanya guru yang bisa melihat pengajuan')] unless scope.teacher?

    req = RequestAttendance.first(id: params[:id], deleted_at: nil)
    return [nil, halt_error(404, 'Pengajuan tidak ditemukan')] unless req
    return [nil, halt_error(403, 'Siswa ini bukan di kelas yang kamu ajar')] unless scope.reviews_group?(StudentEnrollment.active_group_id(req.student_id))

    [req, nil]
  end

  def group_name(req)
    StudyGroup[StudentEnrollment.active_group_id(req.student_id)]&.name
  end
end
