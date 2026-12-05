require 'minitest/autorun'
require 'sequel'

Sequel.mock(host: :postgres) if Sequel::DATABASES.empty?

require_relative '../../lib/modules/authenticable'
require_relative '../../app/helpers/searchable'
require_relative '../../app/models/teacher'
require_relative '../../app/controllers/controller'
require_relative '../../app/controllers/teachers_controller'
require_relative '../../app/serializers/teacher_serializer'

class TeachersTest < Minitest::Test
  FakeUser = Struct.new(:email, keyword_init: true)
  FakeGroup = Struct.new(:name, :deleted_at, keyword_init: true)
  FakeSchedule = Struct.new(:id, :deleted_at, keyword_init: true)
  FakeTeacher = Struct.new(
    :id, :name, :employee_number, :work_email, :user_id, :user,
    :schedules, :homeroom_groups,
    keyword_init: true
  )

  def test_serializer_uses_linked_user_email_and_precomputed_counts
    teacher = FakeTeacher.new(
      id: 5,
      name: 'Ibu Sari',
      employee_number: 'NIP-001',
      work_email: 'work@school.id',
      user_id: 19,
      user: FakeUser.new(email: 'sari@example.com')
    )

    payload = TeacherSerializer.render_as_hash(
      teacher,
      lesson_counts: { 5 => 10 },
      homeroom_names_by_teacher_id: { 5 => %w[7A 7B] }
    )

    assert_equal(
      {
        id: 5,
        name: 'Ibu Sari',
        employee_number: 'NIP-001',
        email: 'sari@example.com',
        user_id: 19,
        lessons: 10,
        homeroom_of: %w[7A 7B]
      },
      payload
    )
  end

  def test_serializer_falls_back_to_work_email_and_filters_soft_deleted_records
    teacher = FakeTeacher.new(
      id: 6,
      name: 'Pak Joko',
      employee_number: 'NIP-002',
      work_email: 'joko@school.id',
      user_id: nil,
      user: nil,
      schedules: [
        FakeSchedule.new(id: 1, deleted_at: nil),
        FakeSchedule.new(id: 2, deleted_at: Time.now.utc)
      ],
      homeroom_groups: [
        FakeGroup.new(name: '8B', deleted_at: nil),
        FakeGroup.new(name: '8A', deleted_at: Time.now.utc)
      ]
    )

    payload = TeacherSerializer.render_as_hash(teacher)

    assert_equal(
      {
        id: 6,
        name: 'Pak Joko',
        employee_number: 'NIP-002',
        email: 'joko@school.id',
        user_id: nil,
        lessons: 1,
        homeroom_of: ['8B']
      },
      payload
    )
  end

  def test_search_builds_case_insensitive_filter_across_teacher_columns
    db = Sequel.mock(host: :postgres)
    base = db[:teachers].where(deleted_at: nil)

    filtered = Searchable.apply(base, 'NIP-001', Teacher::SEARCH_COLUMNS)
    sql = filtered.sql
    assert_includes sql, '"name" ILIKE \'%NIP-001%\''
    assert_includes sql, '"employee_number" ILIKE \'%NIP-001%\''
    assert_includes sql, 'LIMIT 200'
  end

  def test_teachers_controller_requires_admin_authorization
    request_class = Struct.new(:env, :params) do
      def halt(status, body)
        throw :halt, [status, body]
      end
    end

    halted = catch(:halt) do
      TeachersController.new(request_class.new({}, {}), {}).index
    end
    assert_equal [401, '{"error":"unauthorized"}'], halted

    non_admin = Struct.new(:role) do
      def has_role?(*roles)
        roles.include?(role)
      end
    end.new('teacher')

    halted_forbidden = catch(:halt) do
      TeachersController.new(
        request_class.new({ 'auth.user' => non_admin, 'auth.device' => Object.new }, {}),
        {}
      ).index
    end
    assert_equal [403, '{"error":"forbidden"}'], halted_forbidden
  end
end
