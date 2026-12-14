class Mimomaru
  # A JSON file. littlefs keeps the old contents until the file is closed, so a
  # power failure does not leave a half-written file.
  class JsonFile
    def initialize(path)
      @path = path
    end

    # Return nil if the file does not exist or is damaged
    def load
      return nil unless File.exist?(@path)
      text = File.open(@path, "r") { |f| f.read }
      JSON.parse(text.to_s)
    rescue => e
      puts "Cannot read #{@path}: #{e.message}"
      nil
    end

    def save(data)
      text = JSON.generate(data)
      File.open(@path, "w") { |f| f.write(text) }
    end
  end

  # The files that the device writes
  class Storage
    KEEP_DAYS = 30

    def initialize(dir)
      @dir = dir
      @log_dir = "#{dir}/log"
      Dir.mkdir(@dir) unless Dir.exist?(@dir)
      Dir.mkdir(@log_dir) unless Dir.exist?(@log_dir)
    end

    def outbox_file
      JsonFile.new("#{@dir}/outbox.json")
    end

    # Return the Hash of the newest record that is not damaged, or nil
    def newest_record
      names = record_names
      while name = names.pop
        saved = JsonFile.new("#{@log_dir}/#{name}").load
        return saved if saved.is_a?(Hash)
      end
      nil
    end

    def save_record(record)
      JsonFile.new("#{@log_dir}/#{record.date}.json").save(record.to_h)
    end

    # Keep the newest 30 files
    def delete_old_records
      names = record_names
      while KEEP_DAYS < names.size
        File.unlink("#{@log_dir}/#{names.shift}")
      end
    end

    private

    # ["2026-12-13.json", "2026-12-14.json"], oldest first
    def record_names
      names = []
      dir = Dir.open(@log_dir)
      while name = dir.read
        names << name if name.length == 15 && name.end_with?(".json")
      end
      dir.close
      names.sort
    end
  end
end
