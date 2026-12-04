require 'blueprinter'

module Admin
  # Serializer for Teacher records in GET /api/admin/teachers.
  class TeacherSerializer < Blueprinter::Base
    identifier :id

    fields :name, :employee_number, :user_id

    field :email do |teacher|
      teacher.user&.email || teacher.work_email
    end

    field :lessons do |teacher, options|
      if options.key?(:lesson_counts)
        options[:lesson_counts].fetch(teacher.id, 0)
      elsif teacher.respond_to?(:schedules_dataset)
        teacher.schedules_dataset.where(deleted_at: nil).count
      else
        Array(teacher.schedules).count do |schedule|
          !schedule.respond_to?(:deleted_at) || schedule.deleted_at.nil?
        end
      end
    end

    field :homeroom_of do |teacher, options|
      if options.key?(:homeroom_names_by_teacher_id)
        options[:homeroom_names_by_teacher_id].fetch(teacher.id, [])
      elsif teacher.respond_to?(:homeroom_groups_dataset)
        teacher.homeroom_groups_dataset.where(deleted_at: nil).order(:name).select_map(:name)
      else
        Array(teacher.homeroom_groups)
          .select { |group| !group.respond_to?(:deleted_at) || group.deleted_at.nil? }
          .map(&:name)
          .sort
      end
    end
  end
end
