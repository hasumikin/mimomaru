# R2P2 runs this file at startup. Copy it to /home/app.rb on the device.
require "mimomaru"
require "yaml"

begin
  config = YAML.load(File.open("/home/mimomaru/config.yml", "r") { |f| f.read })
rescue => e
  # run shows the error on the LED if config is nil
  puts "Cannot read config.yml: #{e.message}"
end
Mimomaru.new(config).run
