PICORUBY_ROOT = ENV["PICORUBY_ROOT"] || File.expand_path("../picoruby", __dir__)

# The order matters: the device gets these files as one program.
SOURCES = %w[settings day_record report monitor line outbox].map { |name| "#{__dir__}/src/#{name}.rb" }

task default: :test

desc "Run the tests on PicoRuby. RUBY selects another binary that includes Picotest"
task :test do
  # `MRUBY_CONFIG=picoruby-test rake` in PICORUBY_ROOT makes this binary
  ENV["RUBY"] ||= "#{PICORUBY_ROOT}/build/picoruby-test/bin/picoruby"
  abort "#{ENV['RUBY']} does not exist" unless File.exist?(ENV["RUBY"])
  $LOAD_PATH.unshift "#{PICORUBY_ROOT}/mrbgems/picoruby-picotest/mrblib"
  require "picotest"
  runner = Picotest::Runner.new("#{__dir__}/test", load_files: SOURCES, require_name: "json")
  exit 1 if 0 < runner.run
end
