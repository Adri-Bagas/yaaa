class RoleSeeder < BaseSeeder
  ROLES = %w[admin teacher student staff].freeze

  def seed
    ROLES.each do |name|
      Role.find_or_create(name: name)
      log "Ensured role #{name}"
    end
  end
end
