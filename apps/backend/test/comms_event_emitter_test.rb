require 'minitest/autorun'
require 'socket'
require 'json'
require_relative '../lib/helpers/comms_event_emitter'

class CommsEventEmitterTest < Minitest::Test
  def test_emits_ndjson_event_over_raw_tcp
    server = TCPServer.new('127.0.0.1', 0)
    port = server.addr[1]
    received = nil

    thread = Thread.new do
      client = server.accept
      received = client.gets
      client.write("{\"ok\":true}\n")
      client.close
    ensure
      server.close
    end

    ok = Helpers::CommsEventEmitter.emit(
      'attendance.corrected',
      { student_user_id: 41, schedule_id: 12, to_status: 'present' },
      addr: "127.0.0.1:#{port}",
      secret: 'test-secret',
      timeout: 1.0
    )

    thread.join(2)
    assert ok, 'expected emit to return true'
    parsed = JSON.parse(received)
    assert_equal 'test-secret', parsed['secret']
    assert_equal 'attendance.corrected', parsed['event']
    assert_equal 41, parsed.dig('payload', 'student_user_id')
  end

  def test_fail_open_when_comms_port_is_closed
    server = TCPServer.new('127.0.0.1', 0)
    closed_port = server.addr[1]
    server.close

    ok = Helpers::CommsEventEmitter.emit(
      'device.reset',
      { user_id: 41 },
      addr: "127.0.0.1:#{closed_port}",
      secret: 'test-secret',
      timeout: 0.2
    )

    refute ok, 'expected emit to fail-open and return false'
  end
end
