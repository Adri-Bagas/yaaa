# A building or campus that holds rooms
class Venue < Sequel::Model
  one_to_many :rooms
end
