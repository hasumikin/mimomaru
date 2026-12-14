class Mimomaru
  # The classes in this file need the hardware. The tests do not use this file.

  # The output of SB412A on RP2350 A2. The input buffer is on only during a
  # read, because erratum RP2350-E9 can hold the pin HIGH.
  class Sensor
    def initialize(pin)
      @gpio = GPIO.new(pin, GPIO::HIGH_Z)
    end

    def high?
      gpio = @gpio
      gpio.setmode(GPIO::IN)
      value = gpio.high?
      gpio.setmode(GPIO::HIGH_Z)
      value
    end
  end

  class DeviceClock
    # The clock starts near 1970 after a reset
    FIRST_VALID = 1_790_000_000

    def now
      Time.now.to_i
    end

    def uptime
      Machine.uptime_us / 1_000_000
    end

    def valid?
      FIRST_VALID < now
    end
  end

  class Connection
    NTP_HOST = "pool.ntp.org"

    def connected?
      Network::WiFi.initialized? && Network::WiFi.link_connected?
    end

    # This script of R2P2 connects and sets the clock. It stops all tasks for
    # 7 seconds at most, and it disables the watchdog at the end. The watchdog
    # task enables the watchdog again.
    def connect
      ARGV.clear
      load "/bin/wifi_connect"
    rescue => e
      puts "WiFi error: #{e.message}"
    end

    def sync_clock
      time = Net::NTP.get(NTP_HOST, 123, 10)
      Machine.set_hwclock(time) if time.is_a?(Integer) && DeviceClock::FIRST_VALID < time
    rescue => e
      puts "NTP error: #{e.message}"
    end
  end

  # Shows a message on the console instead of LINE
  class ScreenSender
    def deliver(entry)
      puts "--- #{entry["kind"]} #{entry["key"]}"
      puts entry["text"]
      puts "---"
      [200, ""]
    end
  end
end
