# Routes for attendance
class AttendanceRoutes < Roda
  plugin :json

  route do |r|
    user_id = env['yaaa.user_id']

    # GET /api/attendances
    r.get do
      AttendanceController.new(r, response, user_id: user_id).index
    end

    # POST /api/attendances
    r.post do
      AttendanceController.new(r, response, user_id: user_id).create
    end
  end
end
