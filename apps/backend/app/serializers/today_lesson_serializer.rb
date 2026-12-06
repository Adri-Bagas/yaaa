require "blueprinter"

# JSON shape for one lesson on the student's today screen.
class TodayLessonSerializer < Blueprinter::Base
  field :id do |item|
    item[:schedule].id
  end

  field :subject do |item|
    item[:schedule].subject.name
  end

  field :room do |item|
    item[:schedule].room.name
  end

  field :needs_location do |item|
    item[:needs_location]
  end

  field :start_time do |item|
    item[:schedule].start_time.strftime("%H:%M")
  end

  field :end_time do |item|
    item[:schedule].end_time.strftime("%H:%M")
  end

  field :window do |item|
    item[:window].state.to_s
  end

  field :attendance do |item|
    item[:attendance] && AttendanceSerializer.render_as_hash(item[:attendance])
  end
end
