require "json"
require "digest"

# Base class controller
class Controller
  include Modules::Authenticable

  attr_reader :request, :response, :params

  def initialize(request, response, params = {})
    @request = request
    @response = response
    @params = params
  end

  protected

  def parse_json
    @parsed_json ||= begin
      raw = raw_body
      raw.empty? ? {} : JSON.parse(raw)
    end
  rescue JSON::ParserError
    halt_error(400, "invalid_json")
  end

  # Reads the body once and keeps the exact bytes so a signed JSON request can
  # be hashed without reparsing or normalising it.
  def raw_body
    @raw_body ||= begin
      request.body.rewind if request.body.respond_to?(:rewind)
      request.body.read.to_s
    end
  end

  def parse_json_object
    data = parse_json
    halt_error(400, "invalid_json_body") unless data.is_a?(Hash)
    data
  end

  # Rejects the request unless the device-signed headers match the action and
  # the content digest supplied by the endpoint.
  def verify_signed_request!(action:, content_digest:)
    authenticate!

    failure = Helpers::RequestSignature.verify(
      device: current_device,
      action: action,
      timestamp: request.env["HTTP_X_DEVICE_TIMESTAMP"],
      nonce: request.env["HTTP_X_DEVICE_NONCE"],
      signature: request.env["HTTP_X_DEVICE_SIGNATURE"],
      content_digest: content_digest
    )
    halt_error(failure.status, failure.code) if failure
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
      return no_content if result.status == 204

      json_response(result.data, status: result.status)
    else
      json_response({ errors: result.errors }, status: result.status)
    end
  end

  def no_content
    response.status = 204
    ''
  end
end
