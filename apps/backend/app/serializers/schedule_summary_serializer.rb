require "blueprinter"

# JSON shape for a lesson on the weekly schedule with the student's tally.
class ScheduleSummarySerializer < Blueprinter::Base
  field :id do |item|
    item[:schedule].id
  end

  field :subject do |item|
    item[:schedule].subject.name
  end

  field :room do |item|
    item[:schedule].room.name
  end

  field :teacher do |item|
    item[:schedule].teacher&.name
  end

  field :day_of_week do |item|
    item[:schedule].day_of_week % 7
  end

  field :start_time do |item|
    item[:schedule].start_time.strftime("%H:%M")
  end

  field :end_time do |item|
    item[:schedule].end_time.strftime("%H:%M")
  end

  field :meetings do |item|
    item[:stats].meetings
  end

  field :attended do |item|
    item[:stats].attended
  end

  field :percent do |item|
    item[:stats].percent
  end

  field :last_attended_at do |item|
    item[:stats].last_attended_at
  end
end
