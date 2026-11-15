require 'blueprinter'

# Serializer for User model
class UserSerializer < Blueprinter::Base
  identifier :id

  fields :name, :email

  field :created_at do |user|
    user.created_at&.iso8601
  end
end
