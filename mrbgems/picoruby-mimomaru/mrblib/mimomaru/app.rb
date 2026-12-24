class Mimomaru
  # The work of the main task. IoT::Runner calls tick once a second. All
  # access to the files and the network is here.
  class App
    SAVE_INTERVAL = 600
    MEMORY_INTERVAL = 60
    # The usual limit of the main task in seconds
    LIMIT = 120

    attr_reader :monitor

    # files: an IoT::DailyFiles for the records of the days
    # outbox_store: the store of the IoT::Outbox, such as an IoT::JsonFile
    # link, time_source, transport: the parts of the selected link
    # clock: an IoT::Clock. memory: an IoT::Memory. runner: an IoT::Runner.
    def initialize(settings, files, outbox_store, link, time_source, transport, clock, memory, runner)
      @settings = settings
      @files = files
      @outbox_store = outbox_store
      @time_source = time_source
      @transport = transport
      @clock = clock
      @memory = memory
      @runner = runner
      @memory_at = 0
      @monitor = nil
      app = self
      @keeper = IoT::LinkKeeper.new(link, clock, heartbeat: runner.heartbeat, limit: LIMIT) do
        monitor = app.monitor
        monitor.record.health.link_down += 1 if monitor
      end
    end

    # Connect and set the clock. Return true if the clock is valid.
    def sync_clock
      clock = @clock
      clock.sync(@time_source) if !clock.valid? && @keeper.keep
      clock.valid?
    end

    # Call this after the clock is set
    def start
      now = @clock.now
      date = @settings.date(now)
      saved = @files.newest
      yesterday = @settings.date(@settings.midnight(now) - 1)
      record = DayRecord.resume(saved, date, now, yesterday)
      record.health.reboots += 1 if saved.is_a?(Hash) && saved["date"] == date
      @monitor = ActivityMonitor.new(@settings, record)
      @outbox = IoT::Outbox.new(@outbox_store)
      save
    end

    # One cycle. IoT::Runner counts an error and goes on.
    def tick
      monitor = @monitor
      return if monitor.nil?
      date = monitor.record.date
      now = @clock.now
      messages = monitor.check(now)
      # Save the messages before the record. After a power failure between them,
      # the family can receive a message twice, but does not miss it.
      messages.each { |message| @outbox.add(message) }
      record = monitor.record
      measure_memory(record)
      new_day = date != record.date
      save if new_day || 0 < messages.size || SAVE_INTERVAL <= now - @saved_at
      @files.delete_old if new_day
      connected = @keeper.keep
      @clock.sync(@time_source) if new_day && connected
      deliver(record) if connected
    end

    private

    def measure_memory(record)
      uptime = @clock.uptime
      return if uptime < @memory_at
      @memory_at = uptime + MEMORY_INTERVAL
      record.health.add_free_block(@memory.free_block)
    end

    def save
      record = @monitor.record
      @files.save(record.date, record.to_h)
      @saved_at = @clock.now
    end

    def deliver(record)
      entry = @outbox.next_entry(@clock.now)
      return unless entry
      runner = @runner
      runner.beat(@transport.time_limit + LIMIT)
      result, detail = @transport.deliver(entry)
      runner.beat
      puts "LINE: #{entry["kind"]} #{result} #{detail}"
      record.health.send_errors += 1 if result != :ok
      @outbox.finish(entry, result, @clock.now)
    end
  end
end
