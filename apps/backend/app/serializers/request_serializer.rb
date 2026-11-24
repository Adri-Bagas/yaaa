# An excused/sick request as teachers and students see it
class RequestSerializer
  def self.render(req, student: nil, study_group: nil)
    {
      id: req.id,
      kind: req.request_status,
      start_date: req.start_date.iso8601,
      end_date: req.last_date.iso8601,
      days: (req.last_date - req.start_date).to_i + 1,
      reason: req.request_reason,
      status: req.status,
      reject_reason: req.reject_reason,
      has_file: !req.file_url.to_s.empty?,
      file_type: file_type(req.file_url),
      created_at: req.created_at&.iso8601,
      closed_at: req.closed_at&.iso8601,
      closed_by: req.closed_by && req.closer&.name,
      student: student && { id: student.id, name: student.name, nis: student.local_student_id },
      study_group: study_group
    }
  end

  def self.file_type(file_url)
    case File.extname(file_url.to_s).downcase
    when '.pdf' then 'application/pdf'
    when '.jpg', '.jpeg' then 'image/jpeg'
    when '.png' then 'image/png'
    end
  end
end
