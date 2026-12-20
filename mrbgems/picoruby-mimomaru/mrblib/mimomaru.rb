require "gpio"
require "iot"
require "json"
require "yaml"

# Watches over a parent who lives alone:
#
#   Mimomaru.new(config).run
class Mimomaru
  SENSOR_INTERVAL_MS = 200
  SENSOR_LIMIT = 30

  # config: the Hash that YAML.load returns for config.yml
  # dir: the directory of secret.yml, ca.pem and the files that the device writes
  def initialize(config, dir: "/home/mimomaru")
    @config = config
    @dir = dir
  end

  # Return after Ctrl-C on the USB console
  def run
    begin
      problem = Mimomaru.iot_problem(IoT::VERSION)
      raise problem if problem
      settings = Settings.new(@config)
      Dir.mkdir(@dir) unless Dir.exist?(@dir)
      files = IoT::DailyFiles.new("#{@dir}/log")
      link, time_source, transport = link_parts(settings)
    rescue => e
      puts "Cannot start: #{e.message}"
      blink
      return
    end

    clock = IoT::Clock.new
    runner = IoT::Runner.new(clock: clock, limit: App::LIMIT, supervisor: IoT::Supervisor.new)
    outbox_store = IoT::JsonFile.new("#{@dir}/outbox.json")
    app = App.new(settings, files, outbox_store, link, time_source, transport, clock, IoT::Memory.new, runner)
    begin
      runner.start
      while runner.running? && !app.sync_clock
        runner.beat
        runner.wait
      end
      if runner.running?
        app.start
        start_sensor_task(runner, app, clock, settings)
        puts "Mimomaru started"
        runner.run(on_error: Proc.new { app.monitor.record.health.errors += 1 }) { app.tick }
      end
    rescue AbstractMethodError => e
      # A link that is a stub. A reset does not repair it.
      runner.stop
      puts "Cannot start: #{e.message}"
      blink
      return
    end
    puts "Mimomaru stopped"
  end

  private

  # Return [link, time_source, transport] for the link in config.yml. The
  # firmware must have the gems of the link.
  def link_parts(settings)
    ca_file = "#{@dir}/ca.pem"
    case settings.link
    when "wifi"
      # /etc/network/wifi.yml of R2P2
      [IoT::WiFiLink.load, IoT::NtpTime.new,
        LineTransport.new(IoT::NetHttpClient.new(ca_file: ca_file), @dir)]
    when "cellular"
      cellular = settings.cellular || {}
      uart = UART.new(unit: cellular["unit"].to_s.to_sym, txd_pin: cellular["txd_pin"],
        rxd_pin: cellular["rxd_pin"], baudrate: 115200)
      modem = QuectelCellular::HTTPSClient.new(cacert: "UFS:ca.pem", uart: uart)
      modem.apn = cellular["apn"] if cellular["apn"]
      modem.username = cellular["username"] if cellular["username"]
      modem.password = cellular["password"] if cellular["password"]
      [IoT::CellularLink.new(modem, ca_file: ca_file, ca_name: "ca.pem"), IoT::CellularTime.new(modem),
        LineTransport.new(IoT::CellularHttpClient.new(modem), @dir)]
    else
      [IoT::BleLink.new, IoT::GatewayTime.new, IoT::BleTransport.new]
    end
  end

  def start_sensor_task(runner, app, clock, settings)
    monitor = app.monitor
    sensor = Sensor.new(settings.sensor_pin)
    signal = MotionSignal.new(settings, settings.sensor_led ? motion_led : nil)
    runner.add_task("sensor", interval_ms: SENSOR_INTERVAL_MS, limit: SENSOR_LIMIT) do
      now = clock.now
      high = sensor.high?
      monitor.observe(now, high)
      signal.update(now, high)
    end
  end

  # The LED of Pico W, or nil if the WiFi chip does not run (another link)
  def motion_led
    return nil unless Object.const_defined?(:CYW43) && CYW43.initialized?
    CYW43::GPIO.new(CYW43::GPIO::LED_PIN)
  end

  # Show an error on the LED of Pico W until Ctrl-C
  def blink
    return unless Object.const_defined?(:CYW43)
    IoT::Blinker.new(CYW43::GPIO.new(CYW43::GPIO::LED_PIN)).blink_until_interrupt
  end
end
