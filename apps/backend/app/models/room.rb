class Room < Sequel::Model
  plugin :timestamps

  many_to_one :venue
  one_to_many :schedules

  dataset_module do
    def active
      where(deleted_at: nil)
    end
  end

  # Keep the Redis geo index in step with normal model writes. The cache is
  # best-effort: a Redis outage must never block an admin save.
  def after_save
    super
    Helpers::RoomGeoCache.upsert(self) if defined?(REDIS)
  rescue StandardError => e
    warn "[room-geo] upsert failed: #{e.class}: #{e.message}"
  end

  def after_destroy
    super
    Helpers::RoomGeoCache.remove(id) if defined?(REDIS)
  rescue StandardError => e
    warn "[room-geo] remove failed: #{e.class}: #{e.message}"
  end
end
