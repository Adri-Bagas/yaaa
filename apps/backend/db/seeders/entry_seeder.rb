require_relative 'base_seeder'
require_relative 'role_seeder'
require_relative 'user_seeder'
require_relative 'school_seeder'

# Runs every seeder in a deterministic order.
class EntrySeeder < BaseSeeder
  SEEDERS = [RoleSeeder, UserSeeder, SchoolSeeder].freeze

  def seed
    SEEDERS.each(&:run)
  end
end
