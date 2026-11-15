require 'sequel'

max_threads = ENV.fetch("PUMA_MAX_THREADS", 5).to_i

DB = Sequel.connect(
  ENV.fetch("DATABASE_URL") { 'postgres://postgres:postgres@localhost:5432/app_dev' },
  max_connections: ENV.fetch("DB_POOL", max_threads + 2).to_i,
  pool_timeout: ENV.fetch("DB_POOL_TIMEOUT", 5).to_i
)

DB.extension :pg_json
DB.extension :pg_enum

# Shared plugins
Sequel::Model.plugin :timestamps, update_on_create: true
Sequel::Model.plugin :json_serializer

if ENV["RACK_ENV"] == "development"
  require 'logger'
  DB.loggers << Logger.new($stdout)
end
