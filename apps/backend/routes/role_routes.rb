# Role management is not mounted in app.rb. Account creation assigns the role
# through /api/admin/accounts; this route class stays for the roles service and
# a future role-management screen.
class RoleRoutes < Roda
  plugin :json
  plugin :halt
  plugin :all_verbs

  route do |r|
    controller = RoleController.new(r, response, r.params)

    # POST /api/roles/assign
    r.post 'assign' do
      controller.assign
    end

    # DELETE /api/roles/revoke
    r.delete 'revoke' do
      controller.revoke
    end

    # DELETE /api/roles/:id
    r.delete Integer do |id|
      controller.destroy(id)
    end

    # GET /api/roles & POST /api/roles
    r.is do
      r.get { controller.index }
      r.post { controller.create }
    end
  end
end