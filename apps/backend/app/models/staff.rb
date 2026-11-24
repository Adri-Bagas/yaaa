# Administrative staff (TU). A staffs row grants admin access.
class Staff < Sequel::Model(:staffs)
  many_to_one :user
end
