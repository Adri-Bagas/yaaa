module Admin
  class TimetableService < Service
    def initialize(action, id: nil, body: {})
      @action = action
      @id = id
      @body = body
    end

    private

    def perform
      DB.transaction do
        # Serialize timetable writes so overlap and in-use checks stay valid.
        DB.run('LOCK TABLE schedules IN SHARE ROW EXCLUSIVE MODE')
        record = dataset.first(id: @id) if @id
        if @id && !record
          failure("#{resource}_not_found", status: 404)
        elsif @action == :destroy
          destroy(record)
        else
          save(record)
        end
      end
    rescue Sequel::ValidationFailed, Sequel::CheckConstraintViolation
      failure("invalid_#{resource}", status: 422)
    rescue Sequel::UniqueConstraintViolation, Sequel::ForeignKeyConstraintViolation
      failure("#{resource}_conflict", status: 409)
    end

    def integer(value)
      return value if value.is_a?(Integer)
      return unless value.is_a?(String) && value.match?(/\A[+-]?\d+\z/)

      Integer(value, 10, exception: false)
    end

    def soft_delete(record)
      record.update(deleted_at: Time.now)
      success(status: 204)
    end

    def saved(data)
      success(data, status: @id ? 200 : 201)
    end
  end
end
