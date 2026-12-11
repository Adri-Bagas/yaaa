# Routes for wali kelas: groups, recap, CSV export and the day grid.
class HomeroomRoutes < Roda
  plugin :json
  plugin :json_parser, content_type_regexp: /\Aapplication\/json\b/i
  plugin :indifferent_params
  plugin :halt

  route do |r|
    r.on 'groups' do
      r.on Integer do |id|
        params = r.params.merge(id: id)

        r.get('recap.csv') { HomeroomController.new(r, response, params).recap_csv }
        r.get('recap') { HomeroomController.new(r, response, params).recap }
        r.get('days', String) do |date|
          HomeroomController.new(r, response, params.merge(date: date)).day
        end
      end

      # GET /api/homeroom/groups
      r.get(true) { HomeroomController.new(r, response, r.params).groups }
    end
  end
end
