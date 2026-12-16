MRuby::Gem::Specification.new('picoruby-mimomaru') do |spec|
  spec.license = 'MIT'
  spec.author  = 'HASUMI Hitoshi'
  spec.summary = 'Watches over a parent who lives alone'

  mruby_gems = "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby/mrbgems"

  # The gems of the link (WiFi or cellular) are in the build config, as
  # picoruby-iot asks
  spec.add_dependency 'picoruby-gpio'
  spec.add_dependency 'picoruby-iot'
  spec.add_dependency 'picoruby-json'
  spec.add_dependency 'picoruby-yaml'
  spec.add_dependency 'mruby-string-ext', gemdir: "#{mruby_gems}/mruby-string-ext"
end
