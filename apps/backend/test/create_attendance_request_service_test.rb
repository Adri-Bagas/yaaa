require 'minitest/autorun'
require 'tempfile'

# Stubs so the service runs without a database
Student = Struct.new(:id) do
  def self.for_user(user_id) = user_id ? new(1) : nil
end
class RequestAttendance
  def self.create(attrs) = attrs
end
require_relative '../app/services/create_attendance_request_service'

class CreateAttendanceRequestServiceTest < Minitest::Test
  def setup
    ENV['UPLOAD_DIR'] = Dir.mktmpdir
  end

  def call(params, user_id: 7) = CreateAttendanceRequestService.call(user_id: user_id, params: params)
  def valid = { 'kind' => 'sick', 'start_date' => '2026-11-24', 'reason' => 'Demam' }

  def test_single_day_request
    result = call(valid)
    assert result.success?
    assert_equal Date.new(2026, 11, 24), result.request[:end_date]
    assert_equal 'sick', result.request[:request_status]
  end

  def test_rejects_non_students_bad_kind_dates_and_empty_reason
    refute call(valid, user_id: nil).success?
    refute call(valid.merge('kind' => 'present')).success?
    refute call(valid.merge('start_date' => 'kemarin')).success?
    refute call(valid.merge('end_date' => '2026-11-20')).success?
    refute call(valid.merge('reason' => '  ')).success?
  end

  def test_file_type_and_size
    pdf = Tempfile.new(['bukti', '.pdf']).tap { |f| f.write('%PDF'); f.flush }
    ok = call(valid.merge('file' => { type: 'application/pdf', tempfile: pdf }))
    assert ok.success?
    assert File.exist?(File.join(ENV['UPLOAD_DIR'], File.basename(ok.request[:file_url])))

    refute call(valid.merge('file' => { type: 'text/html', tempfile: pdf })).success?
    big = Tempfile.new('big').tap { |f| f.write('x' * (5 * 1024 * 1024 + 1)); f.flush }
    refute call(valid.merge('file' => { type: 'image/png', tempfile: big })).success?
  end
end
