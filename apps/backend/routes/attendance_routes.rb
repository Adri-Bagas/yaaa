# Routes for the student's attendance.
class AttendanceRoutes < Roda
  plugin :json
  plugin :halt
  plugin :all_verbs

  route do |r|
    controller = AttendanceController.new(r, response, r.params)

    # GET/POST /api/attendances
    r.is do
      r.get { controller.index }
      r.post { controller.create }
    end
  end
end
