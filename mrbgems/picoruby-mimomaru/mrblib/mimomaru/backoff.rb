class Mimomaru
  # The wait between two retries. It starts at 1 minute and doubles up to
  # 10 minutes. The unit of now is seconds, on any clock.
  class Backoff
    FIRST_WAIT = 60
    MAX_WAIT = 600

    def initialize
      reset
    end

    def reset
      @wait = FIRST_WAIT
      @retry_at = nil
    end

    def ready?(now)
      retry_at = @retry_at
      retry_at.nil? || retry_at <= now
    end

    # now: the time when the failure is known
    def fail(now)
      @retry_at = now + @wait
      @wait *= 2
      @wait = MAX_WAIT if MAX_WAIT < @wait
    end
  end
end
