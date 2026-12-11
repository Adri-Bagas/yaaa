module Schedules
  # Raised inside the write transaction so Sequel rolls back before returning.
  # A plain `return` from a transaction block would commit instead.
  class WriteError < StandardError
    attr_reader :status

    def initialize(code, status:)
      @status = status
      super(code)
    end
  end
end
