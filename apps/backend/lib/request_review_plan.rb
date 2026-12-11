# Pure decision for approving an excused/sick request.
#
# `lessons` are [schedule_id, date] pairs the request covers. `existing` maps the
# same keys to the attendance status already recorded, or nil when there is no row.
#
#   no row            -> insert the requested status
#   absent (auto)     -> overwrite it; the service logs the correction
#   present/late/...  -> keep it; a request never overwrites a real check-in
class RequestReviewPlan
  def self.for(lessons:, existing:)
    lessons.each_with_object({ insert: [], overwrite: [], keep: [] }) do |key, plan|
      case existing[key]
      when nil then plan[:insert] << key
      when 'absent' then plan[:overwrite] << key
      else plan[:keep] << key
      end
    end
  end
end
