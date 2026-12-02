max_threads_count = ENV.fetch("PUMA_MAX_THREADS", 5).to_i
min_threads_count = ENV.fetch("PUMA_MIN_THREADS", max_threads_count).to_i
threads min_threads_count, max_threads_count

workers ENV.fetch("PUMA_WORKERS", 0).to_i
bind    "tcp://0.0.0.0:#{ENV.fetch('PORT', 3000)}"

environment ENV.fetch("RACK_ENV", "development")
preload_app!

before_fork do
  DB.disconnect if defined?(DB)
end

on_worker_boot do
  DB.test_connection if defined?(DB)
end
