require 'bundler/setup'
require 'dotenv'
require 'zeitwerk'
Dotenv.load('.env') if ENV['RACK_ENV'] != 'production'

Bundler.require

require_relative 'config/database'

loader = Zeitwerk::Loader.new
loader.push_dir(File.join(__dir__, 'app/controllers'))
loader.push_dir(File.join(__dir__, 'app/models'))
loader.push_dir(File.join(__dir__, 'app/serializers'))
loader.push_dir(File.join(__dir__, 'app/services'))
loader.push_dir(File.join(__dir__, 'lib/middleware'))
loader.push_dir(File.join(__dir__, 'routes'))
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

run App.freeze.app
