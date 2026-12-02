class BaseSeeder
  def self.run
    puts "Seeding #{name}..."
    new.seed
  end

  def seed
    raise NotImplementedError, "#{self.class} must implement #seed"
  end

  protected

  def log(message)
    puts "  -> #{message}"
  end
end