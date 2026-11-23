# Routes for schedules
class ScheduleRoutes < Roda
  plugin :json

  route do |r|
    user_id = env['yaaa.user_id']

    # GET /api/schedules/today
    r.get 'today' do
      ScheduleController.new(r, response, user_id: user_id).today
    end

    # GET /api/schedules/:id
    r.get Integer do |id|
      ScheduleController.new(r, response, user_id: user_id, id: id).show
    end

    # GET /api/schedules
    r.get true do
      ScheduleController.new(r, response, user_id: user_id).index
    end
  end
end
