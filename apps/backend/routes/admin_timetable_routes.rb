class AdminTimetableRoutes < Roda
  plugin :json
  plugin :halt
  plugin :all_verbs

  route do |r|
    r.on 'subjects' do
      r.is do
        r.get { Admin::SubjectsController.new(r, response).index }
        r.post { Admin::SubjectsController.new(r, response).create }
      end

      r.is Integer do |id|
        r.put { Admin::SubjectsController.new(r, response, id: id).update }
        r.delete { Admin::SubjectsController.new(r, response, id: id).destroy }
      end
    end

    r.on 'rooms' do
      r.is do
        r.get { Admin::RoomsController.new(r, response).index }
        r.post { Admin::RoomsController.new(r, response).create }
      end

      r.is Integer do |id|
        r.put { Admin::RoomsController.new(r, response, id: id).update }
        r.delete { Admin::RoomsController.new(r, response, id: id).destroy }
      end
    end

    r.on 'schedules' do
      r.is do
        r.get { Admin::SchedulesController.new(r, response).index }
        r.post { Admin::SchedulesController.new(r, response).create }
      end

      r.is Integer do |id|
        r.put { Admin::SchedulesController.new(r, response, id: id).update }
        r.delete { Admin::SchedulesController.new(r, response, id: id).destroy }
      end
    end
  end
end
