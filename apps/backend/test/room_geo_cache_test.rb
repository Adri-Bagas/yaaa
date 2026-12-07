require_relative 'test_helper'
require 'json'

class RoomGeoCacheTest < PostgresTest
  class FakeRedis
    attr_reader :strings, :geo, :commands

    def initialize
      @strings = {}
      @geo = Hash.new { |hash, key| hash[key] = {} }
      @commands = []
    end

    def get(key)
      strings[key]
    end

    def set(key, value)
      commands << [:set, key]
      strings[key] = value
    end

    def setex(key, ttl, value)
      commands << [:setex, key, ttl]
      strings[key] = value
    end

    def del(*keys)
      commands << [:del, *keys]
      keys.each do |key|
        strings.delete(key)
        geo.delete(key)
      end
    end

    def zrem(key, member)
      commands << [:zrem, key, member]
      geo[key].delete(member)
    end

    def rename(source, destination)
      commands << [:rename, source, destination]
      strings[destination] = strings.delete(source)
      geo[destination] = geo.delete(source) || {}
    end

    def pipelined
      yield self
    end

    def call(*args)
      commands << args

      case args[0]
      when 'GEOADD'
        _, key, longitude, latitude, member = args
        geo[key][member] = [longitude.to_f, latitude.to_f]
      when 'GEOSEARCH'
        # GEOSEARCH key FROMLONLAT lon lat BYRADIUS radius m WITHDIST
        _, key, _, longitude, latitude, _, radius = args
        geo[key].filter_map do |member, (member_lon, member_lat)|
          distance = Geofence.distance_meters(latitude.to_f, longitude.to_f, member_lat, member_lon)
          [member, distance.to_s] if distance <= radius.to_f
        end
      else
        raise "unsupported fake Redis command: #{args.inspect}"
      end
    end
  end

  class FakePool
    def initialize(redis)
      @redis = redis
    end

    def with
      yield @redis
    end
  end

  class BrokenPool
    def with
      raise IOError, 'redis down'
    end
  end

  def setup
    super
    @redis = FakeRedis.new
    @pool = FakePool.new(@redis)
    @room = create_room(location: true)
    @cache = Helpers::RoomGeoCache.new(@pool, ttl: 60)
  end

  def test_parses_postgres_point
    assert_equal [106.8272, -6.1754], Helpers::RoomGeoCache.parse_point('(106.8272,-6.1754)')
    assert_equal [nil, nil], Helpers::RoomGeoCache.parse_point(nil)
  end

  def test_upsert_writes_metadata_and_geo_member
    meta = @cache.upsert(@room)

    assert meta.has_location?
    assert_equal 50.0, meta.radius
    assert_equal "room:#{@room.id}", @redis.geo[Helpers::RoomGeoCache::GEO_KEY].keys.first

    payload = JSON.parse(@redis.strings["yaaa:room:#{@room.id}"])
    assert_equal 106.8272, payload['longitude']
    assert_equal(-6.1754, payload['latitude'])
    assert_equal true, payload['has_location']
  end

  def test_upsert_without_location_removes_stale_geo_member
    @cache.upsert(@room)
    @room.update(location: nil)
    @cache.upsert(@room)

    refute @redis.geo[Helpers::RoomGeoCache::GEO_KEY].key?("room:#{@room.id}")
    payload = JSON.parse(@redis.strings["yaaa:room:#{@room.id}"])
    assert_equal false, payload['has_location']
  end

  def test_upsert_of_soft_deleted_room_removes_cache
    @cache.upsert(@room)
    @room.update(deleted_at: Time.now)
    @cache.upsert(@room)

    refute @redis.strings.key?("yaaa:room:#{@room.id}")
    refute @redis.geo[Helpers::RoomGeoCache::GEO_KEY].key?("room:#{@room.id}")
  end

  def test_fetch_returns_cached_metadata_without_reading_the_database
    @cache.upsert(@room)
    @room.delete

    meta = @cache.fetch(@room.id)

    assert_equal @room.id, meta.room_id
    assert meta.has_location?
  end

  def test_fetch_loads_missing_room_and_fills_cache
    meta = @cache.fetch(@room.id)

    assert_equal @room.id, meta.room_id
    assert @redis.strings.key?("yaaa:room:#{@room.id}")
    assert @redis.geo[Helpers::RoomGeoCache::GEO_KEY].key?("room:#{@room.id}")
  end

  def test_fetch_removes_unknown_room
    unknown = Room.max(:id).to_i + 999

    assert_nil @cache.fetch(unknown)
    refute @redis.strings.key?("yaaa:room:#{unknown}")
  end

  def test_inside_when_the_fix_is_inside_the_radius
    assert_equal :inside, @cache.inside?(room_id: @room.id, latitude: -6.1754, longitude: 106.8272, accuracy: 10)
  end

  def test_outside_when_the_fix_is_farther_than_radius_plus_accuracy
    assert_equal :outside, @cache.inside?(room_id: @room.id, latitude: -6.1745, longitude: 106.8272, accuracy: 10)
  end

  def test_inaccurate_fix_is_refused_before_the_search
    assert_equal :inaccurate, @cache.inside?(room_id: @room.id, latitude: -6.1754, longitude: 106.8272, accuracy: 101)
  end

  def test_room_without_location_skips_the_check
    room = create_room(location: false)

    assert_equal :no_location, @cache.inside?(room_id: room.id, latitude: -6.1754, longitude: 106.8272, accuracy: 10)
  end

  def test_unknown_room_returns_room_not_found
    unknown = Room.max(:id).to_i + 999

    assert_equal :room_not_found, @cache.inside?(room_id: unknown, latitude: -6.1754, longitude: 106.8272, accuracy: 10)
  end

  def test_redis_failure_returns_unavailable_for_the_fallback
    cache = Helpers::RoomGeoCache.new(BrokenPool.new, ttl: 60)

    assert_equal :unavailable, cache.inside?(room_id: @room.id, latitude: -6.1754, longitude: 106.8272, accuracy: 10)
  end

  def test_warm_rebuilds_metadata_and_geo_set
    second = create_room(location: false)

    count = @cache.warm!

    assert_equal Room.active.count, count
    assert @redis.strings.key?("yaaa:room:#{@room.id}")
    assert @redis.strings.key?("yaaa:room:#{second.id}")
    assert_equal ["room:#{@room.id}"], @redis.geo[Helpers::RoomGeoCache::GEO_KEY].keys
  end

  def test_zero_ttl_uses_set_without_expiry
    cache = Helpers::RoomGeoCache.new(@pool, ttl: 0)
    cache.upsert(@room)

    assert @redis.commands.any? { |command| command[0] == :set }
    refute @redis.commands.any? { |command| command[0] == :setex }
  end
end
