require "blueprinter"

# Serializer for User model
class UserSerializer < Blueprinter::Base
  identifier :id

  fields :name, :email, :is_active

  field :roles do |user|
    user.roles.map(&:name)
  end

  field :last_login_at do |user|
    user.last_login_at&.iso8601
  end

  field :created_at do |user|
    user.created_at&.iso8601
  end
end
