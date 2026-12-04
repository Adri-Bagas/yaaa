require 'blueprinter'

module Admin
  # Serializer for StudyGroup records in admin endpoints.
  class StudyGroupSerializer < Blueprinter::Base
    identifier :id

    fields :name, :grade_level, :academic_year_id, :homeroom_teacher_id

    field :homeroom_teacher do |group|
      group.homeroom_teacher&.name
    end

    field :students do |group, options|
      if options.key?(:student_counts)
        options[:student_counts].fetch(group.id, 0)
      elsif group.respond_to?(:student_enrollments_dataset)
        group.student_enrollments_dataset.where(status: 'active', deleted_at: nil).count
      else
        Array(group.student_enrollments).count do |enrollment|
          enrollment.status == 'active' && enrollment.deleted_at.nil?
        end
      end
    end
  end
end
