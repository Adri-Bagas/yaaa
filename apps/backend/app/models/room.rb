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
  # best-effort: a Redis outage must never block an admin save. It runs after
  # commit so a rolled-back room never reaches the cache.
  def after_save
    super
    return unless defined?(REDIS)

    DB.after_commit do
      Helpers::RoomGeoCache.upsert(self)
    rescue StandardError => e
      warn "[room-geo] upsert failed: #{e.class}: #{e.message}"
    end
  end

  def after_destroy
    super
    return unless defined?(REDIS)

    DB.after_commit do
      Helpers::RoomGeoCache.remove(id)
    rescue StandardError => e
      warn "[room-geo] remove failed: #{e.class}: #{e.message}"
    end
  end

  # The stored point is a "(longitude,latitude)" string. Parsing it here keeps
  # the serializer independent of any SQL projection.
  def coordinates
    @coordinates ||= Helpers::RoomGeoCache.parse_point(location)
  end

  def longitude
    coordinates[0]
  end

  def latitude
    coordinates[1]
  end
end
