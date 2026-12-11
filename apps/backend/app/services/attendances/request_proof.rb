module Attendances
  # Resolves the stored proof file of a request for streaming.
  class RequestProof
    def initialize(file_url, dir: nil)
      @basename = File.basename(file_url.to_s)
      @dir = dir || RequestFileStore.new.dir
    end

    def path
      File.join(@dir, @basename)
    end

    def content_type
      RequestFileStore.type_for(@basename)
    end

    def exists?
      !@basename.empty? && File.file?(path)
    end
  end
end
