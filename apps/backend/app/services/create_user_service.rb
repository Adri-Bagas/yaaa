# Service for creating a user
class CreateUserService
  # Simple Result DTO
  Result = Struct.new(:success?, :user, :errors, keyword_init: true)

  def self.call(params)
    new(params).call
  end

  def initialize(params)
    @params = params
    @errors = []
  end

  def call
    return Result.new(success?: false, errors: ['Invalid params']) if @params.empty?

    # Wrap in DB transaction if multiple write operations are involved
    user = DB.transaction do
      created_user = User.create(
        name: @params['name'],
        email: @params['email'],
        password: @params['password']
      )
      # Trigger welcome email, analytics, etc.
      created_user
    end

    Result.new(success?: true, user: user)
  rescue Sequel::ValidationFailed => e
    Result.new(success?: false, errors: e.model.errors.full_messages)
  end
end
