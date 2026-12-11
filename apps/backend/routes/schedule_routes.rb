# Routes for the student's schedule.
class ScheduleRoutes < Roda
  plugin :json
  plugin :halt
  plugin :all_verbs

  route do |r|
    controller = StudentSchedulesController.new(r, response, r.params)

    # GET /api/schedules/today
    r.get 'today' do
      controller.today
    end

    # GET /api/schedules/:id
    r.get Integer do |id|
      controller.show(id)
    end

    # GET /api/schedules
    r.is do
      r.get { controller.index }
    end
  end
end
