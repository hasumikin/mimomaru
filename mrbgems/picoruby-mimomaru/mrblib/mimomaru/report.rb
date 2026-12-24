class Mimomaru
  # Makes the text of the LINE messages. The text is in Japanese for the family.
  module Report
    def self.alert(settings, record, now)
      hours = settings.inactivity_limit / 360 / 10.0
      hours = hours.to_i if hours == hours.to_i
      lines = ["【みもまる】動きがありません"]
      lines << "#{date_and_clock(settings, now)}の時点で、#{hours}時間を超えて動きがありません。"
      lines << last_motion(settings, record)
      lines << "前回の無活動の通知から、動きがないままです。" if record.unresolved
      lines.join("\n")
    end

    def self.resume(settings, record)
      "【みもまる】活動を再開しました\n#{date_and_clock(settings, record.last_motion)}に動きがありました。"
    end

    def self.summary(settings, record)
      lines = ["【みもまる】#{month_day(record.date)}のまとめ"]
      lines << "無活動が続いています。" if record.unresolved
      lines << last_motion(settings, record)
      started_at = settings.second_of_day(record.started_at)
      night(settings, record, lines) if started_at < settings.start_at
      # A 0 before the start of the record would look like an inactivity
      first = settings.start_at < started_at ? started_at : settings.start_at
      hour = first / 3600
      last_hour = (settings.stop_at - 1) / 3600
      lines << "動きがあった時間（分）" if hour <= last_hour
      while hour <= last_hour
        lines << "#{hour}時台: #{record.minutes(hour)}"
        hour += 1
      end
      # 0 is the midnight: the device recorded all of the day
      lines << "記録の開始: #{settings.clock(record.started_at)}" if 0 < started_at
      health = record.health
      lines << "再起動: #{health.reboots}回"
      lines << "#{settings.link_label}の切断: #{health.link_down}回"
      lines << "送信の失敗: #{health.send_errors}回"
      lines << "センサの信号が長時間変わりませんでした。点検してください。" if record.stuck
      lines.join("\n")
    end

    # The night before the log hours: from stop_at of the day before to
    # start_at. Only the hours with motion, because the night has many hours.
    # An hour that is partly in the log hours is in the list of the day.
    def self.night(settings, record, lines)
      title = "前の晩（#{time_of_day(settings.stop_at)}〜#{time_of_day(settings.start_at)}）の動き"
      night_lines = []
      hour = (settings.stop_at + 3599) / 3600
      while hour < 24
        minutes = record.minutes_before(hour)
        night_lines << "#{hour}時台: #{minutes}" if 0 < minutes
        hour += 1
      end
      hour = 0
      while hour < settings.start_at / 3600
        minutes = record.minutes(hour)
        night_lines << "#{hour}時台: #{minutes}" if 0 < minutes
        hour += 1
      end
      if night_lines.empty?
        lines << "#{title}: なし"
      else
        lines << "#{title}（分）"
        night_lines.each { |line| lines << line }
      end
    end

    # 79200 -> "22:00"
    def self.time_of_day(second)
      minute = second / 60 % 60
      "#{second / 3600}:#{minute < 10 ? '0' : ''}#{minute}"
    end

    def self.last_motion(settings, record)
      if record.last_motion
        "最後の動き: #{settings.clock(record.last_motion)}"
      else
        "今日はまだ動きがありません。"
      end
    end

    # A message can arrive on a later day, so it needs the date
    def self.date_and_clock(settings, epoch)
      "#{month_day(settings.date(epoch))} #{settings.clock(epoch)}"
    end

    # "2026-12-04" -> "12月4日"
    def self.month_day(date)
      "#{date[5, 2].to_i}月#{date[8, 2].to_i}日"
    end
  end
end
