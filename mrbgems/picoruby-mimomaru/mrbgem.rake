MRuby::Gem::Specification.new('picoruby-mimomaru') do |spec|
  spec.license = 'MIT'
  spec.author  = 'HASUMI Hitoshi'
  spec.summary = 'Watches over a parent who lives alone'

  mruby_gems = "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby/mrbgems"

  spec.add_dependency 'picoruby-cyw43'
  spec.add_dependency 'picoruby-gpio'
  spec.add_dependency 'picoruby-json'
  spec.add_dependency 'picoruby-machine'
  spec.add_dependency 'picoruby-net-http'
  spec.add_dependency 'picoruby-net-ntp'
  spec.add_dependency 'picoruby-network'
  spec.add_dependency 'picoruby-picorubyvm'
  spec.add_dependency 'picoruby-random'
  spec.add_dependency 'picoruby-time'
  spec.add_dependency 'picoruby-watchdog'
  spec.add_dependency 'picoruby-yaml'
  spec.add_dependency 'mruby-string-ext', gemdir: "#{mruby_gems}/mruby-string-ext"
end
