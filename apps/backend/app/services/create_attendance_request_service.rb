require 'date'
require 'fileutils'
require 'securerandom'

# Service for a student submitting an excused/sick request with an optional proof file
class CreateAttendanceRequestService
  Result = Struct.new(:success?, :request, :errors, keyword_init: true)

  KINDS = %w[excused sick].freeze
  MAX_FILE_SIZE = 5 * 1024 * 1024
  FILE_TYPES = { 'application/pdf' => '.pdf', 'image/jpeg' => '.jpg', 'image/png' => '.png' }.freeze

  def self.upload_dir
    ENV.fetch('UPLOAD_DIR', File.expand_path('../../storage/uploads', __dir__))
  end

  def self.call(user_id:, params:)
    new(user_id, params).call
  end

  def initialize(user_id, params)
    @user_id = user_id
    @params = params
  end

  def call
    student = Student.for_user(@user_id)
    return error('Only students can submit requests') unless student

    kind = @params['kind']
    return error('Choose izin or sakit') unless KINDS.include?(kind)

    start_date = parse_date(@params['start_date'])
    end_date = @params['end_date'].to_s.empty? ? start_date : parse_date(@params['end_date'])
    return error('Invalid date') unless start_date && end_date
    return error('End date is before start date') if end_date < start_date

    reason = @params['reason'].to_s.strip
    return error('Reason is required') if reason.empty?

    file_url = nil
    if (file = @params['file']).is_a?(Hash)
      file_url = save_file(file)
      return error('Proof must be a PDF, JPG or PNG up to 5 MB') unless file_url
    end

    request = RequestAttendance.create(
      student_id: student.id,
      start_date: start_date,
      end_date: end_date,
      request_status: kind,
      request_reason: reason,
      file_url: file_url,
      status: 'on_review'
    )
    Result.new(success?: true, request: request)
  end

  private

  def parse_date(value)
    Date.iso8601(value.to_s)
  rescue Date::Error
    nil
  end

  # Returns the stored file's path, or nil when the file is not allowed.
  # ponytail: local disk storage, move to object storage (S3/R2) when running more than one server
  def save_file(file)
    extension = FILE_TYPES[file[:type]]
    tempfile = file[:tempfile]
    return nil unless extension && tempfile && tempfile.size <= MAX_FILE_SIZE

    FileUtils.mkdir_p(self.class.upload_dir)
    name = "#{SecureRandom.uuid}#{extension}"
    FileUtils.cp(tempfile.path, File.join(self.class.upload_dir, name))
    "uploads/#{name}"
  end

  def error(message)
    Result.new(success?: false, errors: [message])
  end
end
