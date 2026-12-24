class ReportTest < Picotest::Test
  MIDNIGHT = 1797174000 # 2026-12-14 00:00:00 +09:00

  def setup
    @settings = Mimomaru::Settings.new({
      "TZ" => "+09:00",
      "log" => { "start_at" => "09:00", "stop_at" => "12:00" },
      "notification" => { "summarize_at" => "22:00", "hours_no_activity" => 2 }
    })
    @record = Mimomaru::DayRecord.new("2026-12-14", MIDNIGHT)
  end

  def test_alert_without_motion
    expected = "【みもまる】動きがありません\n" +
      "12月14日 11:00の時点で、2時間を超えて動きがありません。\n" +
      "今日はまだ動きがありません。"
    assert_equal(expected, Mimomaru::Report.alert(@settings, @record, MIDNIGHT + 11 * 3600 + 1))
  end

  def test_alert_that_continues
    @record.unresolved = MIDNIGHT - 3600
    text = Mimomaru::Report.alert(@settings, @record, MIDNIGHT + 11 * 3600 + 1)
    assert(text.end_with?("前回の無活動の通知から、動きがないままです。"))
  end

  def test_resume
    @record.last_motion = MIDNIGHT + 9 * 3600 + 300
    expected = "【みもまる】活動を再開しました\n12月14日 9:05に動きがありました。"
    assert_equal(expected, Mimomaru::Report.resume(@settings, @record))
  end

  def test_summary
    @record.last_motion = MIDNIGHT + 10 * 3600 + 1800
    @record.add_minute(9)
    @record.add_minute(10)
    @record.add_minute(10)
    @record.health.link_down = 1
    expected = [
      "【みもまる】12月14日のまとめ",
      "最後の動き: 10:30",
      "前の晩（12:00〜9:00）の動き: なし",
      "動きがあった時間（分）",
      "9時台: 1",
      "10時台: 2",
      "11時台: 0",
      "再起動: 0回",
      "WiFiの切断: 1回",
      "送信の失敗: 0回"
    ].join("\n")
    assert_equal(expected, Mimomaru::Report.summary(@settings, @record))
  end

  def test_summary_with_the_night
    saved = { "date" => "2026-12-13", "hours" => { "11" => 5, "12" => 1, "23" => 2 } }
    record = Mimomaru::DayRecord.resume(saved, "2026-12-14", MIDNIGHT, "2026-12-13")
    record.add_minute(5)
    record.add_minute(9)
    expected = [
      "【みもまる】12月14日のまとめ",
      "今日はまだ動きがありません。",
      "前の晩（12:00〜9:00）の動き（分）",
      "12時台: 1",
      "23時台: 2",
      "5時台: 1",
      "動きがあった時間（分）",
      "9時台: 1",
      "10時台: 0",
      "11時台: 0",
      "再起動: 0回",
      "WiFiの切断: 0回",
      "送信の失敗: 0回"
    ].join("\n")
    assert_equal(expected, Mimomaru::Report.summary(@settings, record))
  end

  # An hour that is partly in the log hours is in the list of the day
  def test_summary_with_a_partial_hour
    settings = Mimomaru::Settings.new({
      "TZ" => "+09:00",
      "log" => { "start_at" => "08:30", "stop_at" => "21:30" },
      "notification" => { "summarize_at" => "22:00", "hours_no_activity" => 2 }
    })
    saved = { "date" => "2026-12-13", "hours" => { "21" => 5, "22" => 1 } }
    record = Mimomaru::DayRecord.resume(saved, "2026-12-14", MIDNIGHT, "2026-12-13")
    record.add_minute(7)
    record.add_minute(8)
    text = Mimomaru::Report.summary(settings, record)
    assert(text.include?("\n前の晩（21:30〜8:30）の動き（分）\n22時台: 1\n7時台: 1\n動きがあった時間（分）\n8時台: 1\n"))
  end

  def test_summary_after_a_start_at_night
    record = Mimomaru::DayRecord.new("2026-12-14", MIDNIGHT + 3 * 3600)
    text = Mimomaru::Report.summary(@settings, record)
    assert(text.include?("\n前の晩（12:00〜9:00）の動き: なし\n"))
    assert(text.include?("\n記録の開始: 3:00\n"))
  end

  def test_summary_starts_at_the_start_of_the_record
    record = Mimomaru::DayRecord.new("2026-12-14", MIDNIGHT + 10 * 3600 + 2820)
    record.add_minute(10)
    expected = [
      "【みもまる】12月14日のまとめ",
      "今日はまだ動きがありません。",
      "動きがあった時間（分）",
      "10時台: 1",
      "11時台: 0",
      "記録の開始: 10:47",
      "再起動: 0回",
      "WiFiの切断: 0回",
      "送信の失敗: 0回"
    ].join("\n")
    assert_equal(expected, Mimomaru::Report.summary(@settings, record))
  end

  def test_summary_without_log_hours
    record = Mimomaru::DayRecord.new("2026-12-14", MIDNIGHT + 15 * 3600)
    text = Mimomaru::Report.summary(@settings, record)
    assert_equal(false, text.include?("動きがあった時間"))
    assert_equal(false, text.include?("時台"))
  end

  def test_summary_names_the_link
    settings = Mimomaru::Settings.new({
      "TZ" => "+09:00",
      "log" => { "start_at" => "09:00", "stop_at" => "12:00" },
      "notification" => { "summarize_at" => "22:00", "hours_no_activity" => 2 },
      "link" => "cellular",
      "cellular" => { "unit" => "RP2040_UART1", "txd_pin" => 8, "rxd_pin" => 9 }
    })
    @record.health.link_down = 2
    assert(Mimomaru::Report.summary(settings, @record).include?("\nモバイル通信の切断: 2回\n"))
  end

  def test_summary_with_problems
    record = Mimomaru::DayRecord.new("2026-12-04", MIDNIGHT + 15 * 3600)
    record.unresolved = MIDNIGHT
    record.stuck = true
    text = Mimomaru::Report.summary(@settings, record)
    assert(text.start_with?("【みもまる】12月4日のまとめ\n無活動が続いています。\n"))
    assert(text.include?("記録の開始: 15:00"))
    assert(text.include?("センサの信号が長時間変わりませんでした。"))
  end
end
