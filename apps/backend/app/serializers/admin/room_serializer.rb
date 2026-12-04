require 'blueprinter'

module Admin
  class RoomSerializer < Blueprinter::Base
    identifier :id
    fields :name, :radius
    field(:latitude) { |room| room[:latitude] }
    field(:longitude) { |room| room[:longitude] }
    field :venue do |room|
      room.venue&.name
    end
  end
end
