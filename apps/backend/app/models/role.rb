class Role < Sequel::Model
  plugin :timestamps
  many_to_many :users, join_table: :user_roles
  one_to_many :user_roles

  def before_validation
    self.name = name.to_s.downcase.strip if name
    super
  end

  def validate
    super
    errors.add(:name, "cannot be empty") if name.nil? || name.empty?
  end
end
