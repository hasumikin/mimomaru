# Mimomaru

Mimomaru is an IoT device that watches over an elderly parent who lives alone.
A motion sensor detects the activity of the parent.
The device sends a LINE message to the family when it detects no activity for a long time.

The program works on the device and sends messages to LINE.
A test of long operation is not complete yet.

See [plan.md](plan.md) (Japanese) for the full specification and the open items.

Mimomaru uses picoruby-iot, a gem of PicoRuby, for the parts that any IoT device needs.
Mimomaru works with `IoT::VERSION` 1 only.
With another version, Mimomaru does not start, and the LED blinks.

## Features

- **Inactivity alert**: The device sends a message when it detects no motion for more than 2 hours between 09:00 and 22:00.
- **Resume message**: The device sends a message when it detects motion again after an alert. It sends the message at once, also at night.
- **Daily summary**: At 22:00, the device sends the activity of each hour and the state of the device.
  The summary also shows the activity of the night before, from 22:00 to 09:00.

If the daily summary does not arrive, the family knows that the device has a problem.
The cause can be a fault, a power failure, or a loss of the WiFi connection.

## Build

The firmware is R2P2 (the PicoRuby firmware) with Mimomaru built in.
PicoRuby is a submodule, so each commit of this repository names the PicoRuby commit that it needs.

You need CRuby, CMake, and the `arm-none-eabi` GCC toolchain.

1. Run `rake setup` to check out PicoRuby and the submodules that the build needs.
2. Run `rake firmware` to build the firmware. The UF2 file is in `build/firmware`.
3. Hold the BOOTSEL button of the Pico 2 W, and connect it to the PC with USB. A USB drive appears.
4. Copy the UF2 file to the drive. The device restarts with the new firmware.
5. Open the serial console of the device (`/dev/ttyACM0` on Linux). The shell of R2P2 starts.
6. Run `nmcli` in the shell to set the WiFi network. Answer `n` to "Auto Connect?", "Retry if failed?", and "Use Watchdog?".
7. Run `mkdir /home/mimomaru` in the shell.
8. Copy `config.example.yml` to `config.yml` on the PC, and change the settings.
9. Copy `secret.example.yml` to `secret.yml` on the PC, and write the channel access token and the group ID. See [LINE](#line).
10. Copy the files to the device. See [Copy the files](#copy-the-files).
11. Connect the USB cable again to restart the device, and open the serial console.
12. Make sure that the console shows "Mimomaru started".

Mimomaru reads the network and the password from `/etc/network/wifi.yml`.
It connects to WiFi and tries again after a failure, so R2P2 must not do this.
One attempt stops all tasks for 7 seconds at most.
This is shorter than the watchdog period (8 seconds).
Mimomaru does not use `retry_if_failed` and `watchdog` in the file.

### Copy the files

PicoRuby has a tool that sends a file to the shell of R2P2. The tool runs on PicoRuby for the PC.

1. Run `rake test` one time. It builds PicoRuby for the PC.
2. Make sure that the shell of the device shows its prompt.
3. Close the serial console. The tool needs the same port.
4. Run these commands on the PC. Copy `app.rb` last, because R2P2 runs `/home/app.rb` at startup.

   ```sh
   put() {
     picoruby/build/picoruby-test/bin/picoruby \
       picoruby/mrbgems/picoruby-picomodem/tools/picomodem.rb \
       -d /dev/ttyACM0 put "$1" "$2"
   }
   put config.yml /home/mimomaru/config.yml
   put secret.yml /home/mimomaru/secret.yml
   put ca.pem /home/mimomaru/ca.pem
   put app.rb /home/app.rb
   ```

The tool shows one `put` line for each file that it copies correctly.

### LINE

Mimomaru sends the messages to a LINE group through a LINE Official Account.
Do these steps one time:

1. Make a LINE Official Account. Use a personal LINE account or an email address for the business ID.
2. In LINE Official Account Manager, enable the Messaging API. You cannot change the provider after this step.
3. In the LINE Developers Console, open the "Messaging API" tab. Allow the account to join group chats. This setting is off at first.
4. On the same tab, issue a long-lived channel access token. Write it in `token` of `secret.yml`.
5. Make a temporary URL on a service that shows the requests it receives, such as webhook.site. Set it as the webhook URL.
6. Invite the account to the group of the family. Find `source.groupId` in the JSON that the service receives. Write it in `to` of `secret.yml`.
7. Disable the webhook, and delete the temporary URL. Do not give the token to the service.

A group can have only one LINE Official Account.

The free communication plan allows 200 messages each month.
LINE counts a message to a group one time for each member.
For 2 members, the daily summary uses 62 messages in a month of 31 days.
138 messages remain for the inactivity alerts and the resume messages.
A message that is more than the limit fails, and Mimomaru does not send it again.

`ca.pem` has five root certificates.
GlobalSign Root R46 verifies `api.line.me` now. The other four are for a change of the CA by LINE.
If LINE changes to a CA that is not in the file, the messages stop. Then update `ca.pem` on the device.

### Link

The firmware in `build_config/mimomaru-pico2_w.rb` uses WiFi.
picoruby-iot can also use a Quectel cellular module.
To use it, do these steps:

1. Add `picoruby-quectel_cellular` to the build config. The WiFi gems are not necessary.
2. Add these items to `config.yml`:

   ```yaml
   link: cellular
   cellular:
     unit: "RP2040_UART1"
     txd_pin: 8
     rxd_pin: 9
     apn: "SORACOM.IO"
     username: "sora"
     password: "sora"
   ```

The cellular link is not tested on a device.
`link: ble` is a stub of picoruby-iot: Mimomaru does not start, and the LED blinks.

### Maintenance

Connect the device to a PC with USB, and open the serial console.

- Press Ctrl-C to stop Mimomaru. The shell starts after that.
- Press `s` in the first 2 seconds after the startup to skip Mimomaru. The console shows a prompt for this key.

### Tests and files

Run `rake test` to run the tests on PicoRuby. The first run builds PicoRuby for the PC.

| Path                         | Contents                                                |
|------------------------------|---------------------------------------------------------|
| `picoruby/`                  | PicoRuby (submodule). It includes picoruby-iot          |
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
                         +-----------------------+  enable +----------+
                         | Watchdog task         |-------->| Watchdog |
                         +-----------------------+         +----------+
```

- **Sensor task**: Reads the sensor every 0.2 seconds. It continues to read while the main task waits for a response from a server.
  It stops while the device connects to WiFi (7 seconds at most).
- **Main task**: Checks for inactivity, writes the log, and sends the messages. `IoT::Runner` runs it.
- **Watchdog task**: `IoT::Supervisor` enables the watchdog again while each task makes progress.
  If the main task makes no progress for 120 seconds, or the sensor task for 30 seconds, it stops, and the watchdog restarts the device.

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
- To use a different GPIO, set `sensor.pin` in `config.yml`. The default is 16.

### Check of the sensor

When the sensor detects motion, the LED of the Pico 2 W flashes one time.
The serial console also shows a line such as `Motion 14:03:21`.
Use them to check the wiring and the direction of the sensor.

The sensor holds its output for 2 to 4 seconds. Mimomaru shows this as one detection.
To turn off the flash, set `sensor.led` in `config.yml` to `false`. The console still shows the line.
With the cellular link, the LED does not flash.

### How to read the sensor

On the A2 stepping of RP2350, the input pin can stay HIGH after the sensor output returns to LOW (erratum RP2350-E9).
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
