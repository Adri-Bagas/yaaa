# Routes for teachers: today's lessons, rosters, corrections and excused/sick review
class TeacherRoutes < Roda
  plugin :json
  plugin :all_verbs

  route do |r|
    user_id = env['yaaa.user_id']

    # GET /api/teacher/today
    r.get 'today' do
      TeachingController.new(r, response, user_id: user_id).today
    end

    # GET /api/teacher/schedules/:id/roster
    r.get 'schedules', Integer, 'roster' do |id|
      TeachingController.new(r, response, user_id: user_id, id: id).roster
    end

    # PUT /api/teacher/attendances
    r.put 'attendances' do
      TeachingController.new(r, response, user_id: user_id).correct
    end

    r.on 'requests' do
      r.on Integer do |id|
        controller = RequestReviewController.new(r, response, user_id: user_id, id: id)

        r.get('file') { controller.file }           # GET  /api/teacher/requests/:id/file
        r.post('approve') { controller.approve }    # POST /api/teacher/requests/:id/approve
        r.post('reject') { controller.reject }      # POST /api/teacher/requests/:id/reject
        r.get(true) { controller.show }             # GET  /api/teacher/requests/:id
      end

      # GET /api/teacher/requests
      r.get(true) { RequestReviewController.new(r, response, user_id: user_id).index }
    end
  end
end
