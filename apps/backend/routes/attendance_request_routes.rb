# Routes for the student's excused/sick requests.
class AttendanceRequestRoutes < Roda
  plugin :json
  plugin :halt
  plugin :all_verbs

  route do |r|
    controller = AttendanceRequestController.new(r, response, r.params)

    # GET/POST /api/attendance-requests
    r.is do
      r.get { controller.index }
      r.post { controller.create }
    end
  end
end
