require 'minitest/autorun'
require 'rack/mock'
require 'roda'
require_relative '../../app/services/service'
require_relative '../../app/services/concerns/attributes'
require_relative '../../app/services/subjects/attributes'
require_relative '../../app/services/subjects/create_service'
require_relative '../../app/services/subjects/update_service'
require_relative '../../app/services/subjects/remove_service'
require_relative '../../app/services/subjects/index_service'
require_relative '../../app/services/rooms/attributes'
require_relative '../../app/services/rooms/create_service'
require_relative '../../app/services/rooms/update_service'
require_relative '../../app/services/rooms/remove_service'
require_relative '../../app/services/rooms/index_service'
require_relative '../../app/services/schedules/write_error'
require_relative '../../app/services/schedules/write_support'
require_relative '../../app/services/schedules/create_service'
require_relative '../../app/services/schedules/update_service'
require_relative '../../app/services/schedules/remove_service'
require_relative '../../app/services/schedules/index_service'
require_relative '../../lib/modules/authenticable'
require_relative '../../app/controllers/controller'
require_relative '../../app/controllers/subjects_controller'
require_relative '../../app/controllers/rooms_controller'
require_relative '../../app/controllers/schedules_controller'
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
        assert_equal({ 'error' => 'unauthorized' }, JSON.parse(anonymous.body))

        student = request.public_send(verb, path, 'auth.user' => FakeUser.new('student'),
                                     'auth.device' => Object.new)
        assert_equal 403, student.status
        assert_equal({ 'error' => 'forbidden' }, JSON.parse(student.body))
      end
    end
  end

  def test_admin_gets_contract_error_for_invalid_body
    request = Rack::MockRequest.new(AdminTimetableRoutes.app)
    response = request.post('/subjects', input: '[]', 'auth.user' => FakeUser.new('admin'),
                           'auth.device' => Object.new)
    assert_equal 400, response.status
    assert_equal({ 'error' => 'invalid_json_body' }, JSON.parse(response.body))
  end
end
