require 'blueprinter'

module Admin
  # Serializer for active students inside GET /api/admin/study-groups/:id/students.
  class GroupStudentSerializer < Blueprinter::Base
    field :enrollment_id do |enrollment|
      enrollment.id
    end

    field :id do |enrollment|
      enrollment.student.id
    end

    field :name do |enrollment|
      enrollment.student.name
    end

    field :nis do |enrollment|
      enrollment.student.local_student_id
    end
  end
end
