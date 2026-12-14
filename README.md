# Mimomaru

Mimomaru is an IoT device that watches over an elderly parent who lives alone.
A motion sensor detects the activity of the parent.
The device sends a LINE message to the family when it detects no activity for a long time.

This document describes the design. The program is not complete.
The part that sends the messages to LINE is not tested with a real LINE account yet.

See [plan.md](plan.md) (Japanese) for the full specification and the open items.

## Features

- **Inactivity alert**: The device sends a message when it detects no motion for more than 2 hours between 09:00 and 22:00.
- **Resume message**: The device sends a message when it detects motion again after an alert.
- **Daily summary**: At 22:00, the device sends the activity of each hour and the state of the device.

If the daily summary does not arrive, the family knows that the device has a problem.
The cause can be a fault, a power failure, or a loss of the WiFi connection.

## Build

The firmware is R2P2 (the PicoRuby firmware) with Mimomaru built in.
PicoRuby is a submodule, so each commit of this repository names the PicoRuby commit that it needs.

You need CRuby, CMake, and the `arm-none-eabi` GCC toolchain.

1. Run `rake setup` to check out PicoRuby and the submodules that the build needs.
2. Run `rake firmware` to build the firmware. The UF2 file is in `build/firmware`.
3. Write the UF2 file to the Pico 2 W.
4. Copy `config.example.yml` to `/home/mimomaru/config.yml` on the device, and change the settings.
5. Copy `secret.example.yml` to `/home/mimomaru/secret.yml` on the device, and write the channel access token and the group ID.
6. Copy `ca.pem` to `/home/mimomaru/ca.pem` on the device.
7. Run `nmcli` in the shell of the device to set the WiFi network.
8. Change these items in `/etc/network/wifi.yml` on the device:

   ```yaml
   auto_connect: false
   retry_if_failed: false
   watchdog: true
   ```

9. Copy `app.rb` to `/home/app.rb` on the device. R2P2 runs this file at startup.

Mimomaru connects to WiFi and tries again after a failure, so R2P2 must not do this.
If `watchdog` is `false`, one attempt to connect can stop all tasks for 10 seconds.
This is longer than the watchdog period of Mimomaru (8 seconds), so the device restarts.

### Maintenance

Connect the device to a PC with USB, and open the serial console.

- Press Ctrl-C to stop Mimomaru. The shell starts after that.
- Press `s` in the first 2 seconds after the startup to skip Mimomaru. The console shows a prompt for this key.

### Tests and files

Run `rake test` to run the tests on PicoRuby. The first run builds PicoRuby for the PC.

| Path                         | Contents                                                |
|------------------------------|---------------------------------------------------------|
| `picoruby/`                  | PicoRuby (submodule)                                    |
| `mrbgems/picoruby-mimomaru/` | The program, as a gem of PicoRuby                       |
| `build_config/`              | The build configuration, which includes only the necessary gems |
| `app.rb`                     | The startup file. It loads the settings and runs `Mimomaru` |

## Architecture

### System

```
  Home of the parent                             Internet           Family
+----------------------------------------+    +-----------+    +------------+
|                                        |    |           |    |            |
|  +--------+  GPIO  +----------+  WiFi  |    |   LINE    |    | LINE group |
|  | SB412A |------->| Pico 2 W |--------+--->| Messaging |--->| (2 people) |
|  | (PIR)  |        |  (R2P2)  | HTTPS  |    |    API    |    |            |
|  +--------+        +----------+        |    |           |    |            |
|                         |              |    +-----------+    +------------+
|                         |        NTP   |    +-----------+
|                         +--------------+--->| NTP server|
|                                        |    +-----------+
+----------------------------------------+
```

The device calls the LINE Messaging API directly. There is no relay server.

### Software

The program runs on R2P2, the PicoRuby firmware. It has three tasks:

```
+-------------+  motion  +-----------------------+  HTTPS  +----------+
| Sensor task |--------->| Main task             |-------->| LINE API |
| (0.2 s)     |          | - inactivity check    |         +----------+
+-------------+          | - daily summary       |
                         | - retry of messages   |  files  +----------+
                         | - activity log        |<------->|  Flash   |
                         +-----------------------+         +----------+
                                     |
                                     | time of the last progress
                                     v
                         +-----------------------+  feed   +----------+
                         | Watchdog feeder task  |-------->| Watchdog |
                         +-----------------------+         +----------+
```

