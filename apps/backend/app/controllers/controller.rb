require 'date'

# Base controller class
class Controller
  STATUS_FOR = { invalid: 422, forbidden: 403, not_found: 404, conflict: 409 }.freeze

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
    response['content-type'] = 'application/json'
    data.is_a?(String) ? data : data.to_json
  end

  def halt_error(status, message)
    response.status = status
    response['content-type'] = 'application/json'
    { error: message }.to_json
  end

  # What the logged-in user may see; built once per request
  def scope
    @scope ||= AccessScope.for(params[:user_id])
  end

  # Renders a ServiceResult: the block turns its value into JSON, failures map to their HTTP status
  def render_result(result, status: 200)
    return halt_error(STATUS_FOR.fetch(result.code, 422), result.errors) unless result.success?

    json_response(block_given? ? yield(result.value) : result.value, status: status)
  end

  # Query-string date, or `fallback` when it is missing or malformed
  def date_param(name, fallback = nil)
    value = request.params[name].to_s
    value.empty? ? fallback : Date.iso8601(value)
  rescue Date::Error
    fallback
  end

  def hhmm(time) = time&.strftime('%H:%M')
end
