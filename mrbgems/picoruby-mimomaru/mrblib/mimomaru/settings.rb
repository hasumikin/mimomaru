class Mimomaru
  # Settings from config.yml, and the conversion of epoch seconds to local time.
  class Settings
    LINKS = ["wifi", "cellular", "ble"]
    # The name of each link in the summary
    LINK_LABELS = { "wifi" => "WiFi", "cellular" => "モバイル通信", "ble" => "BLE" }
    # The GPIO of the sensor output when config.yml does not give it
    SENSOR_PIN = 16

    attr_reader :start_at, :stop_at, :summarize_at, :inactivity_limit
    # "wifi" (the default), "cellular" or "ble"
    attr_reader :link
    # The cellular section of config.yml, or nil
    attr_reader :cellular
    # The GPIO number of the sensor output
    attr_reader :sensor_pin
    # true (the default) if the LED shows each detection
    attr_reader :sensor_led

    # config: the Hash that YAML.load returns for config.yml
    def initialize(config)
      log = section(config, "log")
      notification = section(config, "notification")
      @local = IoT::LocalTime.new(parse_offset(config["TZ"]))
      @start_at = parse_time(log["start_at"], "log.start_at")
      @stop_at = parse_time(log["stop_at"], "log.stop_at")
      @summarize_at = parse_time(notification["summarize_at"], "notification.summarize_at")
      hours = notification["hours_no_activity"]
      unless (hours.is_a?(Integer) || hours.is_a?(Float)) && 0 < hours
        raise ArgumentError, "notification.hours_no_activity must be a positive number"
      end
      @inactivity_limit = (hours * 3600).to_i
      unless @start_at < @stop_at
        raise ArgumentError, "log.start_at must be earlier than log.stop_at"
      end
      if @summarize_at < @stop_at
        raise ArgumentError, "notification.summarize_at must not be earlier than log.stop_at"
      end
      @link = config["link"] || "wifi"
      raise ArgumentError, "link must be wifi, cellular or ble" unless LINKS.include?(@link)
      @cellular = @link == "cellular" ? parse_cellular(config) : nil
      # The sensor section is optional
      sensor = config["sensor"] || {}
      raise ArgumentError, "sensor must have the items pin and led" unless sensor.is_a?(Hash)
      @sensor_pin = parse_sensor_pin(sensor["pin"])
      @sensor_led = parse_sensor_led(sensor["led"])
    end

    def tz_offset
      @local.offset
    end

    def link_label
      LINK_LABELS[@link].to_s
    end

    # Seconds from the local midnight
    def second_of_day(epoch)
      @local.second_of_day(epoch)
    end

    # Epoch seconds of the local midnight
    def midnight(epoch)
      @local.midnight(epoch)
    end

    def hour(epoch)
      @local.hour(epoch)
    end

    # "2026-12-14"
    def date(epoch)
      @local.date(epoch)
    end

    # "9:05"
    def clock(epoch)
      @local.clock(epoch)
    end

    # true in the hours in which the device records the activity
    def logging?(epoch)
      second = second_of_day(epoch)
      @start_at <= second && second < @stop_at
    end

    private

    def section(config, name)
      value = config.is_a?(Hash) ? config[name] : nil
      raise ArgumentError, "#{name} is missing" unless value.is_a?(Hash)
      value
    end

    # "09:00" -> 32400
    def parse_time(text, name)
      seconds = IoT::LocalTime.parse_time(text)
      raise ArgumentError, "#{name} must be a quoted time such as \"09:00\"" if seconds.nil?
      seconds
    end

    # "+09:00" -> 32400
    def parse_offset(text)
      offset = IoT::LocalTime.parse_offset(text)
      raise ArgumentError, "TZ must be a quoted offset such as \"+09:00\"" if offset.nil?
      offset
    end

    # The UART of the Quectel module and the APN of the SIM
    def parse_cellular(config)
      cellular = section(config, "cellular")
      unless cellular["unit"].is_a?(String)
        raise ArgumentError, "cellular.unit must be the name of a UART unit such as \"RP2040_UART1\""
      end
      ["txd_pin", "rxd_pin"].each do |name|
        raise ArgumentError, "cellular.#{name} must be a number" unless cellular[name].is_a?(Integer)
      end
      cellular
    end

    def parse_sensor_pin(pin)
      return SENSOR_PIN if pin.nil?
      raise ArgumentError, "sensor.pin must be a GPIO number" unless pin.is_a?(Integer) && 0 <= pin
      pin
    end

    def parse_sensor_led(led)
      return true if led.nil?
      raise ArgumentError, "sensor.led must be true or false" unless led == true || led == false
      led
    end
  end
end
