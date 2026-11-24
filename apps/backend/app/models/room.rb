# Room model
class Room < Sequel::Model
  many_to_one :venue
end
