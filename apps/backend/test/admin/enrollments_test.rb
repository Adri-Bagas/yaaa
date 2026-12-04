require 'minitest/autorun'
require 'sequel'

require_relative '../../app/services/service'
require_relative '../../app/services/admin/enroll_student_service'
require_relative '../../app/services/admin/remove_enrollment_service'

class EnrollmentsTest < Minitest::Test
  FakeStudent = Struct.new(:id, :deleted_at, keyword_init: true)
  FakeStudyGroup = Struct.new(:id, :academic_year_id, :deleted_at, keyword_init: true)

  class FakeEnrollmentRecord
    attr_accessor :id, :student_id, :study_group_id, :academic_year_id, :status, :deleted_at

    def initialize(id:, student_id:, study_group_id:, academic_year_id:, status: 'active', deleted_at: nil)
      @id = id
      @student_id = student_id
      @study_group_id = study_group_id
      @academic_year_id = academic_year_id
      @status = status
      @deleted_at = deleted_at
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

    def first
      @records.first
    end
  end

  class FakeModel
    attr_reader :records

    def initialize(records = [])
      @records = records
      @next_id = (records.map(&:id).max || 0) + 1
    end

    def active
      where(deleted_at: nil)
    end

    def where(conditions)
      FakeDataset.new(@records).where(conditions)
    end

    def create(attrs)
      record = FakeEnrollmentRecord.new(
        id: @next_id,
        student_id: attrs.fetch(:student_id),
        study_group_id: attrs.fetch(:study_group_id),
        academic_year_id: attrs.fetch(:academic_year_id),
        status: attrs.fetch(:status)
      )
      @next_id += 1
      @records << record
      record
    end
  end

  class FakeDB
    def transaction
      yield
    end
  end

  def test_enroll_student_validates_active_student_and_study_group
    student_model = FakeModel.new([FakeStudent.new(id: 1, deleted_at: Time.now.utc)])
    group_model = FakeModel.new([FakeStudyGroup.new(id: 10, academic_year_id: 2, deleted_at: nil)])
    enrollment_model = FakeModel.new

    missing_student = Admin::EnrollStudentService.call(
      attributes: { 'student_id' => 1, 'study_group_id' => 10 },
      student_model: student_model, study_group_model: group_model,
      enrollment_model: enrollment_model, db: FakeDB.new
    )
    assert_equal [true, 404, ['student_not_found']],
                 [missing_student.failure?, missing_student.status, missing_student.errors]

    active_student_model = FakeModel.new([FakeStudent.new(id: 2, deleted_at: nil)])
    missing_group = Admin::EnrollStudentService.call(
      attributes: { 'student_id' => 2, 'study_group_id' => 99 },
      student_model: active_student_model, study_group_model: group_model,
      enrollment_model: enrollment_model, db: FakeDB.new
    )
    assert_equal [true, 404, ['study_group_not_found']],
                 [missing_group.failure?, missing_group.status, missing_group.errors]
  end

  def test_enroll_student_move_or_create_per_student_and_academic_year
    student_model = FakeModel.new([FakeStudent.new(id: 1, deleted_at: nil)])
    group_7a = FakeStudyGroup.new(id: 10, academic_year_id: 2, deleted_at: nil)
    group_7b = FakeStudyGroup.new(id: 11, academic_year_id: 2, deleted_at: nil)
    group_8a = FakeStudyGroup.new(id: 20, academic_year_id: 3, deleted_at: nil)
    group_model = FakeModel.new([group_7a, group_7b, group_8a])
    enrollment_model = FakeModel.new
    db = FakeDB.new

    # 1. First enrollment in year 2 -> 201
    created = Admin::EnrollStudentService.call(
      attributes: { 'student_id' => 1, 'study_group_id' => 10 },
      student_model: student_model, study_group_model: group_model,
      enrollment_model: enrollment_model, db: db
    )
    assert created.success?
    assert_equal 201, created.status
    assert_equal({ enrollment_id: 1, student_id: 1, study_group_id: 10 }, created.data)
    assert_equal 1, enrollment_model.records.size

    # Soft-delete then re-enroll in same year (different group) -> updates existing row, 200
    enrollment_model.records.first.update(deleted_at: Time.now.utc, status: 'promoted')

    moved = Admin::EnrollStudentService.call(
      attributes: { 'student_id' => 1, 'study_group_id' => 11 },
      student_model: student_model, study_group_model: group_model,
      enrollment_model: enrollment_model, db: db
    )
    assert moved.success?
    assert_equal 200, moved.status
    assert_equal({ enrollment_id: 1, student_id: 1, study_group_id: 11 }, moved.data)
    assert_equal 1, enrollment_model.records.size
    assert_equal 'active', enrollment_model.records.first.status
    assert_nil enrollment_model.records.first.deleted_at

    # 3. Enrollment in year 3 -> new row, 201
    next_year = Admin::EnrollStudentService.call(
      attributes: { 'student_id' => 1, 'study_group_id' => 20 },
      student_model: student_model, study_group_model: group_model,
      enrollment_model: enrollment_model, db: db
    )
    assert next_year.success?
    assert_equal 201, next_year.status
    assert_equal 2, enrollment_model.records.size
  end

  def test_remove_enrollment_soft_deletes_and_returns_204
    enrollment = FakeEnrollmentRecord.new(id: 5, student_id: 1, study_group_id: 10, academic_year_id: 2)
    model = FakeModel.new([enrollment])

    removed = Admin::RemoveEnrollmentService.call(id: 5, enrollment_model: model)
    assert removed.success?
    assert_equal 204, removed.status
    refute_nil enrollment.deleted_at

    already_deleted = Admin::RemoveEnrollmentService.call(id: 5, enrollment_model: model)
    assert_equal [true, 404, ['enrollment_not_found']],
                 [already_deleted.failure?, already_deleted.status, already_deleted.errors]
  end
end
