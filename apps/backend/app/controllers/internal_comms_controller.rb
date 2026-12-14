require 'rack/utils'

class InternalCommsController < Controller
  # GET /api/internal/comms/snapshot
  def snapshot
    expected = ENV.fetch('INTERNAL_SYNC_SECRET', 'dev-internal-secret')
    provided = @request.env['HTTP_X_INTERNAL_SECRET'].to_s

    if provided.empty? || expected.empty? || !Rack::Utils.secure_compare(provided, expected)
      return halt_error(401, 'unauthorized')
    end

    render_service(Comms::SnapshotService.call)
  end
end
