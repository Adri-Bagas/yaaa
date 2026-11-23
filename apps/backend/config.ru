require 'bundler/setup'
require 'dotenv'
Dotenv.load('.env') if ENV['RACK_ENV'] != 'production'

Bundler.require

require_relative 'config/database'

require_relative 'config/loader'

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
