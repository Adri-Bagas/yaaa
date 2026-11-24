require 'bcrypt'

# User model
class User < Sequel::Model
  one_to_one :student
  one_to_one :teacher
  one_to_one :staff, class: :Staff
  many_to_many :roles, join_table: :user_roles

  def password
    @password ||= BCrypt::Password.new(password_hash)
  end

  def password=(new_password)
    @password = BCrypt::Password.create(new_password)
    self.password_hash = @password
  end

  def validate
    super
    errors.add(:email, 'cannot be empty') if !email || email.empty?
  end

  def authenticate(plain)
    password == plain
  end
end
