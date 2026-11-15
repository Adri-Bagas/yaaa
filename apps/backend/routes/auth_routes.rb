class AuthRoutes < Roda
  plugin :json
  plugin :halt

  route do |r|
    # POST /api/auth/login
    r.post 'login' do
      AuthController.new(r, response).login
    end
  end
end
