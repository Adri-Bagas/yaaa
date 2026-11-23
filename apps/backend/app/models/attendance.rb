# One student's attendance at one schedule on one date
class Attendance < Sequel::Model
  many_to_one :student
  many_to_one :schedule
end
