class Mimomaru
  # Settings from config.yml, and the conversion of epoch seconds to local time.
  class Settings
    DAY = 86400

    attr_reader :tz_offset, :start_at, :stop_at, :summarize_at, :inactivity_limit

    # config: the Hash that YAML.load returns for config.yml
    def initialize(config)
      log = section(config, "log")
      notification = section(config, "notification")
      @tz_offset = parse_offset(config["TZ"])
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
    end

    # Seconds from the local midnight
    def second_of_day(epoch)
      (epoch + @tz_offset) % DAY
    end

    # Epoch seconds of the local midnight
    def midnight(epoch)
      epoch - second_of_day(epoch)
    end

    def hour(epoch)
      second_of_day(epoch) / 3600
    end

    # "2026-12-14"
    def date(epoch)
      Time.at(epoch + @tz_offset).utc.strftime("%Y-%m-%d")
    end

    # "9:05"
    def clock(epoch)
      second = second_of_day(epoch)
      minute = second / 60 % 60
      "#{second / 3600}:#{minute < 10 ? '0' : ''}#{minute}"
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
      minutes = parse_hhmm(text)
      if minutes.nil? || 24 * 60 <= minutes
        raise ArgumentError, "#{name} must be a quoted time such as \"09:00\""
      end
      minutes * 60
    end

    # "+09:00" -> 32400
    def parse_offset(text)
      sign = text.is_a?(String) ? text[0] : nil
      minutes = parse_hhmm(text[1, 5]) if sign == "+" || sign == "-"
      raise ArgumentError, "TZ must be a quoted offset such as \"+09:00\"" if minutes.nil?
      sign == "-" ? -minutes * 60 : minutes * 60
    end

    # "09:30" -> 570, or nil if the text is not HH:MM
    def parse_hhmm(text)
      return nil unless text.is_a?(String) && text.length == 5 && text[2] == ":"
      digits = "#{text[0, 2]}#{text[3, 2]}"
      i = 0
      while i < 4
        return nil unless "0123456789".include?(digits[i].to_s)
        i += 1
      end
      minute = digits[2, 2].to_i
      return nil if 59 < minute
      digits[0, 2].to_i * 60 + minute
    end
  end
end
