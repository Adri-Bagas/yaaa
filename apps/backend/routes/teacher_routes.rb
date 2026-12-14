# Routes for teachers: today's lessons, rosters, corrections and request review.
class TeacherRoutes < Roda
  plugin :json
  plugin :json_parser, content_type_regexp: /\Aapplication\/json\b/i
  plugin :indifferent_params
  plugin :halt
  plugin :all_verbs

  route do |r|
    # GET /api/teacher/today
    r.get 'today' do
      TeachingController.new(r, response, r.params).today
    end

    # GET /api/teacher/attendance-recap
    r.get 'attendance-recap' do
      TeachingController.new(r, response, r.params).recap
    end

    # GET /api/teacher/schedules/:id/roster
    r.get 'schedules', Integer, 'roster' do |id|
      TeachingController.new(r, response, r.params.merge(id: id)).roster
    end

    # PUT /api/teacher/attendances
    r.put 'attendances' do
      TeachingController.new(r, response, r.params).correct
    end

    r.on 'requests' do
      r.on Integer do |id|
        controller = RequestReviewController.new(r, response, r.params.merge(id: id))

        r.get('file') { controller.file }
        r.post('approve') { controller.approve }
        r.post('reject') { controller.reject }
        r.get(true) { controller.show }
      end

      # GET /api/teacher/requests
      r.get(true) { RequestReviewController.new(r, response, r.params).index }
    end
  end
end
