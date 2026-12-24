class Mimomaru
  # The record of one day. The device saves it as log/YYYY-MM-DD.json.
  class DayRecord
    # hours: the minutes with motion in each hour of the day, all 24 hours
    # hours_before: hours of the day before, for the night in the summary.
    #   Empty if the device did not record the day before.
    attr_reader :date, :started_at, :hours, :hours_before
    attr_accessor :last_motion  # epoch, or nil if there is no motion yet
    attr_accessor :alerted      # true after the alert for the current inactivity
    attr_accessor :unresolved   # epoch of an alert without a resume message, or nil
    attr_accessor :summary      # true after the daily summary
    attr_accessor :stuck        # true if the sensor output stayed HIGH too long
    # The counts of the device: reboots, link_down, send_errors, errors and
    # free_block. The file keeps them at the top level.
    attr_reader :health

    # Return the record to use at startup.
    # saved is the Hash of the newest file, or nil if there is no file.
    # yesterday: the date of the day before, such as "2026-12-13"
    def self.resume(saved, date, now, yesterday = nil)
      return self.new(date, now) unless saved.is_a?(Hash)
      if saved["date"] == date
        self.new(date, saved["started_at"] || now, saved)
      else
        carried = { "unresolved" => saved["unresolved"] }
        carried["hours_before"] = saved["hours"] if saved["date"] == yesterday
        self.new(date, now, carried)
      end
    end

    def initialize(date, started_at, saved = {})
      @date = date
      @started_at = started_at
      @last_motion = saved["last_motion"]
      @hours = saved["hours"] || {}
      @hours_before = saved["hours_before"] || {}
      @alerted = saved["alerted"] || false
      @unresolved = saved["unresolved"]
      @summary = saved["summary"] || false
      @stuck = saved["stuck"] || false
      @health = IoT::Health.new(saved)
    end

    # The record of the next day takes over the open alert and the hours.
    def next_day(date, now)
      DayRecord.new(date, now, { "unresolved" => @unresolved, "hours_before" => @hours })
    end

    # Number of minutes with motion in the hour
    def minutes(hour)
      @hours[hour.to_s] || 0
    end

    # Number of minutes with motion in the hour of the day before
    def minutes_before(hour)
      @hours_before[hour.to_s] || 0
    end

    def add_minute(hour)
      count = minutes(hour)
      @hours[hour.to_s] = count + 1 if count < 60
    end

    def to_h
      data = {
        "date" => @date,
        "started_at" => @started_at,
        "last_motion" => @last_motion,
        "hours" => @hours,
        "hours_before" => @hours_before,
        "alerted" => @alerted,
        "unresolved" => @unresolved,
        "summary" => @summary,
        "stuck" => @stuck
      }
      health = @health.to_h
      keys = health.keys
      i = 0
      while i < keys.size
        data[keys[i]] = health[keys[i]]
        i += 1
      end
      data
    end
  end
end
