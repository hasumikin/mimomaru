class DayRecordTest < Picotest::Test
  def test_json_round_trip
    record = Mimomaru::DayRecord.new("2026-12-14", 1797174000)
    record.last_motion = 1797206400
    record.add_minute(9)
    record = Mimomaru::DayRecord.resume(record.to_h.merge("hours_before" => { "23" => 2 }), "2026-12-14", 0)
    record.alerted = true
    record.unresolved = 1797206500
    record.health.reboots = 2
    record.health.link_down = 1
    record.health.add_free_block(150000)
    saved = JSON.parse(JSON.generate(record.to_h))
    loaded = Mimomaru::DayRecord.resume(saved, "2026-12-14", 1797210000)
    assert_equal(record.to_h, loaded.to_h)
    assert_equal(150000, loaded.health.free_block)
  end

  # The file keeps the counts of the device at the top level
  def test_flat_keys
    record = Mimomaru::DayRecord.new("2026-12-14", 1797174000)
    record.health.send_errors = 3
    data = record.to_h
    assert_equal(3, data["send_errors"])
    assert_equal("2026-12-14", data["date"])
    assert_nil(data["health"])
  end

  # A file of the version before picoruby-iot has wifi_down
  def test_old_file
    saved = { "date" => "2026-12-14", "started_at" => 5, "reboots" => 1, "wifi_down" => 2 }
    record = Mimomaru::DayRecord.resume(saved, "2026-12-14", 100)
    assert_equal(1, record.health.reboots)
    assert_equal(0, record.health.link_down)
    assert_nil(record.to_h["wifi_down"])
  end

  def test_no_file
    record = Mimomaru::DayRecord.resume(nil, "2026-12-14", 100)
    assert_equal("2026-12-14", record.date)
    assert_equal(100, record.started_at)
    assert_nil(record.unresolved)
  end

  def test_next_day
    record = Mimomaru::DayRecord.new("2026-12-14", 0)
    record.alerted = true
    record.unresolved = 50
    record.summary = true
    record.health.reboots = 1
    record.add_minute(9)
    following = record.next_day("2026-12-15", 100)
    assert_equal("2026-12-15", following.date)
    assert_equal(50, following.unresolved)
    assert_false(following.alerted)
    assert_false(following.summary)
    assert_equal(0, following.health.reboots)
    assert_equal({}, following.hours)
    assert_equal(1, following.minutes_before(9))
    assert_equal(0, following.minutes_before(10))
  end

  def test_resume_on_the_next_day
    saved = { "date" => "2026-12-14", "hours" => { "23" => 4 }, "unresolved" => 50 }
    record = Mimomaru::DayRecord.resume(saved, "2026-12-15", 100, "2026-12-14")
    assert_equal(4, record.minutes_before(23))
    assert_equal(50, record.unresolved)
    saved["hours_before"] = { "22" => 1 }
    record = Mimomaru::DayRecord.resume(saved, "2026-12-16", 100, "2026-12-15")
    assert_equal({}, record.hours_before)
    assert_equal(50, record.unresolved)
  end
end
