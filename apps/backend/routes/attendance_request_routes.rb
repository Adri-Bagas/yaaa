# Routes for excused/sick requests
class AttendanceRequestRoutes < Roda
  plugin :json

  route do |r|
    user_id = env['yaaa.user_id']

    # GET /api/attendance-requests
    r.get do
      AttendanceRequestController.new(r, response, user_id: user_id).index
    end

    # POST /api/attendance-requests
    r.post do
      AttendanceRequestController.new(r, response, user_id: user_id).create
    end
  end
end
