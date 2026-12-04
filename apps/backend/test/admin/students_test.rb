require 'minitest/autorun'
require 'sequel'

require_relative '../../lib/modules/authenticable'
require_relative '../../app/controllers/controller'
require_relative '../../app/controllers/admin/searchable'
require_relative '../../app/controllers/admin/students_controller'
require_relative '../../app/serializers/admin/student_serializer'

class StudentsTest < Minitest::Test
  FakeUser = Struct.new(:email, keyword_init: true)
  FakeGroup = Struct.new(:id, :name, keyword_init: true)
  FakeStudent = Struct.new(
    :id, :name, :local_student_id, :national_student_id, :cohort_year,
    :user_id, :user, :active_study_group,
    keyword_init: true
  )

  class SearchHarness
    include Admin::Searchable

    attr_reader :params, :request

    def initialize(params = {}, request_params = {})
      @params = params
      @request = Struct.new(:params).new(request_params)
    end

    def filter(dataset, columns)
      apply_search(dataset, search_query, columns)
    end
  end

  def test_serializer_with_user_and_active_study_group
    student = FakeStudent.new(
      id: 7,
      name: 'Budi Santoso',
      local_student_id: '2026001',
      national_student_id: '0099887766',
      cohort_year: '2026',
      user_id: 42,
      user: FakeUser.new(email: 'budi@example.com')
    )
    group = FakeGroup.new(id: 3, name: '7A')

    payload = Admin::StudentSerializer.render_as_hash(
      student,
      active_groups_by_student_id: { 7 => group }
    )

    assert_equal(
      {
        id: 7,
        name: 'Budi Santoso',
        nis: '2026001',
        nisn: '0099887766',
        cohort_year: '2026',
        email: 'budi@example.com',
        user_id: 42,
        study_group: '7A',
        study_group_id: 3
      },
      payload
    )
  end

  def test_serializer_without_user_or_active_study_group
    student = FakeStudent.new(
      id: 8,
      name: 'Siti Aminah',
      local_student_id: '2026002',
      national_student_id: '0099887767',
      cohort_year: '2026',
      user_id: nil,
      user: nil
    )

    payload = Admin::StudentSerializer.render_as_hash(
      student,
      active_groups_by_student_id: {}
    )

    assert_equal(
      {
        id: 8,
        name: 'Siti Aminah',
        nis: '2026002',
        nisn: '0099887767',
        cohort_year: '2026',
        email: nil,
        user_id: nil,
        study_group: nil,
        study_group_id: nil
      },
      payload
    )
  end

  def test_search_builds_case_insensitive_filter_across_student_columns
    db = Sequel.mock(host: :postgres)
    base = db[:students].where(deleted_at: nil)

    unfiltered = SearchHarness.new({ 'q' => '   ' }).filter(base, Admin::StudentsController::SEARCH_COLUMNS)
    assert_equal 'SELECT * FROM "students" WHERE ("deleted_at" IS NULL)', unfiltered.sql

    filtered = SearchHarness.new({ 'q' => 'budi_1%' }).filter(base, Admin::StudentsController::SEARCH_COLUMNS)
    sql = filtered.sql
    assert_includes sql, '"name" ILIKE \'%budi\\_1\\%%\''
    assert_includes sql, '"local_student_id" ILIKE \'%budi\\_1\\%%\''
    assert_includes sql, '"national_student_id" ILIKE \'%budi\\_1\\%%\''
  end

  def test_students_controller_requires_admin_authorization
    halted = nil
    request_class = Struct.new(:env, :params) do
      def halt(status, body)
        throw :halt, [status, body]
      end
    end

    halted = catch(:halt) do
      Admin::StudentsController.new(request_class.new({}, {}), {}).index
    end
    assert_equal [401, '{"error":"unauthorized"}'], halted

    non_admin = Struct.new(:role) do
      def has_role?(*roles)
        roles.include?(role)
      end
    end.new('student')

    halted_forbidden = catch(:halt) do
      Admin::StudentsController.new(
        request_class.new({ 'auth.user' => non_admin, 'auth.device' => Object.new }, {}),
        {}
      ).index
    end
    assert_equal [403, '{"error":"forbidden"}'], halted_forbidden
  end
end
