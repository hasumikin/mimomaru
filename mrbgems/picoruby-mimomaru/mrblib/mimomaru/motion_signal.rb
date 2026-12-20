class Mimomaru
  # Shows each detection on the LED and on the console, for a check of the
  # wiring and the direction of the sensor. The sensor task calls update.
  class MotionSignal
    # led: an object with write(0 or 1), or nil for no LED
    def initialize(settings, led)
      @settings = settings
      @led = led
      @high = false
      @lit = false
    end

    # high: true if the sensor output is HIGH. The LED is on from the start of
    # a detection to the next call. The sensor holds its output for a few
    # seconds, but this shows it one time.
    def update(now, high)
      if high && !@high
        puts text(now)
        light(1)
      elsif @lit
        light(0)
      end
      @high = high
    end

    # "Motion 14:03:21"
    def text(now)
      second = @settings.second_of_day(now) % 60
      "Motion #{@settings.clock(now)}:#{second < 10 ? '0' : ''}#{second}"
    end

    private

    def light(value)
      led = @led
      return if led.nil?
      led.write(value)
      @lit = value == 1
    end
  end
end
