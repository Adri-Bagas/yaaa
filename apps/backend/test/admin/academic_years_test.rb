require 'minitest/autorun'
require 'sequel'

Sequel.mock(host: :postgres) if Sequel::DATABASES.empty?

require_relative '../../app/models/academic_year'
require_relative '../../app/services/service'
require_relative '../../app/serializers/academic_year_serializer'
require_relative '../../app/services/academic_years/create_service'
require_relative '../../app/services/academic_years/activate_service'

class AcademicYearsTest < Minitest::Test
  FakeStudyGroup = Struct.new(:id, :deleted_at, keyword_init: true)

  class FakeAcademicYearRecord
    attr_accessor :id, :year, :is_active, :study_groups

    def initialize(id:, year:, is_active:, study_groups: [])
      @id = id
      @year = year
      @is_active = is_active
      @study_groups = study_groups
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

    def any?
      @records.any?
    end

    def first
      @records.first
    end

    def update(attrs)
      @records.each { |record| record.update(attrs) }
    end
  end

  class FakeAcademicYearModel
    attr_reader :records

    def initialize(records = [], raise_unique_on_create: false)
      @records = records
      @raise_unique_on_create = raise_unique_on_create
      @next_id = (records.map(&:id).max || 0) + 1
    end

    def normalize_label(value)
      AcademicYear.normalize_label(value)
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

    def create(attrs)
      raise Sequel::UniqueConstraintViolation, 'duplicate year' if @raise_unique_on_create

      record = FakeAcademicYearRecord.new(
        id: @next_id,
        year: attrs.fetch(:year),
        is_active: attrs.fetch(:is_active)
      )
      @next_id += 1
      @records << record
      record
    end
  end

  class FakeDB
    attr_reader :transactions

    def initialize
      @transactions = 0
    end

    def transaction
      @transactions += 1
      yield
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
    model = FakeAcademicYearModel.new

    missing = AcademicYears::CreateService.call(attributes: {}, model: model)
    assert missing.failure?
    assert_equal 422, missing.status
    assert_equal ['year_required'], missing.errors

    invalid = AcademicYears::CreateService.call(attributes: { 'year' => '2026/2026' }, model: model)
    assert invalid.failure?
    assert_equal 422, invalid.status
    assert_equal ['invalid_academic_year'], invalid.errors
  end

  def test_create_service_creates_inactive_year_and_rejects_duplicates
    existing = FakeAcademicYearRecord.new(id: 1, year: '2026/2027', is_active: true)
    model = FakeAcademicYearModel.new([existing])

    dup = AcademicYears::CreateService.call(attributes: { 'year' => '2026/2027' }, model: model)
    assert dup.failure?
    assert_equal 409, dup.status
    assert_equal ['academic_year_exists'], dup.errors

    race_model = FakeAcademicYearModel.new([], raise_unique_on_create: true)
    race = AcademicYears::CreateService.call(attributes: { 'year' => '2027/2028' }, model: race_model)
    assert race.failure?
    assert_equal 409, race.status
    assert_equal ['academic_year_exists'], race.errors

    created = AcademicYears::CreateService.call(
      attributes: { 'year' => ' 2027/2028 ', 'is_active' => true },
      model: model
    )
    assert created.success?
    assert_equal 201, created.status
    assert_equal({ id: 2, year: '2027/2028', is_active: false, study_groups: 0 }, created.data)
  end

  def test_activate_service_toggles_active_year_in_single_transaction
    first = FakeAcademicYearRecord.new(id: 1, year: '2025/2026', is_active: true)
    second = FakeAcademicYearRecord.new(id: 2, year: '2026/2027', is_active: false)
    model = FakeAcademicYearModel.new([first, second])
    db = FakeDB.new

    missing = AcademicYears::ActivateService.call(id: 99, model: model, db: db)
    assert missing.failure?
    assert_equal 404, missing.status
    assert_equal ['academic_year_not_found'], missing.errors

    result = AcademicYears::ActivateService.call(id: 2, model: model, db: db)
    assert result.success?
    assert_equal 200, result.status
    assert_equal 2, db.transactions
    refute first.is_active
    assert second.is_active
    assert_equal({ id: 2, year: '2026/2027', is_active: true, study_groups: 0 }, result.data)
  end
end
