class AppTest < Picotest::Test
  MIDNIGHT = 1797174000 # 2026-12-14 00:00:00 +09:00
  DAY = 86400
  DIR = "/tmp/mimomaru_app_test"
  UPTIME_BASE = 1797000000

  class FakeClock
    attr_accessor :now, :syncs

    def initialize
      @syncs = 0
    end

    def uptime
      @now - UPTIME_BASE
    end

    def valid?
      true
    end

    def sync(source)
      @syncs += 1
      true
    end
  end

  class FakeMemory
    attr_accessor :free_block
  end

  class FakeLink
    attr_accessor :connected, :works
    attr_reader :attempts

    def initialize
      @connected = true
      @works = true
      @attempts = 0
    end

    def name
      "fake"
    end

    def connected?
      @connected
    end

    def connect
      @attempts += 1
      @connected = @works
    end

    def time_limit
      10
    end
  end

  class FakeTransport
    attr_accessor :result
    attr_reader :sent

    def initialize
      @result = :ok
      @sent = []
    end

    def deliver(entry)
      @sent << entry
      [@result, "detail"]
    end

    def time_limit
      60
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
    @link = FakeLink.new
    @transport = FakeTransport.new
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
    @files = IoT::DailyFiles.new("#{DIR}/log")
    @runner = IoT::Runner.new(clock: @clock)
    @app = Mimomaru::App.new(@settings, @files, IoT::JsonFile.new("#{DIR}/outbox.json"),
      @link, nil, @transport, @clock, @memory, @runner)
    @app.start
  end

  def tick(now)
    @clock.now = now
    @app.tick
  end

  def kinds
    @transport.sent.map { |entry| entry["kind"] }
  end

  def health
    @app.monitor.record.health
  end

  def test_alert_and_resume
    tick(at(11, 0))
    assert_equal([], kinds)
    tick(at(11, 0, 1))
    @app.monitor.observe(at(11, 30), true)
    tick(at(11, 30, 1))
    assert_equal(["alert", "resume"], kinds)
  end

  def test_restart_keeps_the_state
    tick(at(11, 0, 1))
    boot(at(11, 1))
    tick(at(11, 1, 1))
    assert_equal(["alert"], kinds)
    assert_equal(1, health.reboots)
  end

  def test_retry_after_restart_uses_the_same_key
    @transport.result = :retry
    tick(at(11, 0, 1))
    assert_equal(1, health.send_errors)
    @transport.result = :ok
    boot(at(11, 0, 30))
    tick(at(11, 0, 31))
    tick(at(11, 0, 32))
    assert_equal(2, @transport.sent.size)
    assert_equal(@transport.sent[0]["key"], @transport.sent[1]["key"])
    assert_equal(36, @transport.sent[0]["key"].size)
  end

  def test_no_request_without_link
    @link.connected = false
    @link.works = false
    tick(at(11, 0, 1))
    tick(at(11, 0, 2))
    assert_equal([], kinds)
    assert_equal(1, @link.attempts)
    tick(at(11, 1, 1))
    assert_equal(2, @link.attempts)
    @link.works = true
    tick(at(11, 3, 1))
    assert_equal(["alert"], kinds)
  end

  def test_count_a_loss_of_the_link
    tick(at(10, 0))
    @link.connected = false
    @link.works = false
    tick(at(10, 0, 1))
    tick(at(10, 5))
    assert_equal(1, health.link_down)
  end

  def test_save_every_10_minutes
    @app.monitor.observe(at(9, 5), true)
    tick(at(8, 9, 59))
    assert_nil(@files.newest["last_motion"])
    tick(at(8, 10))
    assert_equal(at(9, 5), @files.newest["last_motion"])
  end

  def test_next_day
    tick(at(22, 0))
    tick(at(0, 0, 1, 1))
    assert_equal(["2026-12-14.json", "2026-12-15.json"], log_files)
    assert_equal(1, @clock.syncs)
    assert_equal("2026-12-15", @files.newest["date"])
  end

  def test_free_block
    tick(at(8, 0))
    assert_equal(1000, health.free_block)
    @memory.free_block = 700
    tick(at(8, 0, 59))
    assert_equal(1000, health.free_block)
    tick(at(8, 1))
    @memory.free_block = 900
    tick(at(8, 2))
    assert_equal(700, health.free_block)
    tick(at(8, 10))
    boot(at(8, 11))
    tick(at(8, 11))
    assert_equal(700, health.free_block)
    tick(at(0, 0, 1, 1))
    assert_equal(900, health.free_block)
  end

  def test_keep_30_files
    35.times do |i|
      day = i + 10
      File.open("#{DIR}/log/2026-01-#{day}.json", "w") { |f| f.write("{}") }
    end
    tick(at(22, 0))
    tick(at(0, 0, 1, 1))
    names = log_files
    assert_equal(30, names.size)
    assert_equal("2026-12-15.json", names[29])
  end

  def test_damaged_record
    File.open("#{DIR}/log/2026-12-14.json", "w") { |f| f.write('{"date":"20') }
    boot(at(8, 30))
    assert_equal(at(8, 30), @app.monitor.record.started_at)
  end

  def test_heartbeat_after_delivery
    heartbeat = @runner.heartbeat
    tick(at(11, 0, 1))
    assert_equal(["alert"], kinds)
    # The usual limit of the main task after the delivery
    uptime = at(11, 0, 1) - UPTIME_BASE
    assert(heartbeat.alive?(uptime + 120))
    assert_false(heartbeat.alive?(uptime + 121))
  end
end
