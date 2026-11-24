# Outcome of a service call. `code` tells the controller which HTTP status to answer with:
# :invalid (422), :forbidden (403), :not_found (404), :conflict (409).
ServiceResult = Struct.new(:success?, :value, :errors, :code, keyword_init: true) do
  def self.ok(value = nil) = new(success?: true, value: value)
  def self.fail(code, message) = new(success?: false, code: code, errors: [message])
end
