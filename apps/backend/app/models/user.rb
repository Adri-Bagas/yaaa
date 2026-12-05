class User < Sequel::Model
  plugin :timestamps

  SEARCH_COLUMNS = %i[name email].freeze

  one_to_one :device, class: :Device, conditions: { deleted_at: nil }
  one_to_one :student
  one_to_one :teacher
  one_to_one :staff
  many_to_many :roles, join_table: :user_roles
  one_to_many :user_roles

  dataset_module do
    def active
      where(is_active: true, deleted_at: nil)
    end
  end

  def validate
    super
    errors.add(:email, 'cannot be empty') if email.nil? || email.empty?
    errors.add(:password, 'cannot be empty') if new? && (@raw_password.nil? || @raw_password.empty?)
  end

  def password
    return nil if password_hash.nil?

    @password ||= BCrypt::Password.new(password_hash)
  end

  def password=(new_password)
    @raw_password = new_password
    return if new_password.nil? || new_password.empty?

    @password = BCrypt::Password.create(new_password)
    self.password_hash = @password
  end

  def check_password(plain)
    return false if password.nil?

    password == plain
  end

  def role_names
    roles.map(&:name)
  end

  def has_role?(*names)
    target = names.flatten.map { |n| n.to_s.downcase.strip }
    roles_dataset.where(name: target).any?
  end
end