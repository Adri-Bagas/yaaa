require 'minitest/autorun'
require 'rack/mock'
require 'roda'
require_relative '../../app/services/service'
require_relative '../../app/services/admin/timetable_service'
require_relative '../../app/services/admin/subject_service'
require_relative '../../lib/modules/authenticable'
require_relative '../../app/controllers/controller'
require_relative '../../app/controllers/admin/timetable_controller'
require_relative '../../app/controllers/admin/subjects_controller'
require_relative '../../app/controllers/admin/rooms_controller'
require_relative '../../app/controllers/admin/schedules_controller'
require_relative '../../routes/admin_timetable_routes'

class TimetableRoutesTest < Minitest::Test
  FakeUser = Struct.new(:role) do
    def has_role?(*roles)
      roles.include?(role)
    end
  end

  def test_every_route_requires_admin
    request = Rack::MockRequest.new(AdminTimetableRoutes.app)
    %w[subjects rooms schedules].each do |resource|
      { get: '', post: '', put: '/1', delete: '/1' }.each do |verb, suffix|
        path = "/#{resource}#{suffix}"
        anonymous = request.public_send(verb, path)
        assert_equal 401, anonymous.status
        assert_equal({ 'errors' => ['unauthorized'] }, JSON.parse(anonymous.body))

        student = request.public_send(verb, path, 'auth.user' => FakeUser.new('student'),
                                     'auth.device' => Object.new)
        assert_equal 403, student.status
        assert_equal({ 'errors' => ['forbidden'] }, JSON.parse(student.body))
      end
    end
  end

  def test_admin_gets_contract_error_for_invalid_body
    request = Rack::MockRequest.new(AdminTimetableRoutes.app)
    response = request.post('/subjects', input: '[]', 'auth.user' => FakeUser.new('admin'),
                           'auth.device' => Object.new)
    assert_equal 400, response.status
    assert_equal({ 'errors' => ['invalid_json_body'] }, JSON.parse(response.body))
  end
end
