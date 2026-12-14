class AdminTimetableRoutes < Roda
  plugin :json
  plugin :halt
  plugin :all_verbs

  route do |r|
    r.on 'subjects' do
      r.is do
        r.get { SubjectsController.new(r, response).index }
        r.post { SubjectsController.new(r, response).create }
      end

      r.is Integer do |id|
        r.get { SubjectsController.new(r, response, id: id).show }
        r.put { SubjectsController.new(r, response, id: id).update }
        r.delete { SubjectsController.new(r, response, id: id).destroy }
      end
    end

    r.on 'rooms' do
      r.is do
        r.get { RoomsController.new(r, response).index }
        r.post { RoomsController.new(r, response).create }
      end

      r.is Integer do |id|
        r.put { RoomsController.new(r, response, id: id).update }
        r.delete { RoomsController.new(r, response, id: id).destroy }
      end
    end

    r.on 'schedules' do
      r.is do
        r.get { SchedulesController.new(r, response).index }
        r.post { SchedulesController.new(r, response).create }
      end

      r.is Integer do |id|
        r.put { SchedulesController.new(r, response, id: id).update }
        r.delete { SchedulesController.new(r, response, id: id).destroy }
      end
    end
  end
end
