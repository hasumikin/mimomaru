class Mimomaru
  # The record of one day. The device saves it as log/YYYY-MM-DD.json.
  class DayRecord
    attr_reader :date, :started_at, :hours
    attr_accessor :last_motion  # epoch, or nil if there is no motion yet
    attr_accessor :alerted      # true after the alert for the current inactivity
    attr_accessor :unresolved   # epoch of an alert without a resume message, or nil
    attr_accessor :summary      # true after the daily summary
    attr_accessor :stuck        # true if the sensor output stayed HIGH too long
    attr_accessor :reboots, :wifi_down, :send_errors
    attr_accessor :errors       # number of exceptions in the main task
    attr_reader :free_block     # smallest value of the day in bytes, or nil

    # Return the record to use at startup.
    # saved is the Hash of the newest file, or nil if there is no file.
    def self.resume(saved, date, now)
      return self.new(date, now) unless saved.is_a?(Hash)
      if saved["date"] == date
        self.new(date, saved["started_at"] || now, saved)
      else
        self.new(date, now, { "unresolved" => saved["unresolved"] })
      end
    end

    def initialize(date, started_at, saved = {})
      @date = date
      @started_at = started_at
      @last_motion = saved["last_motion"]
      @hours = saved["hours"] || {}
      @alerted = saved["alerted"] || false
      @unresolved = saved["unresolved"]
      @summary = saved["summary"] || false
      @stuck = saved["stuck"] || false
      @reboots = saved["reboots"] || 0
      @wifi_down = saved["wifi_down"] || 0
      @send_errors = saved["send_errors"] || 0
      @errors = saved["errors"] || 0
      @free_block = saved["free_block"]
    end

    # The record of the next day takes over only the open alert.
    def next_day(date, now)
      DayRecord.new(date, now, { "unresolved" => @unresolved })
    end

    # Number of minutes with motion in the hour
    def minutes(hour)
      @hours[hour.to_s] || 0
    end

    def add_minute(hour)
      count = minutes(hour)
      @hours[hour.to_s] = count + 1 if count < 60
    end

    # bytes: the size of the largest free block of the RAM
    def add_free_block(bytes)
      @free_block = bytes if @free_block.nil? || bytes < @free_block
    end

    def to_h
      {
        "date" => @date,
        "started_at" => @started_at,
        "last_motion" => @last_motion,
        "hours" => @hours,
        "alerted" => @alerted,
        "unresolved" => @unresolved,
        "summary" => @summary,
        "stuck" => @stuck,
        "reboots" => @reboots,
        "wifi_down" => @wifi_down,
        "send_errors" => @send_errors,
        "errors" => @errors,
        "free_block" => @free_block
      }
    end
  end
end
