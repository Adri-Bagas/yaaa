require 'blueprinter'

# Serializer for GET /api/users/me, including role-derived profile data.
class MeSerializer < Blueprinter::Base
  identifier :id

  fields :name, :email, :is_active

  field :roles do |_user, options|
    options[:access_scope]&.roles || []
  end

  field :last_login_at do |user|
    user.last_login_at&.iso8601
  end

  field :created_at do |user|
    user.created_at&.iso8601
  end

  field :student do |_user, options|
    scope = options[:access_scope]
    student = scope&.student
    next nil unless student

    {
      local_student_id: student.local_student_id,
      national_student_id: student.national_student_id,
      study_group: scope.current_study_group&.name
    }
  end

  field :teacher do |_user, options|
    scope = options[:access_scope]
    teacher = scope&.teacher
    next nil unless teacher

    {
      employee_number: teacher.employee_number,
      homeroom_groups: scope.homeroom_groups.map { |group| { id: group.id, name: group.name } }
    }
  end
end
