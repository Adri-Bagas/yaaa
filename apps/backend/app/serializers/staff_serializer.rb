require 'blueprinter'

# Serializer for Staff (TU) profiles in GET /api/admin/staffs.
class StaffSerializer < Blueprinter::Base
  identifier :id

  fields :name, :employee_number

  field :email do |staff|
    staff.user&.email
  end
end
