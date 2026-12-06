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
loader.push_dir(File.join(__dir__, 'app/helpers'))
loader.setup

require_relative 'app'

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

  run App.freeze.app
else
  run App.app
end
