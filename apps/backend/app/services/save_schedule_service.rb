# Creates or updates a weekly lesson. Refuses a lesson that overlaps another lesson
# of the same kelas or of the same teacher on the same day.
class SaveScheduleService
  FIELDS = %w[study_group_id subject_id teacher_id room_id day_of_week start_time end_time].freeze
  TIME = /\A([01]\d|2[0-3])[:.]([0-5]\d)\z/

  # Pure: do two [start, end) minute ranges overlap?
  def self.overlap?(a_start, a_end, b_start, b_end)
    a_start < b_end && b_start < a_end
  end

  def self.minutes(value)
    match = TIME.match(value.to_s.strip)
    match && (match[1].to_i * 60 + match[2].to_i)
  end

  def self.call(params:, schedule: nil)
    new(params, schedule).call
  end

  def initialize(params, schedule)
    @params = params
    @schedule = schedule
  end

  def call
    missing = FIELDS.reject { |f| @params[f].to_s.strip != '' }
    return ServiceResult.fail(:invalid, 'Lengkapi semua isian jadwal') if missing.any?

    day = @params['day_of_week'].to_i
    return ServiceResult.fail(:invalid, 'Hari tidak valid') unless (1..7).cover?(day)

    start_m = self.class.minutes(@params['start_time'])
    end_m = self.class.minutes(@params['end_time'])
    return ServiceResult.fail(:invalid, 'Jam harus berformat 07.00') unless start_m && end_m
    return ServiceResult.fail(:invalid, 'Jam selesai harus setelah jam mulai') unless end_m > start_m

    clash = conflicting(day, start_m, end_m)
    return ServiceResult.fail(:conflict, clash) if clash

    attrs = {
      study_group_id: @params['study_group_id'].to_i, subject_id: @params['subject_id'].to_i,
      teacher_id: @params['teacher_id'].to_i, room_id: @params['room_id'].to_i, day_of_week: day,
      start_time: format_time(start_m), end_time: format_time(end_m)
    }
    schedule = @schedule ? @schedule.update(attrs) : Schedule.create(attrs)
    ServiceResult.ok(schedule)
  end

  private

  def conflicting(day, start_m, end_m)
    others = Schedule.live.where(day_of_week: [day, day % 7])
                     .where(Sequel.|({ study_group_id: @params['study_group_id'].to_i },
                                     { teacher_id: @params['teacher_id'].to_i }))
    others = others.exclude(id: @schedule.id) if @schedule
    hit = others.all.find do |s|
      self.class.overlap?(start_m, end_m, s.start_time.hour * 60 + s.start_time.min, s.end_time.hour * 60 + s.end_time.min)
    end
    return nil unless hit

    who = hit.study_group_id == @params['study_group_id'].to_i ? 'Kelas ini' : 'Guru ini'
    "#{who} sudah punya pelajaran #{hit.start_time.strftime('%H.%M')}–#{hit.end_time.strftime('%H.%M')} di hari itu"
  end

  def format_time(minutes)
    format('%02d:%02d:00', minutes / 60, minutes % 60)
  end
end
