require "json"

# Base class controller
class Controller
  include ::Modules::Authenticable

  attr_reader :request, :response, :params

  def initialize(request, response, params = {})
    @request = request
    @response = response
    @params = params
  end

  protected

  def parse_json
    @parsed_json ||= begin
      request.body.rewind if request.body.respond_to?(:rewind)
      raw = request.body.read
      raw.empty? ? {} : JSON.parse(raw)
    end
  rescue JSON::ParserError
    halt_error(400, "invalid_json")
  end

  def parse_json_object
    data = parse_json
    halt_error(400, "invalid_json_body") unless data.is_a?(Hash)
    data
  end

  def json_response(data, status: 200)
    response.status = status
    response["Content-Type"] = "application/json"
    data.is_a?(String) ? data : data.to_json
  end

  def halt_error(status, message)
    response["Content-Type"] = "application/json"
    request.halt(status, { error: message }.to_json)
  end

  def render_service(result)
    if result.success?
      json_response(result.data, status: result.status)
    else
      json_response({ errors: result.errors }, status: result.status)
    end
  end
end