require 'blueprinter'

module Admin
  class SubjectSerializer < Blueprinter::Base
    identifier :id
    fields :name, :grade_level
  end
end
