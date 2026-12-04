require 'blueprinter'

module Admin
  class ScheduleSerializer < Blueprinter::Base
    identifier :id
    fields :study_group_id, :subject_id, :teacher_id, :room_id, :day_of_week

    %i[study_group subject teacher room].each do |name|
      field name do |schedule|
        schedule.public_send(name)&.name
      end
    end

    %i[start_time end_time].each do |name|
      field name do |schedule|
        schedule.public_send(name).strftime('%H:%M')
      end
    end
  end
end
