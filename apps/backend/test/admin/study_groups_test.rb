require 'minitest/autorun'
require 'sequel'

require_relative '../../app/services/service'
require_relative '../../app/serializers/admin/study_group_serializer'
require_relative '../../app/serializers/admin/group_student_serializer'
require_relative '../../app/services/admin/study_group_validation'
require_relative '../../app/services/admin/create_study_group_service'
require_relative '../../app/services/admin/update_study_group_service'

class StudyGroupsTest < Minitest::Test
  FakeTeacher = Struct.new(:id, :name, :deleted_at, keyword_init: true)
  FakeAcademicYear = Struct.new(:id, :year, :is_active, keyword_init: true)
  FakeEnrollment = Struct.new(:id, :status, :deleted_at, :student, keyword_init: true)
  FakeStudent = Struct.new(:id, :name, :local_student_id, keyword_init: true)

  class FakeStudyGroupRecord
    attr_accessor :id, :name, :grade_level, :academic_year_id,
                  :homeroom_teacher_id, :homeroom_teacher, :deleted_at,
                  :student_enrollments

    def initialize(
      id:, name:, grade_level:, academic_year_id:,
      homeroom_teacher_id: nil, homeroom_teacher: nil, deleted_at: nil,
      student_enrollments: []
    )
      @id = id
      @name = name
      @grade_level = grade_level
      @academic_year_id = academic_year_id
      @homeroom_teacher_id = homeroom_teacher_id
      @homeroom_teacher = homeroom_teacher
      @deleted_at = deleted_at
      @student_enrollments = student_enrollments
    end

    def update(attrs)
      attrs.each { |key, value| public_send("#{key}=", value) }
      self
    end
  end

  class FakeDataset
    def initialize(records)
      @records = records
    end

    def where(conditions)
      matched = @records.select do |record|
        conditions.all? { |key, value| record.public_send(key) == value }
      end
      FakeDataset.new(matched)
    end

    def exclude(conditions)
      matched = @records.reject do |record|
        conditions.all? { |key, value| record.public_send(key) == value }
      end
      FakeDataset.new(matched)
    end

    def any?
      @records.any?
    end

    def first
      @records.first
    end
  end

  class FakeModel
    attr_reader :records

    def initialize(records = [], raise_unique_on_create: false)
      @records = records
      @raise_unique_on_create = raise_unique_on_create
      @next_id = (records.map(&:id).max || 0) + 1
    end

    def active
      where(deleted_at: nil)
    end

    def where(conditions)
      FakeDataset.new(@records).where(conditions)
    end

    def create(attrs)
      raise Sequel::UniqueConstraintViolation, 'duplicate study group' if @raise_unique_on_create

      record = FakeStudyGroupRecord.new(
        id: @next_id,
        name: attrs.fetch(:name),
        grade_level: attrs.fetch(:grade_level),
        academic_year_id: attrs.fetch(:academic_year_id),
        homeroom_teacher_id: attrs[:homeroom_teacher_id]
      )
      @next_id += 1
      @records << record
      record
    end
  end

  def test_study_group_serializer_shape_and_active_student_count
    teacher = FakeTeacher.new(id: 10, name: 'Ibu Sari', deleted_at: nil)
    group = FakeStudyGroupRecord.new(
      id: 1,
      name: '7A',
      grade_level: 7,
      academic_year_id: 2,
      homeroom_teacher_id: 10,
      homeroom_teacher: teacher,
      student_enrollments: [
        FakeEnrollment.new(id: 1, status: 'active', deleted_at: nil),
        FakeEnrollment.new(id: 2, status: 'active', deleted_at: Time.now.utc),
        FakeEnrollment.new(id: 3, status: 'promoted', deleted_at: nil)
      ]
    )

    payload = Admin::StudyGroupSerializer.render_as_hash(group)
    assert_equal(
      {
        id: 1,
        name: '7A',
        grade_level: 7,
        academic_year_id: 2,
        homeroom_teacher_id: 10,
        homeroom_teacher: 'Ibu Sari',
        students: 1
      },
      payload
    )
  end

  def test_group_student_serializer_shape
    student = FakeStudent.new(id: 99, name: 'Andi', local_student_id: '2026009')
    enrollment = FakeEnrollment.new(id: 50, status: 'active', deleted_at: nil, student: student)

    payload = Admin::GroupStudentSerializer.render_as_hash(enrollment)
    assert_equal({ enrollment_id: 50, id: 99, name: 'Andi', nis: '2026009' }, payload)
  end

  def test_create_study_group_validations_and_duplicate_handling
    year_model = FakeModel.new([FakeAcademicYear.new(id: 1, year: '2026/2027', is_active: true)])
    teacher_model = FakeModel.new([
      FakeTeacher.new(id: 10, name: 'Ibu Sari', deleted_at: nil),
      FakeTeacher.new(id: 11, name: 'Deleted Teacher', deleted_at: Time.now.utc)
    ])
    group_model = FakeModel.new([
      FakeStudyGroupRecord.new(id: 1, name: '7A', grade_level: 7, academic_year_id: 1)
    ])

    missing_name = Admin::CreateStudyGroupService.call(
      attributes: { 'name' => '  ', 'grade_level' => 7, 'academic_year_id' => 1 },
      study_group_model: group_model, academic_year_model: year_model, teacher_model: teacher_model
    )
    assert_equal [true, 422, ['name_required']], [missing_name.failure?, missing_name.status, missing_name.errors]

    bad_grade = Admin::CreateStudyGroupService.call(
      attributes: { 'name' => '7B', 'grade_level' => 13, 'academic_year_id' => 1 },
      study_group_model: group_model, academic_year_model: year_model, teacher_model: teacher_model
    )
    assert_equal [true, 422, ['invalid_grade_level']], [bad_grade.failure?, bad_grade.status, bad_grade.errors]

    bad_year = Admin::CreateStudyGroupService.call(
      attributes: { 'name' => '7B', 'grade_level' => 7, 'academic_year_id' => 99 },
      study_group_model: group_model, academic_year_model: year_model, teacher_model: teacher_model
    )
    assert_equal [true, 422, ['academic_year_not_found']], [bad_year.failure?, bad_year.status, bad_year.errors]

    deleted_teacher = Admin::CreateStudyGroupService.call(
      attributes: { 'name' => '7B', 'grade_level' => 7, 'academic_year_id' => 1, 'homeroom_teacher_id' => 11 },
      study_group_model: group_model, academic_year_model: year_model, teacher_model: teacher_model
    )
    assert_equal [true, 422, ['homeroom_teacher_not_found']],
                 [deleted_teacher.failure?, deleted_teacher.status, deleted_teacher.errors]

    duplicate = Admin::CreateStudyGroupService.call(
      attributes: { 'name' => '7A', 'grade_level' => 7, 'academic_year_id' => 1 },
      study_group_model: group_model, academic_year_model: year_model, teacher_model: teacher_model
    )
    assert_equal [true, 409, ['study_group_name_taken']], [duplicate.failure?, duplicate.status, duplicate.errors]

    created = Admin::CreateStudyGroupService.call(
      attributes: { 'name' => ' 7B ', 'grade_level' => 7, 'academic_year_id' => 1, 'homeroom_teacher_id' => nil },
      study_group_model: group_model, academic_year_model: year_model, teacher_model: teacher_model
    )
    assert created.success?
    assert_equal 201, created.status
    assert_equal '7B', created.data[:name]
    assert_nil created.data[:homeroom_teacher_id]
  end

  def test_update_study_group_rejects_changing_academic_year_and_updates_fields
    teacher_model = FakeModel.new([FakeTeacher.new(id: 10, name: 'Ibu Sari', deleted_at: nil)])
    g1 = FakeStudyGroupRecord.new(id: 1, name: '7A', grade_level: 7, academic_year_id: 1)
    g2 = FakeStudyGroupRecord.new(id: 2, name: '7B', grade_level: 7, academic_year_id: 1)
    group_model = FakeModel.new([g1, g2])

    missing = Admin::UpdateStudyGroupService.call(
      id: 99, attributes: { 'name' => '7C', 'grade_level' => 7 },
      study_group_model: group_model, teacher_model: teacher_model
    )
    assert_equal [true, 404, ['study_group_not_found']], [missing.failure?, missing.status, missing.errors]

    year_changed = Admin::UpdateStudyGroupService.call(
      id: 1, attributes: { 'name' => '7A', 'grade_level' => 7, 'academic_year_id' => 2 },
      study_group_model: group_model, teacher_model: teacher_model
    )
    assert_equal [true, 422, ['academic_year_fixed']], [year_changed.failure?, year_changed.status, year_changed.errors]

    dup_name = Admin::UpdateStudyGroupService.call(
      id: 1, attributes: { 'name' => '7B', 'grade_level' => 7 },
      study_group_model: group_model, teacher_model: teacher_model
    )
    assert_equal [true, 409, ['study_group_name_taken']], [dup_name.failure?, dup_name.status, dup_name.errors]

    updated = Admin::UpdateStudyGroupService.call(
      id: 1,
      attributes: { 'name' => '7A-Unggulan', 'grade_level' => 8, 'homeroom_teacher_id' => 10, 'academic_year_id' => 1 },
      study_group_model: group_model,
      teacher_model: teacher_model
    )
    assert updated.success?
    assert_equal 200, updated.status
    assert_equal '7A-Unggulan', g1.name
    assert_equal 8, g1.grade_level
    assert_equal 10, g1.homeroom_teacher_id
  end
end
