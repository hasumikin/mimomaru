# The firmware of Mimomaru for Raspberry Pi Pico 2 W.
#
# The compiler settings are the same as in
# picoruby/build_config/r2p2-picoruby-pico2_w.rb. Compare the two files when
# you update the submodule. The gems are only those that Mimomaru, the shell
# and the maintenance on the USB console need.
MRuby::CrossBuild.new("mimomaru-pico2_w") do |conf|
  conf.toolchain("gcc")

  conf.cc.defines << "PICORB_PLATFORM_RP2"
  conf.cc.defines << "MRB_TICK_UNIT=1"
  conf.cc.defines << "MRB_TIMESLICE_TICK_COUNT=10"
  conf.cc.defines << "MRB_UTF8_STRING"
  conf.cc.defines << "MRB_INT32"
  conf.cc.defines << "MRB_WORD_BOXING"
  conf.cc.defines << "MRB_32BIT"
  conf.cc.defines << "USE_WIFI"
  conf.cc.defines << "MRB_USE_CUSTOM_RO_DATA_P"
  conf.cc.defines << "MRB_LINK_TIME_RO_DATA_P"
  conf.cc.defines << "NO_CLOCK_GETTIME=1"
  conf.cc.defines << "MRB_USE_C_STACK_CHECK"
  conf.cc.defines << "PM_ARENA_INITIAL_SIZE=2048"
  conf.cc.defines << "PM_CONSTANT_POOL_MIN_CAPACITY=128"

  conf.cc.command = "arm-none-eabi-gcc"
  conf.linker.command = "arm-none-eabi-ld"
  conf.linker.flags << "-static"
  conf.archiver.command = "arm-none-eabi-ar"
  conf.cc.host_command = "gcc"

  conf.cc.flags.flatten!
  conf.cc.flags << "-mcpu=cortex-m33"
  conf.cc.flags << "-mthumb"
  conf.cc.flags << "-fno-strict-aliasing"
  conf.cc.flags << "-fno-unroll-loops"
  conf.cc.flags << "-mslow-flash-data"
  conf.cc.flags << "-fshort-enums"
  conf.cc.flags << "-Wall"
  conf.cc.flags << "-Wno-format"
  conf.cc.flags << "-Wno-unused-function"
  conf.cc.flags << "-ffunction-sections"
  conf.cc.flags << "-fdata-sections"

  conf.picoruby

  mruby_gems = "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby/mrbgems"

  # An Integer can exceed 32 bits (the NTP time, the uptime in microseconds)
  conf.gem gemdir: "#{mruby_gems}/mruby-bigint"
  conf.gembox "minimum"
  conf.gembox "core"
  %w[
    array-ext error hash-ext kernel-ext metaprog numeric-ext object-ext
    objectspace pack sprintf string-ext toplevel-ext
  ].each do |name|
    conf.gem gemdir: "#{mruby_gems}/mruby-#{name}"
  end

  # The startup of R2P2 needs irq and dfu
  conf.gem core: "picoruby-irq"
  conf.gem core: "picoruby-dfu"

  # Maintenance: the shell, nmcli (picoline) and an editor for config.yml
  conf.gem core: "picoruby-shell"
  conf.gem core: "picoruby-picoline"
  conf.gem core: "picoruby-vim"

  # The WiFi link of picoruby-iot: WiFiLink.load, NtpTime, NetHttpClient,
  # and the LED of Pico 2 W. Supervisor needs the watchdog.
  conf.gem core: "picoruby-cyw43"
  conf.gem core: "picoruby-network"
  conf.gem core: "picoruby-net-ntp"
  conf.gem core: "picoruby-net-http"
  conf.gem core: "picoruby-base64"
  conf.gem core: "picoruby-mbedtls"
  conf.gem core: "picoruby-watchdog"

  conf.gem File.expand_path("../mrbgems/picoruby-mimomaru", __dir__)
end
