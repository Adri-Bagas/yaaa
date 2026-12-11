require 'roda'

class App < Roda
  plugin :json
  plugin :all_verbs
  plugin :halt

  route do |r|
    r.get ['', true] do
      {
        status: 'ok',
        message: 'Welcome to yaaa api'
      }
    end
    r.on 'api' do
      r.get ['', true] do
        {
          status: 'ok',
          message: 'Welcome to yaaa api'
        }
      end
      # Health check
      r.get 'health' do
        { status: 'healthy', timestamp: Time.now.to_i }
      end

      # auth routes
      r.on 'auth' do
        r.run AuthRoutes
      end

      # user routes
      r.on 'users' do
        r.run UserRoutes
      end

      r.on 'roles' do
        r.run RoleRoutes
      end

      # admin routes
      r.on 'admin' do
        r.run AdminRoutes
      end

      # teacher routes
      r.on 'teacher' do
        r.run TeacherRoutes
      end

      # wali kelas routes
      r.on 'homeroom' do
        r.run HomeroomRoutes
      end
      
      # student schedule and attendance routes
      r.on 'schedules' do
        r.run ScheduleRoutes
      end

      r.on 'attendances' do
        r.run AttendanceRoutes
      end

      r.on 'attendance-requests' do
        r.run AttendanceRequestRoutes
      end
    end
  end
end
