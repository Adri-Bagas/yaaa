require "fileutils"
require "securerandom"
require "digest"

module Attendances
  # Validates and stores an optional attendance proof file on local disk.
  # Only the generated basename is kept in the database.
  class RequestFileStore
    # TECH DEBT(configs): the upload size limit and allowed file types belong
    # in the configs table.
    MAX_BYTES = 5 * 1024 * 1024
    TYPES = {
      ".pdf" => "application/pdf",
      ".jpg" => "image/jpeg",
      ".jpeg" => "image/jpeg",
      ".png" => "image/png"
    }.freeze

    class InvalidFile < StandardError
      attr_reader :code

      def initialize(code)
        @code = code
        super
      end
    end

    def self.type_for(basename)
      TYPES[File.extname(basename.to_s).downcase]
    end

    def self.filename(upload)
      return upload.original_filename if upload.respond_to?(:original_filename)
      return upload[:filename] if upload.is_a?(Hash) && upload[:filename]

      nil
    end

    def self.content_type(upload)
      return upload.content_type if upload.respond_to?(:content_type)
      return upload[:type] if upload.is_a?(Hash) && upload[:type]

      nil
    end

    # SHA-256 of the uploaded bytes, or an empty string when no file was sent.
    # The source is rewound so the normal save path can read it afterwards.
    def self.digest(upload)
      source = source_for(upload)
      return "" unless source

      source.rewind if source.respond_to?(:rewind)
      Digest::SHA256.hexdigest(source.read.to_s)
    rescue StandardError
      ""
    ensure
      source.rewind if source.respond_to?(:rewind)
    end

    def self.source_for(upload)
      return upload if upload.respond_to?(:read)
      return upload[:tempfile] if upload.is_a?(Hash) && upload[:tempfile]

      nil
    end

    def initialize(dir: nil)
      configured = dir || ENV.fetch("UPLOAD_DIR", nil)
      @dir = if configured.nil? || configured.to_s.strip.empty?
               File.expand_path("../../../storage/uploads", __dir__)
             else
               File.expand_path(configured.to_s)
             end
    end

    attr_reader :dir

    # Returns the stored basename, or nil when no file was sent.
    def save(upload)
      return nil if upload.nil?
      return nil if upload.is_a?(String) && upload.empty?
      return nil if upload.is_a?(Hash) && upload.empty?

      filename = original_filename(upload).to_s
      return nil if filename.empty?

      extension = File.extname(filename).downcase
      expected_type = TYPES[extension]
      raise InvalidFile, "file_type_not_allowed" unless expected_type

      declared_type = content_type(upload)
      if declared_type && !declared_type.empty? &&
         declared_type != expected_type && declared_type != "application/octet-stream"
        raise InvalidFile, "file_type_not_allowed"
      end

      source = io(upload)
      raise InvalidFile, "file_type_not_allowed" unless source

      size = source.size if source.respond_to?(:size)
      raise InvalidFile, "file_too_large" if size && size > MAX_BYTES

      basename = "#{SecureRandom.uuid}#{extension}"
      path = File.join(@dir, basename)
      FileUtils.mkdir_p(@dir)
      source.rewind if source.respond_to?(:rewind)

      data = source.read
      raise InvalidFile, "file_too_large" if data.bytesize > MAX_BYTES

      File.binwrite(path, data)
      basename
    rescue InvalidFile
      raise
    rescue StandardError
      File.delete(path) if defined?(path) && path && File.exist?(path)
      raise InvalidFile, "file_upload_failed"
    end

    def delete(basename)
      return if basename.nil? || basename.to_s.empty?

      File.delete(File.join(@dir, File.basename(basename.to_s)))
    rescue Errno::ENOENT
      nil
    end

    private

    def original_filename(upload)
      self.class.filename(upload)
    end

    def content_type(upload)
      self.class.content_type(upload)
    end

    def io(upload)
      self.class.source_for(upload)
    end
  end
end
