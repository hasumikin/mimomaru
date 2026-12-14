class AppTest < Picotest::Test
  MIDNIGHT = 1797174000 # 2026-12-14 00:00:00 +09:00
  DAY = 86400
  DIR = "/tmp/mimomaru_app_test"

  class FakeClock
    attr_accessor :now

    def uptime
      @now - 1797000000
    end
  end

  class FakeMemory
    attr_accessor :free_block
  end

  class FakeConnection
    attr_accessor :connected, :works, :attempts, :syncs

    def initialize
      @connected = true
      @works = true
      @attempts = 0
      @syncs = 0
    end

    def connected?
      @connected
    end

    def connect
      @attempts += 1
      @connected = @works
    end

    def sync_clock
      @syncs += 1
    end
  end

  class FakeSender
    attr_accessor :code, :sent

    def initialize
      @code = 200
      @sent = []
    end

    def deliver(entry)
      raise "broken" if @code == :error
      @sent << entry
      [@code, ""]
    end
  end

  def setup
    Dir.mkdir(DIR) unless Dir.exist?(DIR)
    clean
    @settings = Mimomaru::Settings.new({
      "TZ" => "+09:00",
      "log" => { "start_at" => "09:00", "stop_at" => "22:00" },
      "notification" => { "summarize_at" => "22:00", "hours_no_activity" => 2 }
    })
    @clock = FakeClock.new
    @connection = FakeConnection.new
    @sender = FakeSender.new
    @memory = FakeMemory.new
    @memory.free_block = 1000
    boot(at(8, 0))
  end

  def teardown
    clean
    Dir.unlink("#{DIR}/log")
    Dir.unlink(DIR)
  end

  def clean
    File.unlink("#{DIR}/outbox.json") if File.exist?("#{DIR}/outbox.json")
    log_files.each { |name| File.unlink("#{DIR}/log/#{name}") }
  end

  def log_files
    names = []
    return names unless Dir.exist?("#{DIR}/log")
    dir = Dir.open("#{DIR}/log")
    while name = dir.read
      names << name if name.end_with?(".json")
    end
    dir.close
    names.sort
  end

  def at(hour, minute, second = 0, day = 0)
    MIDNIGHT + day * DAY + hour * 3600 + minute * 60 + second
  end

  def boot(now)
    @clock.now = now
    @storage = Mimomaru::Storage.new(DIR)
    @heartbeat = Mimomaru::Heartbeat.new
    @app = Mimomaru::App.new(@settings, @storage, @heartbeat, @connection, @sender, @clock, @memory)
    @app.start
  end

  def cycle(now)
    @clock.now = now
    @app.cycle
  end

  def kinds
    @sender.sent.map { |entry| entry["kind"] }
  end

  def test_alert_and_resume
    cycle(at(11, 0))
    assert_equal([], kinds)
    cycle(at(11, 0, 1))
    @app.monitor.observe(at(11, 30), true)
    cycle(at(11, 30, 1))
    assert_equal(["alert", "resume"], kinds)
    assert_equal(0, @app.monitor.record.errors)
  end

  def test_restart_keeps_the_state
    cycle(at(11, 0, 1))
    boot(at(11, 1))
    cycle(at(11, 1, 1))
    assert_equal(["alert"], kinds)
    assert_equal(1, @app.monitor.record.reboots)
  end

  def test_retry_after_restart_uses_the_same_key
    @sender.code = nil
    cycle(at(11, 0, 1))
    assert_equal(1, @app.monitor.record.send_errors)
    @sender.code = 200
    boot(at(11, 0, 30))
    cycle(at(11, 0, 31))
    cycle(at(11, 0, 32))
    assert_equal(2, @sender.sent.size)
    assert_equal(@sender.sent[0]["key"], @sender.sent[1]["key"])
  end

  def test_no_request_without_wifi
    @connection.connected = false
    @connection.works = false
    cycle(at(11, 0, 1))
    cycle(at(11, 0, 2))
    assert_equal([], kinds)
    assert_equal(1, @connection.attempts)
    assert_equal(1, @app.monitor.record.wifi_down)
    cycle(at(11, 1, 1))
    assert_equal(2, @connection.attempts)
    @connection.works = true
    cycle(at(11, 3, 1))
    assert_equal(["alert"], kinds)
    assert_equal(1, @app.monitor.record.wifi_down)
  end

  def test_save_every_10_minutes
    @app.monitor.observe(at(9, 5), true)
    cycle(at(8, 9, 59))
    assert_nil(@storage.newest_record["last_motion"])
    cycle(at(8, 10))
    assert_equal(at(9, 5), @storage.newest_record["last_motion"])
  end

  def test_next_day
    cycle(at(22, 0))
    cycle(at(0, 0, 1, 1))
    assert_equal(["2026-12-14.json", "2026-12-15.json"], log_files)
    assert_equal(1, @connection.syncs)
    assert_equal("2026-12-15", @storage.newest_record["date"])
  end

  def test_free_block
    cycle(at(8, 0))
    assert_equal(1000, @app.monitor.record.free_block)
    @memory.free_block = 700
    cycle(at(8, 0, 59))
    assert_equal(1000, @app.monitor.record.free_block)
    cycle(at(8, 1))
    @memory.free_block = 900
    cycle(at(8, 2))
    assert_equal(700, @app.monitor.record.free_block)
    cycle(at(8, 10))
    boot(at(8, 11))
    cycle(at(8, 11))
    assert_equal(700, @app.monitor.record.free_block)
    cycle(at(0, 0, 1, 1))
    assert_equal(900, @app.monitor.record.free_block)
  end

  def test_keep_30_files
    35.times do |i|
      day = i + 10
      File.open("#{DIR}/log/2026-01-#{day}.json", "w") { |f| f.write("{}") }
    end
    @storage.delete_old_records
    names = log_files
    assert_equal(30, names.size)
    assert_equal("2026-12-14.json", names[29])
    assert_equal("2026-01-16.json", names[0])
  end

  def test_damaged_record
    File.open("#{DIR}/log/2026-12-14.json", "w") { |f| f.write('{"date":"20') }
    assert_nil(@storage.newest_record)
    boot(at(8, 30))
    assert_equal(at(8, 30), @app.monitor.record.started_at)
  end

  def test_error_does_not_stop_the_cycle
    @sender.code = :error
    cycle(at(11, 0, 1))
    assert_equal(1, @app.monitor.record.errors)
    @sender.code = 200
    cycle(at(11, 0, 2))
    assert_equal(["alert"], kinds)
  end

  def test_permanent_error_ends_the_main_task
    @sender.code = :error
    59.times { |i| cycle(at(11, 0, i + 1)) }
    assert_raise(RuntimeError) { cycle(at(11, 1)) }
  end

  def test_heartbeat
    cycle(at(10, 0))
    assert(@heartbeat.alive?(at(10, 2) - 1797000000))
    assert_false(@heartbeat.alive?(at(10, 2, 1) - 1797000000))
  end
end
