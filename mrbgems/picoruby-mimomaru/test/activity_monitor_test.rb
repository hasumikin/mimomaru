class ActivityMonitorTest< Picotest::Test
  MIDNIGHT = 1797174000 # 2026-12-14 00:00:00 +09:00
  DAY = 86400

  def setup
    @settings = Mimomaru::Settings.new({
      "TZ" => "+09:00",
      "log" => { "start_at" => "09:00", "stop_at" => "22:00" },
      "notification" => { "summarize_at" => "22:00", "hours_no_activity" => 2 }
    })
    start(at(0, 0))
  end

  # Epoch of the local time. day 1 is the next day.
  def at(hour, minute, second = 0, day = 0)
    MIDNIGHT + day * DAY + hour * 3600 + minute * 60 + second
  end

  def start(now, saved = nil)
    yesterday = @settings.date(@settings.midnight(now) - 1)
    record = Mimomaru::DayRecord.resume(saved, @settings.date(now), now, yesterday)
    @monitor = Mimomaru::ActivityMonitor.new(@settings, record)
  end

  # One detection: HIGH, then LOW
  def move(now)
    @monitor.observe(now, true)
    @monitor.observe(now + 3, false)
  end

  def kinds(now)
    @monitor.check(now).map { |m| m["kind"] }
  end

  def test_no_alert_at_the_limit
    assert_equal([], kinds(at(9, 0)))
    assert_equal([], kinds(at(11, 0)))
    assert_equal(["alert"], kinds(at(11, 0, 1)))
  end

  def test_alert_only_once
    assert_equal(["alert"], kinds(at(11, 1)))
    assert_equal([], kinds(at(11, 2)))
    assert_equal([], kinds(at(21, 59)))
  end

  def test_count_from_last_motion
    move(at(10, 30))
    assert_equal([], kinds(at(12, 30)))
    assert_equal(["alert"], kinds(at(12, 30, 1)))
  end

  # The record keeps the motion, but the inactivity counts from 09:00
  def test_motion_before_the_log_hours
    move(at(8, 59))
    assert_equal(at(8, 59), @monitor.record.last_motion)
    assert_equal(1, @monitor.record.minutes(8))
    assert_equal(["alert"], kinds(at(11, 0, 1)))
  end

  def test_motion_after_the_log_hours
    move(at(20, 30))
    assert_equal(["summary"], kinds(at(22, 0)))
    move(at(23, 30))
    assert_equal(1, @monitor.record.minutes(23))
    assert_equal([], kinds(at(23, 59)))
  end

  def test_resume_at_night
    move(at(19, 50))
    assert_equal(["alert"], kinds(at(21, 50, 1)))
    assert_equal(["summary"], kinds(at(22, 0)))
    move(at(23, 0))
    messages = @monitor.check(at(23, 0, 5))
    assert_equal(["resume"], messages.map { |m| m["kind"] })
    assert_equal(at(23, 0), messages[0]["at"])
    assert_equal([], kinds(at(23, 1)))
  end

  def test_no_alert_outside_the_log_hours
    move(at(20, 30))
    assert_equal(["summary"], kinds(at(22, 0)))
    assert_equal([], kinds(at(23, 59)))
  end

  def test_resume_and_second_alert
    assert_equal(["alert"], kinds(at(11, 1)))
    move(at(13, 0))
    messages = @monitor.check(at(13, 0, 5))
    assert_equal(1, messages.size)
    assert_equal("resume", messages[0]["kind"])
    assert_equal(at(13, 0), messages[0]["at"])
    assert_equal([], kinds(at(15, 0)))
    assert_equal(["alert"], kinds(at(15, 0, 1)))
  end

  def test_no_resume_without_alert
    move(at(9, 30))
    assert_equal([], kinds(at(9, 31)))
  end

  def test_next_day_resume
    assert_equal(["alert"], kinds(at(11, 1)))
    assert_equal(["summary"], kinds(at(22, 0)))
    assert_equal([], kinds(at(0, 0, 0, 1)))
    assert_equal("2026-12-15", @monitor.record.date)
    move(at(3, 0, 0, 1))
    assert_equal(["resume"], kinds(at(3, 0, 5, 1)))
    move(at(9, 10, 0, 1))
    assert_equal([], kinds(at(9, 10, 5, 1)))
  end

  def test_next_day_keeps_the_hours
    move(at(21, 0))
    move(at(23, 0))
    kinds(at(0, 0, 0, 1))
    record = @monitor.record
    assert_equal(1, record.minutes_before(21))
    assert_equal(1, record.minutes_before(23))
    assert_equal(0, record.minutes(23))
  end

  def test_next_day_alert_again
    kinds(at(11, 1))
    kinds(at(22, 0))
    assert_equal([], kinds(at(11, 0, 0, 1)))
    assert_equal(["alert"], kinds(at(11, 0, 1, 1)))
    move(at(12, 0, 0, 1))
    assert_equal(["resume"], kinds(at(12, 0, 5, 1)))
    assert_equal([], kinds(at(12, 1, 0, 1)))
  end

  def test_summary_only_once_a_day
    move(at(21, 0))
    assert_equal([], kinds(at(21, 59, 59)))
    assert_equal(["summary"], kinds(at(22, 0)))
    assert_equal([], kinds(at(22, 1)))
    move(at(9, 30, 0, 1))
    move(at(11, 0, 0, 1))
    move(at(21, 0, 0, 1))
    assert_equal(["summary"], kinds(at(22, 0, 0, 1)))
  end

  def test_first_start_in_the_afternoon
    start(at(15, 0))
    assert_equal([], kinds(at(15, 0)))
    assert_equal([], kinds(at(17, 0)))
    assert_equal(["alert"], kinds(at(17, 0, 1)))
  end

  def test_restart_on_the_same_day
    move(at(10, 0))
    start(at(10, 30), @monitor.record.to_h)
    assert_equal([], kinds(at(12, 0)))
    assert_equal(["alert"], kinds(at(12, 0, 1)))
    start(at(12, 5), @monitor.record.to_h)
    assert_equal([], kinds(at(12, 6)))
    move(at(12, 10))
    assert_equal(["resume"], kinds(at(12, 10, 5)))
  end

  def test_restart_after_the_summary
    kinds(at(22, 0))
    start(at(22, 10), @monitor.record.to_h)
    assert_equal([], kinds(at(22, 10)))
  end

  def test_restart_on_the_next_day
    kinds(at(11, 1))
    start(at(8, 0, 0, 1), @monitor.record.to_h)
    assert_nil(@monitor.record.last_motion)
    assert_equal({}, @monitor.record.hours)
    move(at(8, 5, 0, 1))
    assert_equal(["resume"], kinds(at(8, 5, 5, 1)))
  end

  def test_restart_on_the_next_day_keeps_the_hours
    move(at(23, 0))
    start(at(1, 0, 0, 1), @monitor.record.to_h)
    assert_equal(1, @monitor.record.minutes_before(23))
    # Two days later, the hours are not of the day before
    start(at(1, 0, 0, 2), @monitor.record.to_h)
    assert_equal({}, @monitor.record.hours_before)
  end

  def test_minutes_with_motion
    move(at(9, 0))
    move(at(9, 0, 30))
    move(at(9, 1))
    move(at(10, 59))
    record = @monitor.record
    assert_equal(2, record.minutes(9))
    assert_equal(1, record.minutes(10))
    assert_equal(0, record.minutes(11))
  end

  def test_minutes_have_a_limit
    record = @monitor.record
    70.times { record.add_minute(9) }
    assert_equal(60, record.minutes(9))
  end

  def test_stuck_sensor
    @monitor.observe(at(10, 0), true)
    @monitor.observe(at(10, 29, 59), true)
    assert_false(@monitor.record.stuck)
    @monitor.observe(at(10, 30), true)
    assert(@monitor.record.stuck)
  end

  def test_low_ends_the_stuck_count
    @monitor.observe(at(10, 0), true)
    @monitor.observe(at(10, 20), false)
    @monitor.observe(at(10, 21), true)
    @monitor.observe(at(10, 40), true)
    assert_false(@monitor.record.stuck)
  end
end
