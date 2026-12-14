require 'json'
require 'socket'

module Helpers
  # Fail-open raw TCP NDJSON emitter for Ruby -> Go apps/comms internal sync (:9002).
  module CommsEventEmitter
    module_function

    def emit(event, payload = {}, addr: nil, secret: nil, timeout: 0.5)
      return false if ENV['RACK_ENV'] == 'test' && addr.nil?

      target = (addr || ENV.fetch('COMMS_INTERNAL_ADDR', '127.0.0.1:9002')).to_s.strip
      return false if target.empty?

      host, port_str = target.split(':', 2)
      port = port_str.to_i
      return false if host.to_s.empty? || port <= 0

      sync_secret = secret || ENV.fetch('INTERNAL_SYNC_SECRET', 'dev-internal-secret')
      line = JSON.generate({ secret: sync_secret, event: event.to_s, payload: payload }) + "\n"

      socket = Socket.tcp(host, port, connect_timeout: timeout)
      socket.setsockopt(Socket::IPPROTO_TCP, Socket::TCP_NODELAY, 1)
      socket.write(line)
      socket.flush
      socket.wait_readable(timeout) && socket.gets
      true
    rescue StandardError => e
      warn "[comms-sync] emit(#{event}) skipped: #{e.class}: #{e.message}"
      false
    ensure
      socket&.close
    end
  end
end
