require 'zeitwerk'

LOADER = Zeitwerk::Loader.new
%w[app/controllers app/models app/serializers app/services lib/middleware routes].each do |dir|
  LOADER.push_dir(File.expand_path("../#{dir}", __dir__))
end
LOADER.setup
