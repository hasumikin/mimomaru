class DayRecordTest < Picotest::Test
  def test_json_round_trip
    record = Mimomaru::DayRecord.new("2026-12-14", 1797174000)
    record.last_motion = 1797206400
    record.add_minute(9)
    record.alerted = true
    record.unresolved = 1797206500
    record.reboots = 2
    saved = JSON.parse(JSON.generate(record.to_h))
    loaded = Mimomaru::DayRecord.resume(saved, "2026-12-14", 1797210000)
    assert_equal(record.to_h, loaded.to_h)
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
    record.reboots = 1
    record.add_minute(9)
    following = record.next_day("2026-12-15", 100)
    assert_equal("2026-12-15", following.date)
    assert_equal(50, following.unresolved)
    assert_false(following.alerted)
    assert_false(following.summary)
    assert_equal(0, following.reboots)
    assert_equal({}, following.hours)
  end
end
