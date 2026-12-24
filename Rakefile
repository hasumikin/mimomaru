PICORUBY_ROOT = "#{__dir__}/picoruby"
R2P2_DIR = "#{PICORUBY_ROOT}/mrbgems/picoruby-r2p2"
GEM_DIR = "#{__dir__}/mrbgems/picoruby-mimomaru"
BUILD_NAME = "mimomaru-pico2_w"
FIRMWARE_DIR = "#{__dir__}/build/firmware"
TEST_RUBY = "#{PICORUBY_ROOT}/build/picoruby-test/bin/picoruby"

IOT_DIR = "#{PICORUBY_ROOT}/mrbgems/picoruby-iot"

# The tests load picoruby-iot first, in the order of the gem build.
# mimomaru.rb and device.rb need the hardware.
SOURCES = ["#{IOT_DIR}/mrblib/iot.rb"] +
  FileList["#{IOT_DIR}/mrblib/iot/*.rb"].sort +
  FileList["#{GEM_DIR}/mrblib/mimomaru/*.rb"].exclude(/device\.rb\z/).sort

# The submodules of PicoRuby that the firmware and the tests need
SUBMODULES = %w[
  mrbgems/mruby-bin-mrbc
  mrbgems/mruby-compiler
  mrbgems/picoruby-littlefs/lib/littlefs
  mrbgems/picoruby-machine/lib/estalloc
  mrbgems/picoruby-mruby/lib/mruby
  mrbgems/picoruby-r2p2/lib/pico-sdk
]

task default: :test

desc "Check out PicoRuby and the submodules that the build needs"
task :setup do
  # Check out PicoRuby only the first time. An update of the submodule
  # would move a checked-out PicoRuby back to the commit in this repository.
  unless File.exist?("#{PICORUBY_ROOT}/.git")
    sh "git", "-C", __dir__, "submodule", "update", "--init", "picoruby"
  end
  sh "git", "-C", PICORUBY_ROOT, "submodule", "update", "--init", "--recursive", "--depth", "1", *SUBMODULES
end

desc "Build the firmware for Raspberry Pi Pico 2 W in build/firmware"
task :firmware do
  config = "#{__dir__}/build_config/#{BUILD_NAME}.rb"
  sh({ "MRUBY_CONFIG" => config, "PICORB_BOARD" => "pico2_w" }, "rake", chdir: PICORUBY_ROOT)

  # The same definitions as in picoruby/tasks/picoruby/r2p2.rake
  version = File.read("#{PICORUBY_ROOT}/include/version.h")[/#define PICORUBY_VERSION "(.+?)"/, 1]
  library_dir = "#{PICORUBY_ROOT}/build/#{BUILD_NAME}"
  definitions = {
    PICORUBY_ROOT: PICORUBY_ROOT,
    R2P2_GEM_DIR: R2P2_DIR,
    EXTRA_LIBRARY_PATH: "#{library_dir}/lib",
    EXTRA_INCLUDE_DIR: "#{library_dir}/include",
    PICO_CYW43_SUPPORTED: 1,
    MRUBY_CONFIG: BUILD_NAME,
    PICORB_VM_MRUBY: 1,
    R2P2_NAME: "MIMOMARU",
    R2P2_BOARD_NAME: "PICO2_W",
    R2P2_VERSION: version,
    PICO_PLATFORM: "rp2350",
    PICO_BOARD: "pico2_w",
    USE_WIFI: 1,
    CMAKE_BUILD_TYPE: "Release",
    NDEBUG: 1
  }.map { |name, value| "-D#{name}=#{value}" }
  env = { "PICO_SDK_PATH" => "#{R2P2_DIR}/lib/pico-sdk" }
  sh env, "cmake", "-S", "#{R2P2_DIR}/cmake", "-B", FIRMWARE_DIR, *definitions
  sh env, "cmake", "--build", FIRMWARE_DIR, "--parallel"
  puts Dir["#{FIRMWARE_DIR}/*.uf2"]
end

file TEST_RUBY do
  sh({ "MRUBY_CONFIG" => "picoruby-test", "PICORB_DEBUG" => "1" }, "rake", chdir: PICORUBY_ROOT)
end

desc "Run the tests on PicoRuby"
task test: TEST_RUBY do
  ENV["RUBY"] = TEST_RUBY
  $LOAD_PATH.unshift "#{PICORUBY_ROOT}/mrbgems/picoruby-picotest/mrblib"
  require "picotest"
  runner = Picotest::Runner.new("#{GEM_DIR}/test", load_files: SOURCES, require_name: "json")
  exit 1 if 0 < runner.run
end
