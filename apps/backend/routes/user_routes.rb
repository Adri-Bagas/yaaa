# Routes for user-related operations
class UserRoutes < Roda
  plugin :json

  route do |r|
    # GET /api/users/me
    r.get 'me' do
      UserController.new(r, response, id: env['yaaa.user_id']).me
    end

    # GET /api/users
    r.get do
      UserController.new(r, response).index
    end

    # POST /api/users
    r.post do
      UserController.new(r, response).create
    end

    # GET /api/users/:id
    r.get Integer do |id|
      UserController.new(r, response, id: id).show
    end
  end
end
