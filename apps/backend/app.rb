require 'roda'

class App < Roda
  plugin :json
  plugin :all_verbs
  plugin :halt

  route do |r|
    r.on 'api' do
      # Health check
      r.get 'health' do
        { status: 'healthy', timestamp: Time.now.to_i }
      end

      # Public routes scope
      r.on 'auth' do
        r.run AuthRoutes.freeze.app
      end

      # Protected routes scope (wrapped with Authenticate middleware)
      r.on 'users' do
        r.run Rack::Builder.new {
          use Authenticate
          run UserRoutes.freeze.app
        }
      end

      r.on 'attendances' do
        r.run Rack::Builder.new {
          use Authenticate
          run AttendanceRoutes.freeze.app
        }
      end

      r.on 'attendance-requests' do
        r.run Rack::Builder.new {
          use Authenticate
          run AttendanceRequestRoutes.freeze.app
        }
      end

      r.on 'schedules' do
        r.run Rack::Builder.new {
          use Authenticate
          run ScheduleRoutes.freeze.app
        }
      end

      r.on 'teacher' do
        r.run Rack::Builder.new {
          use Authenticate
          run TeacherRoutes.freeze.app
        }
      end

      r.on 'homeroom' do
        r.run Rack::Builder.new {
          use Authenticate
          run HomeroomRoutes.freeze.app
        }
      end

      r.on 'admin' do
        r.run Rack::Builder.new {
          use Authenticate
          run AdminRoutes.freeze.app
        }
      end
    end
  end
end
