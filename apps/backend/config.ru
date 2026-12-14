require 'bundler/setup'
require 'dotenv'
require 'zeitwerk'
Dotenv.load('.env') if ENV['RACK_ENV'] != 'production'

Bundler.require

require_relative 'config/database'
require_relative 'config/redis'

loader = Zeitwerk::Loader.new
loader.push_dir(File.join(__dir__, 'app/controllers'))
loader.push_dir(File.join(__dir__, 'app/models'))
loader.push_dir(File.join(__dir__, 'app/serializers'))
loader.push_dir(File.join(__dir__, 'app/services'))
loader.push_dir(File.join(__dir__, 'lib'))
loader.push_dir(File.join(__dir__, 'routes'))
loader.setup

require_relative 'app'

# Rebuild the room geo index from Postgres on boot. Non-fatal: the app must
# start even when Redis is down, and cache-aside fills entries on first use.
begin
  Helpers::RoomGeoCache.warm!
rescue StandardError => e
  warn "[room-geo] warm failed: #{e.class}: #{e.message}"
end

use Rack::Cors do
  allow do
    origins '*' # Restrict to specific origins in production
    resource '*',
      headers: :any,
      methods: [:get, :post, :put, :patch, :delete, :options, :head]
  end
end

use Middleware::Authenticate

if ENV.fetch("RACK_ENV") == "production"

  AuthRoutes.freeze
  RoleRoutes.freeze
  UserRoutes.freeze
  ScheduleRoutes.freeze
  AttendanceRoutes.freeze
  AttendanceRequestRoutes.freeze
  TeacherRoutes.freeze
  HomeroomRoutes.freeze
  InternalCommsRoutes.freeze

  run App.freeze.app
else
  run App.app
end
