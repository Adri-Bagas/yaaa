# A student's request to be excused or marked sick for one or more days
class RequestAttendance < Sequel::Model
  many_to_one :student
end
