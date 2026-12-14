class Mimomaru
  # The messages that LINE has not accepted yet, oldest first.
  #
  # The main task calls next_entry, sends the entry, and calls finish:
  #
  #   if entry = outbox.next_entry(now)
  #     code, body = send(entry)
  #     outbox.finish(entry, Line.result(code, body), now_after_send)
  #   end
  class Outbox
    # A long network failure must not fill the memory
    MAX_ENTRIES = 20

    # store: an object with load (returns an Array, or nil) and save(entries)
    # new_key: a Proc that returns a new X-Line-Retry-Key
    def initialize(store, new_key)
      @store = store
      @new_key = new_key
      @entries = valid_entries(store.load)
      @backoff = Backoff.new
    end

    def size
      @entries.size
    end

    # message: { "kind", "at", "text" } from ActivityMonitor#check
    def add(message)
      @entries << {
        "key" => @new_key.call,
        "kind" => message["kind"],
        "at" => message["at"],
        "text" => message["text"]
      }
      @entries.shift while MAX_ENTRIES < @entries.size
      save
    end

    # Return the entry to send now, or nil
    def next_entry(now)
      @backoff.ready?(now) ? @entries[0] : nil
    end

    # result: a return value of Line.result
    # now: the time after the request, because a request can take a minute
    def finish(entry, result, now)
      if result == :retry
        @backoff.fail(now)
      else
        @backoff.reset
        remove(entry["key"])
        save
      end
    end

    private

    def save
      @store.save(@entries)
    end

    def remove(key)
      i = 0
      while i < @entries.size
        if @entries[i]["key"] == key
          @entries.delete_at(i)
          return
        end
        i += 1
      end
    end

    # A damaged file must not stop the program
    def valid_entries(loaded)
      entries = []
      return entries unless loaded.is_a?(Array)
      i = 0
      while i < loaded.size
        entry = loaded[i]
        entries << entry if entry.is_a?(Hash) && entry["key"].is_a?(String) && entry["text"].is_a?(String)
        i += 1
      end
      entries
    end
  end
end
