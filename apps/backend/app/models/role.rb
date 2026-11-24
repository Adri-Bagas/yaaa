# A named role (admin, teacher, student) granted through user_roles
class Role < Sequel::Model
  many_to_many :users, join_table: :user_roles

  def self.named(name)
    first(name: name) || create(name: name)
  end
end
