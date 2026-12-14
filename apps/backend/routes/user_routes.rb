# Routes for the signed-in user's own profile.
#
# The generic user CRUD service is kept in app/services/users, but it is not
# routed: accounts are managed through /api/admin/accounts. This keeps a
# student's JWT from reaching a school-wide user listing.
class UserRoutes < Roda
  plugin :json
  plugin :halt
  plugin :all_verbs

  route do |r|
    # /api/users/me
    r.on 'me' do
      r.get { UserController.new(r, response).me }
      r.patch { UserController.new(r, response).update_me }
      r.put { UserController.new(r, response).update_me }
    end

    # PATCH /api/users/:id/password
    r.patch Integer, 'password' do |id|
      UserController.new(r, response, id: id).change_password
    end
  end
end
