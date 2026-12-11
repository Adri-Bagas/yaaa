require 'blueprinter'

# JSON shape for one lesson on a teacher screen, with live attendance counts.
class TeacherLessonSerializer < Blueprinter::Base
  field :id do |item|
    item[:schedule].id
  end

  field :subject do |item|
    item[:schedule].subject&.name
  end

  field :study_group do |item|
    item[:schedule].study_group&.name
  end

  field :study_group_id do |item|
    item[:schedule].study_group_id
  end

  field :room do |item|
    item[:schedule].room&.name
  end

  field :teacher do |item|
    item[:schedule].teacher&.name
  end

  field :day_of_week do |item|
    item[:schedule].day_of_week % 7
  end

  field :start_time do |item|
    item[:schedule].start_time.strftime('%H:%M')
  end

  field :end_time do |item|
    item[:schedule].end_time.strftime('%H:%M')
  end

  field :period do |item|
    item[:period]
  end

  field :date do |item|
    item[:date].iso8601
  end

  field :window do |item|
    item[:schedule].window_state(item[:date], item[:now])
  end

  field :counts do |item|
    item[:counts]
  end
end
