require 'blueprinter'

module Admin
  # Serializer for AcademicYear records in admin endpoints.
  class AcademicYearSerializer < Blueprinter::Base
    identifier :id

    fields :year

    field :is_active do |academic_year|
      !!academic_year.is_active
    end

    field :study_groups do |academic_year, options|
      counts = options[:study_group_counts]
      if counts
        counts.fetch(academic_year.id, 0)
      elsif academic_year.respond_to?(:study_groups_dataset)
        academic_year.study_groups_dataset.where(deleted_at: nil).count
      else
        Array(academic_year.study_groups).count do |group|
          !group.respond_to?(:deleted_at) || group.deleted_at.nil?
        end
      end
    end
  end
end
