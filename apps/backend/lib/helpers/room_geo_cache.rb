require 'json'

module Helpers
  # Redis-backed room location cache. Metadata lives in a normal string key;
  # points live in one Redis GEO set so a radius search is a single command.
  #
  # Cache-aside: a miss reads the room from Postgres and fills Redis. The
  # Room model hooks write through on normal create/update/delete. A TTL is
  # only a safety net for writes that bypass the model; set ROOM_GEO_TTL=0 to
  # disable expiry.
  class RoomGeoCache
    # TECH DEBT(configs): cache keys, TTL, radius and accuracy limits are
    # hardcoded; the configs table should own the tunable values.
    GEO_KEY = 'yaaa:geo:rooms'.freeze
    META_KEY_PREFIX = 'yaaa:room:'.freeze
    DEFAULT_TTL = 86_400
    DEFAULT_RADIUS = 50.0
    MAX_ACCURACY_METERS = 100.0

    Meta = Struct.new(:room_id, :radius, :latitude, :longitude, :has_location, keyword_init: true) do
      def has_location?
        has_location == true
      end
    end

    class << self
      def warm! = new.warm!
      def fetch(room_id) = new.fetch(room_id)
      def upsert(room) = new.upsert(room)
      def remove(room_id) = new.remove(room_id)

      def inside?(room_id:, latitude:, longitude:, accuracy:)
        new.inside?(room_id: room_id, latitude: latitude, longitude: longitude, accuracy: accuracy)
      end

      def parse_point(value)
        return [nil, nil] if value.nil?

        if value.is_a?(String)
          match = value.match(/\A\(\s*([-+]?\d+(?:\.\d+)?)\s*,\s*([-+]?\d+(?:\.\d+)?)\s*\)\z/)
          return [match[1].to_f, match[2].to_f] if match

          return [nil, nil]
        end

        if value.respond_to?(:x) && value.respond_to?(:y)
          return [value.x.to_f, value.y.to_f]
        end

        if value.respond_to?(:longitude) && value.respond_to?(:latitude)
          return [value.longitude.to_f, value.latitude.to_f]
        end

        if value.is_a?(Array) && value.size >= 2
          return [value[0].to_f, value[1].to_f]
        end

        [nil, nil]
      end
    end

    def initialize(pool = nil, ttl: nil)
      @pool = pool || REDIS
      @ttl = ttl.nil? ? Integer(ENV.fetch('ROOM_GEO_TTL', DEFAULT_TTL)) : Integer(ttl)
    end

    # Rebuild the whole GEO set from active rooms. Returns the number of rooms
    # whose metadata was written.
    def warm!
      rooms = Room.active.all.to_a
      members = []

      @pool.with do |redis|
        redis.pipelined do
          rooms.each do |room|
            meta = meta_for(room)
            write_meta(redis, meta)
            members << meta if meta.has_location?
          end

          temporary = "#{GEO_KEY}:warming:#{Process.pid}:#{object_id}"
          redis.del(temporary)
          members.each do |meta|
            redis.call('GEOADD', temporary, meta.longitude, meta.latitude, member(meta.room_id))
          end

          if members.any?
            redis.rename(temporary, GEO_KEY)
          else
            redis.del(GEO_KEY)
          end
        end
      end

      rooms.size
    end

    # Cache-aside lookup. Returns a Meta or nil when the room is gone.
    def fetch(room_id)
      id = Integer(room_id)
      cached = @pool.with { |redis| redis.get(key(id)) }

      if cached
        meta = decode(cached)
        return meta if meta

        remove(id)
      end

      room = Room.active.where(id: id).first
      return remove(id) unless room

      upsert(room)
    end

    # Write-through for one room. A soft-deleted room is removed from the cache.
    def upsert(room)
      return remove(room.id) if room.deleted_at

      meta = meta_for(room)

      @pool.with do |redis|
        redis.pipelined do
          write_meta(redis, meta)
          if meta.has_location?
            redis.call('GEOADD', GEO_KEY, meta.longitude, meta.latitude, member(meta.room_id))
          else
            redis.zrem(GEO_KEY, member(meta.room_id))
          end
        end
      end

      meta
    end

    def remove(room_id)
      id = Integer(room_id)

      @pool.with do |redis|
        redis.pipelined do
          redis.del(key(id))
          redis.zrem(GEO_KEY, member(id))
        end
      end

      nil
    end

    # :inside, :outside, :no_location, :room_not_found, :inaccurate,
    # :invalid_location or :unavailable when Redis cannot answer.
    def inside?(room_id:, latitude:, longitude:, accuracy:)
      meta = fetch(room_id)
      return :room_not_found unless meta
      return :no_location unless meta.has_location?

      lat = Float(latitude)
      lon = Float(longitude)
      acc = Float(accuracy)
      return :inaccurate if acc > MAX_ACCURACY_METERS

      search_radius = meta.radius + acc
      rows = @pool.with do |redis|
        redis.call('GEOSEARCH', GEO_KEY,
                   'FROMLONLAT', lon, lat,
                   'BYRADIUS', search_radius, 'm',
                   'WITHDIST')
      end

      hit = Array(rows).find { |row| Array(row).first.to_s == member(meta.room_id) }
      return :outside unless hit

      distance = Array(hit)[1].to_f
      distance - acc <= meta.radius ? :inside : :outside
    rescue ArgumentError, TypeError
      :invalid_location
    rescue StandardError => error
      raise unless unavailable_error?(error)

      # Redis or the database is unavailable. The caller falls back to the
      # local haversine check with the room it already loaded.
      :unavailable
    end

    # Postgres point columns arrive as "(longitude,latitude)".
    def parse_point(value)
      self.class.parse_point(value)
    end

    private

    def unavailable_error?(error)
      return true if error.is_a?(IOError) || error.is_a?(SystemCallError)
      return true if defined?(Redis::BaseError) && error.is_a?(Redis::BaseError)
      return true if defined?(Sequel::DatabaseError) && error.is_a?(Sequel::DatabaseError)
      return true if defined?(ConnectionPool::TimeoutError) && error.is_a?(ConnectionPool::TimeoutError)

      false
    end

    def key(room_id)
      "#{META_KEY_PREFIX}#{room_id}"
    end

    def member(room_id)
      "room:#{room_id}"
    end

    def meta_for(room)
      longitude, latitude = parse_point(room.location)
      has_location = !longitude.nil? && !latitude.nil?

      Meta.new(
        room_id: room.id,
        radius: (room.radius || DEFAULT_RADIUS).to_f,
        latitude: has_location ? latitude : nil,
        longitude: has_location ? longitude : nil,
        has_location: has_location
      )
    end

    def write_meta(redis, meta)
      payload = JSON.generate(
        room_id: meta.room_id,
        radius: meta.radius,
        latitude: meta.latitude,
        longitude: meta.longitude,
        has_location: meta.has_location?
      )

      if @ttl.positive?
        redis.setex(key(meta.room_id), @ttl, payload)
      else
        redis.set(key(meta.room_id), payload)
      end
    end

    def decode(raw)
      data = JSON.parse(raw)
      Meta.new(
        room_id: data['room_id'],
        radius: data['radius'].to_f,
        latitude: data['latitude'],
        longitude: data['longitude'],
        has_location: data['has_location'] == true
      )
    rescue JSON::ParserError, TypeError
      nil
    end
  end
end
