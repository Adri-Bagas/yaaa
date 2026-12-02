class UserSeeder < BaseSeeder
  USERS = [
    {
      name: 'Admin User',
      email: 'admin@example.com',
      password: 'password123',
      is_active: true
    },
    {
      name: 'Test User',
      email: 'user@example.com',
      password: 'password123',
      is_active: true
    }
  ].freeze

  def seed
    now = Time.now.utc

    USERS.each do |attrs|
      next if User.where(email: attrs[:email]).any?

      user = User.new(
        name: attrs[:name],
        email: attrs[:email],
        is_active: attrs[:is_active],
        email_verified_at: now
      )
      user.password = attrs[:password]
      user.save

      log "Created #{user.email}"
    end

    admin      = User.where(email: 'admin@example.com').first
    admin_role = Role.where(name: 'admin').first

    if admin && admin_role
      UserRole.find_or_create(user_id: admin.id, role_id: admin_role.id)
      log "Ensured admin role for #{admin.email}"
    end
  end
end