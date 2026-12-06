require "digest"
require "json"

module Attendances
  # Builds the deterministic content digest for a signed multipart request.
  # The field order and JSON encoding must match the client exactly.
  class RequestSignature
    def self.digest(params)
      file = params["file"]
      canonical = JSON.generate(
        "kind" => params["kind"].to_s,
        "start_date" => params["start_date"].to_s,
        "end_date" => params["end_date"].to_s,
        "reason" => params["reason"].to_s,
        "file_name" => RequestFileStore.filename(file).to_s,
        "file_type" => RequestFileStore.content_type(file).to_s,
        "file_sha256" => RequestFileStore.digest(file)
      )
      Digest::SHA256.hexdigest(canonical)
    end
  end
end
