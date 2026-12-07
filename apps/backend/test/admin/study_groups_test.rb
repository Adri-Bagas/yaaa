require_relative '../test_helper'

class StudyGroupsTest < PostgresTest
  FakeTeacher = Struct.new(:id, :name, :deleted_at, keyword_init: true)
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

    payload = StudyGroupSerializer.render_as_hash(group)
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

    payload = GroupStudentSerializer.render_as_hash(enrollment)
    assert_equal({ enrollment_id: 50, id: 99, name: 'Andi', nis: '2026009' }, payload)
  end

  def test_create_study_group_validations_and_duplicate_handling
    year = create_academic_year(year: '2026/2027')
    teacher = create_teacher(name: 'Ibu Sari')
    deleted_teacher = create_teacher(name: 'Deleted Teacher')
    deleted_teacher.update(deleted_at: Time.now.utc)
    create_group(academic_year: year, name: '7A')

    missing_name = StudyGroups::CreateService.call(
      attributes: { 'name' => '  ', 'grade_level' => 7, 'academic_year_id' => year.id }
    )
    assert_equal [true, 422, ['name_required']],
                 [missing_name.failure?, missing_name.status, missing_name.errors]

    bad_grade = StudyGroups::CreateService.call(
      attributes: { 'name' => '7B', 'grade_level' => 13, 'academic_year_id' => year.id }
    )
    assert_equal [true, 422, ['invalid_grade_level']],
                 [bad_grade.failure?, bad_grade.status, bad_grade.errors]

    bad_year = StudyGroups::CreateService.call(
      attributes: { 'name' => '7B', 'grade_level' => 7, 'academic_year_id' => 99_999 }
    )
    assert_equal [true, 422, ['academic_year_not_found']],
                 [bad_year.failure?, bad_year.status, bad_year.errors]

    deleted_teacher_res = StudyGroups::CreateService.call(
      attributes: {
        'name' => '7B', 'grade_level' => 7, 'academic_year_id' => year.id,
        'homeroom_teacher_id' => deleted_teacher.id
      }
    )
    assert_equal [true, 422, ['homeroom_teacher_not_found']],
                 [deleted_teacher_res.failure?, deleted_teacher_res.status, deleted_teacher_res.errors]

    duplicate = StudyGroups::CreateService.call(
      attributes: { 'name' => '7A', 'grade_level' => 7, 'academic_year_id' => year.id }
    )
    assert_equal [true, 409, ['study_group_name_taken']],
                 [duplicate.failure?, duplicate.status, duplicate.errors]

    created = StudyGroups::CreateService.call(
      attributes: {
        'name' => ' 7B ', 'grade_level' => 7,
        'academic_year_id' => year.id, 'homeroom_teacher_id' => teacher.id
      }
    )
    assert created.success?
    assert_equal 201, created.status
    assert_equal '7B', created.data[:name]
    assert_equal teacher.id, created.data[:homeroom_teacher_id]
  end

  def test_update_study_group_rejects_changing_academic_year_and_updates_fields
    year = create_academic_year(year: '2026/2027')
    other_year = create_academic_year(year: '2027/2028')
    teacher = create_teacher(name: 'Ibu Sari')
    group_7a = create_group(academic_year: year, name: '7A')
    create_group(academic_year: year, name: '7B')

    missing = StudyGroups::UpdateService.call(
      id: 99_999, attributes: { 'name' => '7C', 'grade_level' => 7 }
    )
    assert_equal [true, 404, ['study_group_not_found']],
                 [missing.failure?, missing.status, missing.errors]

    year_changed = StudyGroups::UpdateService.call(
      id: group_7a.id,
      attributes: { 'name' => '7A', 'grade_level' => 7, 'academic_year_id' => other_year.id }
    )
    assert_equal [true, 422, ['academic_year_fixed']],
                 [year_changed.failure?, year_changed.status, year_changed.errors]

    dup_name = StudyGroups::UpdateService.call(
      id: group_7a.id, attributes: { 'name' => '7B', 'grade_level' => 7 }
    )
    assert_equal [true, 409, ['study_group_name_taken']],
                 [dup_name.failure?, dup_name.status, dup_name.errors]

    updated = StudyGroups::UpdateService.call(
      id: group_7a.id,
      attributes: {
        'name' => '7A-Unggulan', 'grade_level' => 8,
        'homeroom_teacher_id' => teacher.id, 'academic_year_id' => year.id
      }
    )
    assert updated.success?
    assert_equal 200, updated.status
    group_7a.reload
    assert_equal '7A-Unggulan', group_7a.name
    assert_equal 8, group_7a.grade_level
    assert_equal teacher.id, group_7a.homeroom_teacher_id
  end
end
