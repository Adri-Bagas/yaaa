# Routes for wali kelas recaps
class HomeroomRoutes < Roda
  plugin :json

  route do |r|
    user_id = env['yaaa.user_id']

    r.on 'groups' do
      r.on Integer do |id|
        controller = HomeroomController.new(r, response, user_id: user_id, id: id)

        r.get('recap.csv') { controller.recap_csv }                 # GET /api/homeroom/groups/:id/recap.csv
        r.get('recap') { controller.recap }                         # GET /api/homeroom/groups/:id/recap
        r.get('days', String) { |date| HomeroomController.new(r, response, user_id: user_id, id: id, date: date).day }
      end

      # GET /api/homeroom/groups
      r.get(true) { HomeroomController.new(r, response, user_id: user_id).groups }
    end
  end
end
