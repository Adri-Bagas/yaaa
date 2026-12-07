require_relative '../test_helper'

class AcademicYearsTest < PostgresTest
  FakeStudyGroup = Struct.new(:id, :deleted_at, keyword_init: true)

  class FakeAcademicYearRecord
    attr_accessor :id, :year, :is_active, :study_groups

    def initialize(id:, year:, is_active:, study_groups: [])
      @id = id
      @year = year
      @is_active = is_active
      @study_groups = study_groups
    end
  end

  def test_label_accepts_valid_consecutive_years
    assert AcademicYear.valid_label?('2026/2027')
    assert_equal '2026/2027', AcademicYear.normalize_label(' 2026/2027 ')
  end

  def test_label_rejects_invalid_or_non_consecutive_years
    %W[2026/2026 2026/2028 2027/2026 26/27 2026/27 2026-2027 abc/def 2026/2027\n2027/2028].each do |bad|
      refute AcademicYear.valid_label?(bad), "Expected #{bad.inspect} to be rejected"
    end

    refute AcademicYear.valid_label?('')
    refute AcademicYear.valid_label?('   ')
    refute AcademicYear.valid_label?(nil)
    refute AcademicYear.valid_label?(2026)
  end

  def test_serializer_returns_expected_shape_and_active_study_group_count
    year = FakeAcademicYearRecord.new(
      id: 1,
      year: '2026/2027',
      is_active: true,
      study_groups: [
        FakeStudyGroup.new(id: 10, deleted_at: nil),
        FakeStudyGroup.new(id: 11, deleted_at: Time.now.utc),
        FakeStudyGroup.new(id: 12, deleted_at: nil)
      ]
    )

    payload = AcademicYearSerializer.render_as_hash(year)
    assert_equal({ id: 1, year: '2026/2027', is_active: true, study_groups: 2 }, payload)

    overridden = AcademicYearSerializer.render_as_hash(year, study_group_counts: { 1 => 5 })
    assert_equal({ id: 1, year: '2026/2027', is_active: true, study_groups: 5 }, overridden)
  end

  def test_create_service_validates_missing_and_invalid_year
    missing = AcademicYears::CreateService.call(attributes: {})
    assert missing.failure?
    assert_equal 422, missing.status
    assert_equal ['year_required'], missing.errors

    invalid = AcademicYears::CreateService.call(attributes: { 'year' => '2026/2026' })
    assert invalid.failure?
    assert_equal 422, invalid.status
    assert_equal ['invalid_academic_year'], invalid.errors
  end

  def test_create_service_creates_inactive_year_and_rejects_duplicates
    AcademicYear.create(year: '2026/2027', is_active: true)

    dup = AcademicYears::CreateService.call(attributes: { 'year' => '2026/2027' })
    assert dup.failure?
    assert_equal 409, dup.status
    assert_equal ['academic_year_exists'], dup.errors

    created = AcademicYears::CreateService.call(
      attributes: { 'year' => ' 2027/2028 ', 'is_active' => true }
    )
    assert created.success?
    assert_equal 201, created.status
    assert_equal(
      { id: AcademicYear.where(year: '2027/2028').first.id,
        year: '2027/2028', is_active: false, study_groups: 0 },
      created.data
    )
  end

  def test_activate_service_toggles_active_year_in_single_transaction
    first = AcademicYear.create(year: '2025/2026', is_active: true)
    second = AcademicYear.create(year: '2026/2027', is_active: false)

    missing = AcademicYears::ActivateService.call(id: 99_999)
    assert missing.failure?
    assert_equal 404, missing.status
    assert_equal ['academic_year_not_found'], missing.errors

    result = AcademicYears::ActivateService.call(id: second.id)
    assert result.success?
    assert_equal 200, result.status
    refute first.reload.is_active
    assert second.reload.is_active
    assert_equal({ id: second.id, year: '2026/2027', is_active: true, study_groups: 0 }, result.data)
  end
end
