class Mimomaru
  # The classes in this file need the hardware. The tests do not use this file.

  # The output of SB412A on RP2350 A2. The input buffer is on only during a
  # read, because erratum RP2350-E9 can hold the pin HIGH.
  class Sensor
    def initialize(pin)
      @gpio = GPIO.new(pin, GPIO::HIGH_Z)
    end

    def high?
      gpio = @gpio
      gpio.setmode(GPIO::IN)
      value = gpio.high?
      gpio.setmode(GPIO::HIGH_Z)
      value
    end
  end
end
