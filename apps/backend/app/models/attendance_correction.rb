# One status change made by a teacher; the table is append-only (see its migration)
class AttendanceCorrection < Sequel::Model
  many_to_one :attendance
  many_to_one :corrector, class: :User, key: :corrected_by

  def before_update
    raise Sequel::Error, 'attendance corrections are append-only'
  end

  def before_destroy
    raise Sequel::Error, 'attendance corrections are append-only'
  end
end
