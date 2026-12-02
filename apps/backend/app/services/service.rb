class Service
  Result = Struct.new(:success?, :data, :errors, :status, keyword_init: true) do
    def failure?
      !success?
    end
  end

  def self.call(*args, **kwargs, &block)
    new(*args, **kwargs, &block).call
  end

  def call
    perform
  rescue Sequel::ValidationFailed => e
    failure(e.model ? e.model.errors.full_messages : e.message, status: 422)
  end

  private

  def perform
    raise NotImplementedError, "#{self.class} must implement #perform"
  end

  def success(data = nil, status: 200)
    Result.new(success?: true, data: data, status: status, errors: [])
  end

  def failure(errors, status: 500)
    Result.new(success?: false, data: nil, status: status, errors: Array(errors))
  end
end
