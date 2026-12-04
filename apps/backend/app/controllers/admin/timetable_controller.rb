module Admin
  class TimetableController < Controller
    private

    def halt_error(status, code)
      response['Content-Type'] = 'application/json'
      request.halt(status, { errors: [code] }.to_json)
    end

    def destroy_record
      result = yield
      return render_service(result) unless result.success?

      response.status = 204
      ''
    end
  end
end
