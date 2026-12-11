require 'blueprinter'

class SubjectSerializer < Blueprinter::Base
  identifier :id
  fields :name, :grade_level
end
