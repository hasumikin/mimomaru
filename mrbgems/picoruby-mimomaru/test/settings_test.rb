class SettingsTest < Picotest::Test
  def config
    {
      "TZ" => "+09:00",
      "log" => { "start_at" => "09:00", "stop_at" => "22:00" },
      "notification" => { "summarize_at" => "22:00", "hours_no_activity" => 2 }
    }
  end

  def test_parse
    settings = Mimomaru::Settings.new(config)
    assert_equal(9 * 3600, settings.tz_offset)
    assert_equal(9 * 3600, settings.start_at)
    assert_equal(22 * 3600, settings.stop_at)
    assert_equal(22 * 3600, settings.summarize_at)
    assert_equal(7200, settings.inactivity_limit)
  end

  def test_yaml
    text = "TZ: \"+09:00\"\nlog:\n  start_at: \"09:00\"\n  stop_at:  \"22:00\"\n" +
      "notification:\n  summarize_at: \"22:00\"\n  hours_no_activity: 2\n"
    settings = Mimomaru::Settings.new(YAML.load(text))
    assert_equal(7200, settings.inactivity_limit)
    assert_equal(32400, settings.start_at)
  end

  def test_fraction_of_hour
    c = config
    c["notification"]["hours_no_activity"] = 1.5
    assert_equal(5400, Mimomaru::Settings.new(c).inactivity_limit)
  end

  def test_local_time
    settings = Mimomaru::Settings.new(config)
    epoch = 1797174305 # 2026-12-14 00:05:05 +09:00
    assert_equal("2026-12-14", settings.date(epoch))
    assert_equal("2026-12-13", settings.date(epoch - 306))
    assert_equal("0:05", settings.clock(epoch))
    assert_equal(0, settings.hour(epoch))
    assert_equal(epoch - 305, settings.midnight(epoch))
  end

  def test_negative_offset
    c = config
    c["TZ"] = "-03:30"
    settings = Mimomaru::Settings.new(c)
    assert_equal(-12600, settings.tz_offset)
    assert_equal("2026-12-13", settings.date(1797174305))
    assert_equal("11:35", settings.clock(1797174305))
  end

  def test_logging_hours
    settings = Mimomaru::Settings.new(config)
    midnight = 1797174000
    assert_false(settings.logging?(midnight + 9 * 3600 - 1))
    assert(settings.logging?(midnight + 9 * 3600))
    assert(settings.logging?(midnight + 22 * 3600 - 1))
    assert_false(settings.logging?(midnight + 22 * 3600))
  end

  def test_invalid_time
    # 32400 is the value that some YAML parsers give for an unquoted 09:00
    [32400, nil, "9:00", "24:00", "09:60", "ab:cd", "09:00:00"].each do |value|
      c = config
      c["log"]["start_at"] = value
      assert_raise(ArgumentError) { Mimomaru::Settings.new(c) }
    end
  end

  def test_invalid_offset
    [nil, 540, "09:00", "Asia/Tokyo", "+9:00"].each do |value|
      c = config
      c["TZ"] = value
      assert_raise(ArgumentError) { Mimomaru::Settings.new(c) }
    end
  end

  def test_invalid_limit
    [nil, 0, -1, "2"].each do |value|
      c = config
      c["notification"]["hours_no_activity"] = value
      assert_raise(ArgumentError) { Mimomaru::Settings.new(c) }
    end
  end

  def test_invalid_order
    c = config
    c["log"]["stop_at"] = "08:00"
    assert_raise(ArgumentError) { Mimomaru::Settings.new(c) }
    c = config
    c["notification"]["summarize_at"] = "21:59"
    assert_raise(ArgumentError) { Mimomaru::Settings.new(c) }
  end

  def test_link
    settings = Mimomaru::Settings.new(config)
    assert_equal("wifi", settings.link)
    assert_equal("WiFi", settings.link_label)
    assert_nil(settings.cellular)
    c = config
    c["link"] = "ble"
    assert_equal("BLE", Mimomaru::Settings.new(c).link_label)
    c["link"] = "lora"
    assert_raise(ArgumentError) { Mimomaru::Settings.new(c) }
  end

  def test_cellular
    c = config
    c["link"] = "cellular"
    c["cellular"] = { "unit" => "RP2040_UART1", "txd_pin" => 8, "rxd_pin" => 9, "apn" => "SORACOM.IO" }
    settings = Mimomaru::Settings.new(c)
    assert_equal("モバイル通信", settings.link_label)
    assert_equal("SORACOM.IO", settings.cellular["apn"])
    c["cellular"] = { "unit" => "RP2040_UART1", "txd_pin" => "8", "rxd_pin" => 9 }
    assert_raise(ArgumentError) { Mimomaru::Settings.new(c) }
    c.delete("cellular")
    assert_raise(ArgumentError) { Mimomaru::Settings.new(c) }
  end

  def test_sensor_pin
    assert_equal(16, Mimomaru::Settings.new(config).sensor_pin)
    c = config
    c["sensor"] = { "pin" => 22 }
    assert_equal(22, Mimomaru::Settings.new(c).sensor_pin)
    c["sensor"] = { "pin" => 0 }
    assert_equal(0, Mimomaru::Settings.new(c).sensor_pin)
    c["sensor"] = {}
    assert_equal(16, Mimomaru::Settings.new(c).sensor_pin)
    ["16", -1, 1.5].each do |pin|
      c["sensor"] = { "pin" => pin }
      assert_raise(ArgumentError) { Mimomaru::Settings.new(c) }
    end
    c["sensor"] = 16
    assert_raise(ArgumentError) { Mimomaru::Settings.new(c) }
  end

  def test_sensor_led
    assert_equal(true, Mimomaru::Settings.new(config).sensor_led)
    c = config
    c["sensor"] = { "pin" => 22 }
    assert_equal(true, Mimomaru::Settings.new(c).sensor_led)
    c["sensor"] = { "led" => false }
    settings = Mimomaru::Settings.new(c)
    assert_equal(false, settings.sensor_led)
    assert_equal(16, settings.sensor_pin)
    ["false", 0].each do |led|
      c["sensor"] = { "led" => led }
      assert_raise(ArgumentError) { Mimomaru::Settings.new(c) }
    end
  end

  def test_iot_version
    assert_nil(Mimomaru.iot_problem(1))
    assert_equal("picoruby-iot version 2 is not supported (need 1)", Mimomaru.iot_problem(2))
    assert_nil(Mimomaru.iot_problem(IoT::VERSION))
  end

  def test_missing_section
    assert_raise(ArgumentError) { Mimomaru::Settings.new(nil) }
    assert_raise(ArgumentError) { Mimomaru::Settings.new({ "TZ" => "+09:00" }) }
  end
end
