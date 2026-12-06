require "redis"
require "connection_pool"

REDIS = ConnectionPool.new(
  size: Integer(ENV.fetch("PUMA_MAX_THREADS", 5)),
  timeout: 5
) do
  Redis.new(url: ENV.fetch("REDIS_URL"))
end
