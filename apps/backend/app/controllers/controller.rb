# Base controller class
class Controller
  attr_reader :request, :response, :params

  def initialize(request, response, params = {})
    @request = request
    @response = response
    @params = params
  end

  protected

  def parse_json
    JSON.parse(request.body.read)
  rescue StandardError
    {}
  end

  def json_response(data, status: 200)
    response.status = status
    data.is_a?(String) ? data : data.to_json
  end

  def halt_error(status, message)
    response.status = status
    { error: message }.to_json
  end
end
