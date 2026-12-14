class InternalCommsRoutes < Roda
  plugin :json
  plugin :halt

  route do |r|
    r.get 'snapshot' do
      InternalCommsController.new(r, response).snapshot
    end
  end
end
