module Attendances
  # Records a student's check-in for one lesson occurrence.
  class CheckInService < Service
    def initialize(user:, schedule_id:, latitude: nil, longitude: nil, accuracy: nil, now: Time.now)
      @user = user
      @schedule_id = schedule_id
      @latitude = latitude
      @longitude = longitude
      @accuracy = accuracy
      @now = now
    end

    private

    def perform
      student = @user.student
      return failure('student_profile_not_found', status: 403) unless student

      schedule = find_schedule
      return failure('schedule_not_found', status: 404) unless schedule

      group = student.current_study_group
      return failure('not_enrolled', status: 403) unless group && schedule.study_group_id == group.id

      date = @now.to_date
      return failure('attendance_not_today', status: 422) unless runs_on?(schedule, date)

      window = AttendanceWindow.for(
        date: date,
        start_time: schedule.start_time,
        end_time: schedule.end_time,
        now: @now
      )
      return failure('attendance_window_closed', status: 422) unless window.open?

      if Attendance.active.where(
        student_id: student.id,
        schedule_id: schedule.id,
        attendance_date: date
      ).any?
        return failure('attendance_already_recorded', status: 409)
      end

      location = location_state(schedule.room)
      case location
      when :outside
        return failure('location_outside_radius', status: 422)
      when :inaccurate
        return failure('location_inaccurate', status: 422)
      when :invalid_location
        return failure('location_required', status: 422)
      when :no_location, :inside
        # allowed
      else
        return failure('location_required', status: 422)
      end

      attributes = {
        student_id: student.id,
        schedule_id: schedule.id,
        attendance_date: date,
        check_in_time: @now,
        status: window.status
      }
      attributes[:check_in_loc] = point if location == :inside

      attendance = Attendance.create(attributes)
      attendance.associations[:schedule] = schedule

      success(attendance, status: 201)
    rescue Sequel::UniqueConstraintViolation
      failure('attendance_already_recorded', status: 409)
    rescue Sequel::ValidationFailed
      failure('attendance_invalid', status: 422)
    end

    def find_schedule
      id = Integer(@schedule_id)
      Schedule.active.where(id: id).eager(:room, :subject).first
    rescue ArgumentError, TypeError
      nil
    end

    def runs_on?(schedule, date)
      schedule.day_of_week % 7 == date.cwday % 7
    end

    def location_state(room)
      return :no_location unless room_has_location?(room)
      return :invalid_location unless coordinates_present?

      state = Helpers::RoomGeoCache.inside?(
        room_id: room.id,
        latitude: @latitude,
        longitude: @longitude,
        accuracy: @accuracy
      )

      # The database says this room has a point, so a stale cache entry that
      # claims otherwise must not skip the check.
      if %i[unavailable room_not_found no_location].include?(state)
        return fallback_location(room)
      end

      state
    end

    def fallback_location(room)
      longitude, latitude = Helpers::RoomGeoCache.parse_point(room.location)
      Geofence.check(
        room_latitude: latitude,
        room_longitude: longitude,
        radius: room.radius || Helpers::RoomGeoCache::DEFAULT_RADIUS,
        latitude: @latitude,
        longitude: @longitude,
        accuracy: @accuracy
      )
    end

    def room_has_location?(room)
      longitude, latitude = Helpers::RoomGeoCache.parse_point(room&.location)
      !longitude.nil? && !latitude.nil?
    end

    def coordinates_present?
      [@latitude, @longitude, @accuracy].all? do |value|
        !value.nil? && !value.to_s.strip.empty?
      end
    end

    def point
      Sequel.function(:point, @longitude.to_f, @latitude.to_f)
    end
  end
end
