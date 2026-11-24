# Routes for user-related operations
class UserRoutes < Roda
  plugin :json

  route do |r|
    # GET /api/users/me
    r.get 'me' do
      UserController.new(r, response, user_id: env['yaaa.user_id']).me
    end

    # GET /api/users/:id
    r.get Integer do |id|
      UserController.new(r, response, user_id: env['yaaa.user_id'], id: id).show
    end

    # GET /api/users
    r.get true do
      UserController.new(r, response, user_id: env['yaaa.user_id']).index
    end

    # POST /api/users
    r.post true do
      UserController.new(r, response, user_id: env['yaaa.user_id']).create
    end
  end
end
