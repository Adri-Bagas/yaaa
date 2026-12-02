class RoleController < Controller
  # GET /roles
  def index
    authenticate!

    roles = Role.order(:name).map do |r|
      item = { id: r.id, name: r.name }
      item[:description] = r.description if r.respond_to?(:description)
      item
    end

    json_response({ roles: roles }, status: 200)
  end

  # POST /roles
  def create
    authorize!('admin')
    body = parse_json

    result = Roles::CreateService.call(
      name:        body['name'],
      description: body['description']
    )
    render_service(result)
  end

  # DELETE /roles/:id
  def destroy(id)
    authorize!('admin')

    role = Role[id]
    return halt_error(404, 'role_not_found') unless role

    DB.transaction do
      UserRole.where(role_id: role.id).delete
      role.destroy
    end

    json_response({ status: 'deleted', id: role.id }, status: 200)
  end

  # POST /roles/assign
  def assign
    authorize!('admin')
    body = parse_json

    result = Roles::AssignService.call(
      user_id:   body['user_id'],
      role_name: body['role']
    )
    render_service(result)
  end

  # DELETE /roles/revoke
  def revoke
    authorize!('admin')
    body = parse_json

    result = Roles::RevokeService.call(
      user_id:   body['user_id'],
      role_name: body['role']
    )
    render_service(result)
  end
end