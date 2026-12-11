require 'blueprinter'

# One group in the wali's group picker.
class HomeroomGroupSerializer < Blueprinter::Base
  identifier :id

  fields :name, :grade_level

  field :academic_year do |group|
    group.academic_year&.year
  end

  field :students do |group, options|
    options[:counts].fetch(group.id, 0)
  end
end
