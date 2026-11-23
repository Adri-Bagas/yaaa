# A student's place in a study group for one academic year
class StudentEnrollment < Sequel::Model
  many_to_one :student
  many_to_one :study_group
end
