class MotionSignalTest < Picotest::Test
  MIDNIGHT = 1797174000 # 2026-12-14 00:00:00 +09:00

  class FakeLed
    attr_reader :values

    def initialize
      @values = []
    end

    def write(value)
      @values << value
    end
  end

  def setup
    @settings = Mimomaru::Settings.new({
      "TZ" => "+09:00",
      "log" => { "start_at" => "09:00", "stop_at" => "22:00" },
      "notification" => { "summarize_at" => "22:00", "hours_no_activity" => 2 }
    })
    @led = FakeLed.new
    @signal = Mimomaru::MotionSignal.new(@settings, @led)
  end

  def update(*highs)
    highs.each { |high| @signal.update(MIDNIGHT, high) }
  end

  def test_no_motion
    update(false, false)
    assert_equal([], @led.values)
  end

  def test_one_flash_for_one_detection
    update(false, true, true, true, false, false)
    assert_equal([1, 0], @led.values)
  end

  def test_short_detection
    update(true, false, false)
    assert_equal([1, 0], @led.values)
  end

  def test_flash_again_after_low
    update(true, true, false, true, true)
    assert_equal([1, 0, 1, 0], @led.values)
  end

  def test_without_led
    signal = Mimomaru::MotionSignal.new(@settings, nil)
    signal.update(MIDNIGHT, true)
    signal.update(MIDNIGHT, false)
    assert_equal([], @led.values)
  end

  def test_text
    assert_equal("Motion 14:03:21", @signal.text(MIDNIGHT + 14 * 3600 + 3 * 60 + 21))
    assert_equal("Motion 9:05:07", @signal.text(MIDNIGHT + 9 * 3600 + 5 * 60 + 7))
  end
end
