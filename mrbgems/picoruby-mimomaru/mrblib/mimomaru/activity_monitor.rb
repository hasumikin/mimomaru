class Mimomaru
  # Decides when to send a message. It does not use the clock, the files or the
  # network: the caller passes the time as epoch seconds.
  #
  # The sensor task calls observe. The main task calls check and reads record.
  class ActivityMonitor
    # The sensor holds its output for a few seconds. A longer HIGH is suspicious.
    STUCK_LIMIT = 30 * 60

    attr_reader :record

    def initialize(settings, record)
      @settings = settings
      @record = record
      @high_since = nil
      @last_minute = nil
    end

    # high: true if the sensor output is HIGH. The record keeps the motion of
    # all hours: the summary shows the night, and the resume message does not
    # wait for the log hours.
    def observe(now, high)
      unless high
        @high_since = nil
        return
      end
      record = @record
      high_since = (@high_since ||= now)
      record.stuck = true if STUCK_LIMIT <= now - high_since
      record.last_motion = now
      minute = now / 60
      if minute != @last_minute
        @last_minute = minute
        record.add_minute(@settings.hour(now))
      end
    end

    # Return the new messages, oldest first: [{ "kind", "at", "text" }, ...]
    def check(now)
      messages = []
      start_next_day(now)
      record = @record
      if resumed?
        messages << message("resume", record.last_motion, Report.resume(@settings, record))
        record.unresolved = nil
        record.alerted = false
      end
      if inactive?(now)
        messages << message("alert", now, Report.alert(@settings, record, now))
        record.unresolved = now
        record.alerted = true
      end
      if !record.summary && @settings.summarize_at <= @settings.second_of_day(now)
        messages << message("summary", now, Report.summary(@settings, record))
        record.summary = true
      end
      messages
    end

    private

    def start_next_day(now)
      date = @settings.date(now)
      return if date == @record.date
      # The device was on at midnight, so the new record starts there
      @record = @record.next_day(date, @settings.midnight(now))
    end

    # true if there is motion after the open alert
    def resumed?
      record = @record
      unresolved = record.unresolved
      last_motion = record.last_motion
      !unresolved.nil? && !last_motion.nil? && unresolved < last_motion
    end

    def inactive?(now)
      record = @record
      return false if record.alerted || !@settings.logging?(now)
      @settings.inactivity_limit < now - count_from(now)
    end

    # The inactivity counts from the latest of these times:
    # - the start of the log hours
    # - the start of the record (the device did not watch before it)
    # - the last motion
    def count_from(now)
      from = @settings.midnight(now) + @settings.start_at
      started_at = @record.started_at
      from = started_at if from < started_at
      last_motion = @record.last_motion
      from = last_motion if last_motion && from < last_motion
      from
    end

    def message(kind, at, text)
      { "kind" => kind, "at" => at, "text" => text }
    end
  end
end