- **Sensor task**: Reads the sensor every 0.2 seconds. It continues to read while the main task waits for a response from a server.
  It stops while the device connects to WiFi (7 seconds at most).
- **Main task**: Checks for inactivity, writes the log, and sends the messages.
- **Watchdog feeder task**: Feeds the watchdog while the main task makes progress.
  If the main task makes no progress for 120 seconds, this task stops, and the watchdog restarts the device.

### Files on the flash memory

| File            | Contents                                                             |
|-----------------|----------------------------------------------------------------------|
| Configuration   | Time zone, log hours, time of the summary, and inactivity limit (YAML) |
| Daily log       | Last activity time and the activity of each hour. The device keeps 30 days |
| CA certificates | Five root certificates (PEM) that verify the LINE server             |

The device also stores the LINE channel access token.
Do not commit the token or the WiFi password to this repository.

### Messages

1. The main task decides to send a message.
2. The device verifies the certificate of the LINE server. If the verification fails, the device does not send the message.
3. If a temporary error occurs, the device sends the message again. The interval starts at 1 minute and increases to 10 minutes.
4. Each retry uses the same `X-Line-Retry-Key`, so the family does not receive the same message twice.

## Hardware

### Parts

| Part                | Quantity | Note                                        |
|---------------------|----------|---------------------------------------------|
| Raspberry Pi Pico 2 W | 1      |                                             |
| SB412A              | 1        | PIR motion sensor. The supply is 3.5 V to 12 V |
| USB power supply    | 1        | 5 V                                         |

### Wiring

```
                  Pico 2 W (top view)
                     +--[USB]--+
                   1 |         | 40  VBUS (5 V) ------------+
                   2 |         | 39                         |
                   3 |         | 38  GND -----------------+ |
                     :         :                          | |
                     :         :                          | |
                  20 |         | 21  GPIO16 <-----------+ | |
                     +---------+                        | | |
                                                        | | |
                  SB412A                                | | |
                     +---------+                        | | |
                     |         | 1  Power (3.5-12 V) ---|-|-+
               (lens)|         | 2  VOUT ---------------+ |
                     |         | 3  GND ------------------+
                     +---------+
```

| SB412A  | Pico 2 W        |
|---------|-----------------|
| Power   | VBUS (pin 40)   |
| VOUT    | GPIO16 (pin 21) |
| GND     | GND (pin 38)    |

- Connect the power pin to VBUS, not to 3V3. The sensor needs 3.5 V or more.
- Connect VOUT directly to GPIO16. The output is 3 V for motion and 0 V for no motion.
- Make sure that you do not exchange VBUS and VOUT. 5 V on GPIO16 can damage the Pico 2 W.

### How to read the sensor

On the A2 stepping of RP2350, GPIO16 can stay HIGH after the sensor output returns to LOW (erratum RP2350-E9).
To prevent this, keep the pin in `GPIO::HIGH_Z`, and change it to `GPIO::IN` only to read it:

```ruby
sensor = GPIO.new(16, GPIO::HIGH_Z)

while true
  sensor.setmode(GPIO::IN)
  motion = sensor.high?
  sensor.setmode(GPIO::HIGH_Z)
  puts "motion" if motion
  sleep_ms 200
end
```

Do not add a pull flag to `GPIO::IN`, and do not use an interrupt.
The sensor holds its output for 2 to 4 seconds, so an interval of 0.2 seconds does not miss a detection.

This code needs a PicoRuby version that includes [picoruby/picoruby#652](https://github.com/picoruby/picoruby/pull/652). The submodule includes it.

### Location

- Put the sensor where the parent always passes, such as the living room or the hallway.
- The detection range is less than 5 m, and the detection angle is 115 degrees or less.
- Do not put the sensor in direct sunlight or in the wind from an air conditioner or a heater.
- Do not put the sensor behind glass.
