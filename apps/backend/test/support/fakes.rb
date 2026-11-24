# In-memory stand-ins for the Sequel models the services touch, so service tests run without a database
# (CI runs each test file with plain `ruby`, no gems).
require 'date'

module Sequel
  class Error < StandardError; end
  class UniqueConstraintViolation < Error; end
end

module DB
  def self.transaction = yield
end

# A record: hash-backed attributes with `update`
class FakeRecord
  def initialize(attrs) = @attrs = attrs
  def [](key) = @attrs[key]
  def to_h = @attrs

  def update(changes)
    @attrs.merge!(changes)
    self
  end

  def method_missing(name, *args)
    return @attrs[name] if @attrs.key?(name) && args.empty?

    super
  end

  def respond_to_missing?(name, include_private = false) = @attrs.key?(name) || super
end

class FakeSchedule < FakeRecord
  def on?(date) = self[:day_of_week] % 7 == date.wday
  def active_student_ids = self[:students]
end

class Schedule
  class << self
    attr_accessor :rows

    def find_live(id) = rows.find { |s| s.id == id }
    def for_group(group_id) = rows.select { |s| s.study_group_id == group_id }
  end
end

class Attendance
  class << self
    attr_accessor :rows

    def reset! = self.rows = []

    def locked(student_id:, schedule_id:, date:)
      rows.find { |a| a.student_id == student_id && a.schedule_id == schedule_id && a.attendance_date == date }
    end

    def for_student(student_id:, schedule_ids:, dates:)
      rows.select { |a| a.student_id == student_id && schedule_ids.include?(a.schedule_id) && dates.include?(a.attendance_date) }
    end

    def create(attrs)
      row = FakeRecord.new({ id: rows.size + 1 }.merge(attrs))
      rows << row
      row
    end

    # Attendance.dataset.insert_conflict.insert(...) skips rows that already exist
    def dataset = self
    def insert_conflict = self

    def insert(attrs)
      return nil if locked(student_id: attrs[:student_id], schedule_id: attrs[:schedule_id], date: attrs[:attendance_date])

      create(attrs).id
    end
  end
end

class AttendanceCorrection
  class << self
    attr_accessor :rows

    def reset! = self.rows = []

    def create(attrs)
      row = FakeRecord.new({ id: rows.size + 1 }.merge(attrs))
      rows << row
      row
    end
  end
end

class FakeRequest < FakeRecord
  def dates = (self[:start_date]..(self[:end_date] || self[:start_date])).to_a
end

class RequestAttendance
  class << self
    attr_accessor :rows

    def locked(id) = rows.find { |r| r.id == id }
  end
end

class StudentEnrollment
  class << self
    attr_accessor :groups # student_id => study_group_id

    def active_group_id(student_id) = groups[student_id]
  end
end

require_relative '../../app/services/service_result'
require_relative '../../app/services/access_scope'
