require 'blueprinter'

module Admin
  # Serializer for Student records in GET /api/admin/students.
  class StudentSerializer < Blueprinter::Base
    identifier :id

    fields :name, :cohort_year, :user_id

    field :nis do |student|
      student.local_student_id
    end

    field :nisn do |student|
      student.national_student_id
    end

    field :email do |student|
      student.user&.email
    end

    field :study_group do |student, options|
      group = if options.key?(:active_groups_by_student_id)
                options[:active_groups_by_student_id][student.id]
              elsif student.respond_to?(:active_study_group)
                student.active_study_group
              end
      group&.name
    end

    field :study_group_id do |student, options|
      group = if options.key?(:active_groups_by_student_id)
                options[:active_groups_by_student_id][student.id]
              elsif student.respond_to?(:active_study_group)
                student.active_study_group
              end
      group&.id
    end
  end
end
