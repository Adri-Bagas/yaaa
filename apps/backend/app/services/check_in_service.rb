# Service for a student checking in to a class meeting
class CheckInService
  Result = Struct.new(:success?, :attendance, :errors, keyword_init: true)

  def self.call(user_id:, schedule_id:, now: Time.now)
    new(user_id, schedule_id, now).call
  end

  def initialize(user_id, schedule_id, now)
    @user_id = user_id
    @schedule_id = schedule_id
    @now = now
  end

  def call
    student = Student.for_user(@user_id)
    return error('Only students can check in') unless student

    schedule = Schedule.first(id: @schedule_id, deleted_at: nil)
    return error('Schedule not found') unless schedule
    return error('You are not enrolled in this class') unless schedule.active_student_ids.include?(student.id)
    return error('This class is not scheduled today') unless schedule.on?(@now.to_date)

    status = schedule.window_on(@now.to_date).status_at(@now)
    return error('Check-in window is closed') unless status

    attendance = Attendance.create(
      student_id: student.id,
      schedule_id: schedule.id,
      attendance_date: @now.to_date,
      check_in_time: @now,
      status: status.to_s
    )
    Result.new(success?: true, attendance: attendance)
  rescue Sequel::UniqueConstraintViolation
    error('Already checked in')
  end

  private

  def error(message)
    Result.new(success?: false, errors: [message])
  end
end
