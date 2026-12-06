module Subjects
  class WriteService < Service
    def initialize(action, id: nil, body: {})
      @action = action
      @id = id
      @body = body
    end

    private

    def perform
      @action == :destroy ? destroy : save
    rescue Sequel::ValidationFailed, Sequel::CheckConstraintViolation
      failure("invalid_subject", status: 422)
    rescue Sequel::UniqueConstraintViolation, Sequel::ForeignKeyConstraintViolation
      failure("subject_conflict", status: 409)
    end

    def dataset
      Subject.active
    end

    def save
      name = @body['name']
      return failure('subject_name_required', status: 422) unless name.is_a?(String)

      name = name.strip
      grade = integer(@body['grade_level'])
      return failure('subject_name_required', status: 422) if name.empty?
      return failure('invalid_grade_level', status: 422) unless (1..12).cover?(grade)

      DB.transaction do
        record = dataset.for_update.first(id: @id) if @id
        return failure('subject_not_found', status: 404) if @id && !record
        DB.run(Sequel.lit('SELECT pg_advisory_xact_lock(hashtext(?), hashtext(?))', 'yaaa:subject', "#{grade}:#{name}"))
        duplicates = dataset.where(name: name, grade_level: grade)
        duplicates = duplicates.exclude(id: record.id) if record
        return failure('subject_already_exists', status: 409) unless duplicates.empty?

        attrs = { name: name, grade_level: grade }
        record ||= Subject.new
        record.set(attrs).save
        success(SubjectSerializer.render_as_hash(record), status: @id ? 200 : 201)
      end
    end

    def destroy
      DB.transaction do
        record = dataset.for_update.first(id: @id)
        return failure('subject_not_found', status: 404) unless record
        if Schedule.active.where(subject_id: record.id).any?
          return failure('subject_in_use', status: 409)
        end

        record.update(deleted_at: Time.now)
        success(status: 204)
      end
    end

    def integer(value)
      return value if value.is_a?(Integer)
      return unless value.is_a?(String) && value.match?(/\A[+-]?\d+\z/)

      Integer(value, 10, exception: false)
    end
  end
end
