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
      # A 0 before the start of the record would look like an inactivity
      first = settings.start_at < started_at ? started_at : settings.start_at
      hour = first / 3600
      last_hour = (settings.stop_at - 1) / 3600
      lines << "動きがあった時間（分）" if hour <= last_hour
      while hour <= last_hour
        lines << "#{hour}時台: #{record.minutes(hour)}"
        hour += 1
      end
      if settings.start_at < started_at
        lines << "記録の開始: #{settings.clock(record.started_at)}"
      end
      health = record.health
      lines << "再起動: #{health.reboots}回"
      lines << "#{settings.link_label}の切断: #{health.link_down}回"
      lines << "送信の失敗: #{health.send_errors}回"
      lines << "センサの信号が長時間変わりませんでした。点検してください。" if record.stuck
      lines.join("\n")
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
