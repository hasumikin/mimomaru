class Mimomaru
  # The version of picoruby-iot that Mimomaru works with. A new version can
  # have a breaking change, so Mimomaru does not start with it.
  IOT_VERSION = 1

  # Return nil if Mimomaru works with the version, or the reason if not
  def self.iot_problem(version)
    return nil if version == IOT_VERSION
    "picoruby-iot version #{version} is not supported (need #{IOT_VERSION})"
  end
end
