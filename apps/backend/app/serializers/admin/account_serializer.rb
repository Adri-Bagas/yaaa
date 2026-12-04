require 'blueprinter'

module Admin
  # Serializer for User accounts in /api/admin/accounts endpoints.
  class AccountSerializer < Blueprinter::Base
    identifier :id

    fields :name, :email

    field :is_active do |user|
      !!user.is_active
    end

    field :roles do |user|
      Array(user.roles).map(&:name)
    end

    field :last_login_at do |user|
      user.last_login_at&.iso8601
    end
  end
end
