class Mimomaru
  # The work of the main task. All access to the files and the network is here.
  #
  # connection: connected?, connect and sync_clock
  # sender: deliver(entry), which returns [HTTP status or nil, body]
  # clock: now (epoch seconds) and uptime (seconds)
  # memory: free_block (bytes)
  class App
    SAVE_INTERVAL = 600
    MEMORY_INTERVAL = 60
    # The limits for the watchdog, in seconds
    LIMIT = 120
    CONNECT_LIMIT = 300
    # Restart the device after this number of errors without a success
    MAX_ERRORS = 60

    attr_reader :monitor

    def initialize(settings, storage, heartbeat, connection, sender, clock, memory)
      @settings = settings
      @storage = storage
      @heartbeat = heartbeat
      @connection = connection
      @sender = sender
      @clock = clock
      @memory = memory
      @memory_at = 0
      @wifi_backoff = Backoff.new
      @was_connected = false
      @errors = 0
    end

    # Call this after the clock is set
    def start
      now = @clock.now
      date = @settings.date(now)
      saved = @storage.newest_record
      record = DayRecord.resume(saved, date, now)
      record.reboots += 1 if saved && saved["date"] == date
      @monitor = ActivityMonitor.new(@settings, record)
      @outbox = Outbox.new(@storage.outbox_file, Proc.new { Line.uuid(Random.urandom(16)) })
      @was_connected = @connection.connected?
      save
    end

    # One cycle. An error must not stop the watch, but a permanent error must
    # not stay hidden: it ends the main task, and the watchdog restarts the device.
    def cycle
      tick
      @errors = 0
    rescue => e
      @errors += 1
      puts "Error: #{e.class}: #{e.message}"
      @monitor.record.errors += 1
      raise e if MAX_ERRORS <= @errors
    end

    def tick
      @heartbeat.beat("main", @clock.uptime, LIMIT)
      date = @monitor.record.date
      now = @clock.now
      messages = @monitor.check(now)
      # Save the messages before the record. After a power failure between them,
      # the family can receive a message twice, but does not miss it.
      messages.each { |message| @outbox.add(message) }
      record = @monitor.record
      measure_memory(record)
      new_day = date != record.date
      save if new_day || 0 < messages.size || SAVE_INTERVAL <= now - @saved_at
      @storage.delete_old_records if new_day
      connected = keep_connection
      @connection.sync_clock if new_day && connected
      deliver if connected
    end

    # Connect to WiFi. Return true if the device is connected.
    def keep_connection
      if @connection.connected?
        @was_connected = true
        @wifi_backoff.reset
        return true
      end
      if @was_connected
        @was_connected = false
        @monitor.record.wifi_down += 1 if @monitor
      end
      return false unless @wifi_backoff.ready?(@clock.uptime)
      @heartbeat.beat("main", @clock.uptime, CONNECT_LIMIT)
      @connection.connect
      @heartbeat.beat("main", @clock.uptime, LIMIT)
      return true if @connection.connected?
      @wifi_backoff.fail(@clock.uptime)
      false
    end

    private

    def measure_memory(record)
      uptime = @clock.uptime
      return if uptime < @memory_at
      @memory_at = uptime + MEMORY_INTERVAL
      record.add_free_block(@memory.free_block)
    end

    def save
      @storage.save_record(@monitor.record)
      @saved_at = @clock.now
    end

    def deliver
      entry = @outbox.next_entry(@clock.now)
      return unless entry
      code, body = @sender.deliver(entry)
      result = Line.result(code, body)
      @monitor.record.send_errors += 1 if result != :ok
      @outbox.finish(entry, result, @clock.now)
    end
  end
end
