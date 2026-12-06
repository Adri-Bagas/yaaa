# Routes for user-related operations
class UserRoutes < Roda
  plugin :json
  plugin :halt
  plugin :all_verbs

  route do |r|
    # /api/users/me
    r.on "me" do
      r.get { UserController.new(r, response).me }
      r.patch { UserController.new(r, response).update_me }
      r.put { UserController.new(r, response).update_me }
    end

    # PATCH /api/users/:id/password
    r.patch Integer, "password" do |id|
      UserController.new(r, response, id: id).change_password
    end

    # GET /api/users/:id, PATCH /api/users/:id, DELETE /api/users/:id
    r.get Integer do |id|
      UserController.new(r, response, id: id).show
    end

    r.patch Integer do |id|
      UserController.new(r, response, id: id).update
    end

    r.put Integer do |id|
      UserController.new(r, response, id: id).update
    end

    r.delete Integer do |id|
      UserController.new(r, response, id: id).destroy
    end

    # GET /api/users & POST /api/users
    r.is do
      r.get { UserController.new(r, response).index }
      r.post { UserController.new(r, response).create }
    end
  end
end
