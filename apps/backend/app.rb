require 'roda'

class App < Roda
  plugin :json
  plugin :all_verbs
  plugin :halt

  route do |r|
    r.on 'api' do
      # Health check
      r.get 'health' do
        { status: 'healthy', timestamp: Time.now.to_i }
      end

      # Public routes scope
      r.on 'auth' do
        r.run AuthRoutes.freeze.app
      end

      # Protected routes scope (wrapped with Authenticate middleware)
      r.on 'users' do
        r.run Rack::Builder.new {
          use Authenticate
          run UserRoutes.freeze.app
        }
      end
    end
  end
end
