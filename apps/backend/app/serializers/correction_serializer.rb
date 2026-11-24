# One entry of a student's correction trail
class CorrectionSerializer
  def self.render(correction)
    {
      id: correction.id,
      from_status: correction.from_status,
      to_status: correction.to_status,
      reason: correction.reason,
      by: correction.corrector&.name,
      at: correction.created_at&.iso8601,
      request_attendance_id: correction.request_attendance_id
    }
  end
end
