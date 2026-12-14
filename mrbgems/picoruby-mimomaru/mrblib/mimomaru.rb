require "cyw43"
require "gpio"
require "json"
require "machine"
require "net/http"
require "net/ntp"
require "network"
require "picorubyvm"
require "random"
require "time"
require "watchdog"
require "yaml"

# Watches over a parent who lives alone:
#
#   Mimomaru.new(config).run
class Mimomaru
  SENSOR_PIN = 16
  SENSOR_LIMIT = 30
  WATCHDOG_MS = 8000

  # config: the Hash that YAML.load returns for config.yml
  # dir: the directory of secret.yml, ca.pem and the files that the device writes
  def initialize(config, dir: "/home/mimomaru")
    @config = config
    @dir = dir
  end

  # Return after Ctrl-C on the USB console
  def run
    begin
      settings = Settings.new(@config)
      storage = Storage.new(@dir)
    rescue => e
      puts "Cannot start: #{e.message}"
      blink
      return
    end

    @running = true
    @clock = DeviceClock.new
    @heartbeat = Heartbeat.new
    @connection = Connection.new
    sender = LineSender.new(@dir, Proc.new { Net::HTTP.new(LineSender::HOST, 443) })
    @app = App.new(settings, storage, @heartbeat, @connection, sender, @clock, Memory.new)

    # The shell stops a program on Ctrl-C without an exception, but it calls
    # this handler first
    Signal.trap(:INT) { stop }
    start_watchdog_task
    set_clock
    return unless @running
    @app.start
    start_sensor_task
    puts "Mimomaru started"
    while @running
      @app.cycle
      wait
    end
  end

  # Tell the tasks to end
  def stop
    return unless @running
    @running = false
    puts "Mimomaru stopped"
  end

  def running?
    @running
  end

  private

  # Nobody reads Ctrl-C for a program that started at boot, so read it here
  def wait
    sleep_ms 1000
    stop if Machine.poll_signal == :INT
  end

  def set_clock
    while @running && !@clock.valid?
      @heartbeat.beat("main", @clock.uptime, App::LIMIT)
      @connection.sync_clock if @app.keep_connection && !@clock.valid?
      wait
    end
  end

  def start_watchdog_task
    mimomaru = self
    clock = @clock
    heartbeat = @heartbeat
    heartbeat.beat("main", clock.uptime, App::LIMIT)
    Task.new(name: "watchdog") do
      stalled = nil
      while mimomaru.running? && stalled.nil?
        # Not feed: /bin/wifi_connect disables the watchdog
        Watchdog.enable(WATCHDOG_MS)
        sleep_ms 1000
        stalled = heartbeat.stalled(clock.uptime)
      end
      if mimomaru.running?
        puts "No progress: #{stalled}. The watchdog restarts the device"
      else
        Watchdog.disable
      end
    end
  end

  def start_sensor_task
    mimomaru = self
    clock = @clock
    heartbeat = @heartbeat
    monitor = @app.monitor
    sensor = Sensor.new(SENSOR_PIN)
    Task.new(name: "sensor") do
      while mimomaru.running?
        monitor.observe(clock.now, sensor.high?)
        heartbeat.beat("sensor", clock.uptime, SENSOR_LIMIT)
        sleep_ms 200
      end
    end
  end

  # Show a configuration error on the LED until Ctrl-C
  def blink
    led = CYW43::GPIO.new(CYW43::GPIO::LED_PIN)
    until Machine.poll_signal == :INT
      led.write(1)
      sleep_ms 100
      led.write(0)
      sleep_ms 100
    end
  end
end
