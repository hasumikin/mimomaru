class OutboxTest < Picotest::Test
  # Keeps JSON text, as the file on the flash memory does
  class MemoryStore
    attr_accessor :text

    def load
      @text && JSON.parse(@text)
    end

    def save(entries)
      @text = JSON.generate(entries)
    end
  end

  def setup
    @store = MemoryStore.new
    @count = 0
    @outbox = open_outbox
  end

  def open_outbox
    Mimomaru::Outbox.new(@store, Proc.new { @count += 1; "key#{@count}" })
  end

  def message(text)
    { "kind" => "alert", "at" => 100, "text" => text }
  end

  def test_empty
    assert_equal(0, @outbox.size)
    assert_nil(@outbox.next_entry(0))
  end

  def test_send_oldest_first
    @outbox.add(message("a"))
    @outbox.add(message("b"))
    first = @outbox.next_entry(100)
    assert_equal("a", first["text"])
    assert_equal("key1", first["key"])
    @outbox.finish(first, :ok, 101)
    second = @outbox.next_entry(101)
    assert_equal("b", second["text"])
    @outbox.finish(second, :ok, 102)
    assert_nil(@outbox.next_entry(102))
    assert_equal([], @store.load)
  end

  def test_retry_interval
    @outbox.add(message("a"))
    now = 1000
    [60, 120, 240, 480, 600, 600].each do |wait|
      entry = @outbox.next_entry(now)
      assert_equal("key1", entry["key"])
      @outbox.finish(entry, :retry, now)
      assert_nil(@outbox.next_entry(now + wait - 1))
      now += wait
    end
    assert_equal("key1", @outbox.next_entry(now)["key"])
  end

  def test_interval_starts_again_after_success
    @outbox.add(message("a"))
    @outbox.add(message("b"))
    @outbox.finish(@outbox.next_entry(0), :retry, 0)
    @outbox.finish(@outbox.next_entry(60), :retry, 60)
    @outbox.finish(@outbox.next_entry(180), :ok, 180)
    @outbox.finish(@outbox.next_entry(180), :retry, 180)
    assert_nil(@outbox.next_entry(239))
    assert_equal("b", @outbox.next_entry(240)["text"])
  end

  def test_order_while_waiting
    @outbox.add(message("a"))
    @outbox.finish(@outbox.next_entry(0), :retry, 0)
    @outbox.add(message("b"))
    assert_nil(@outbox.next_entry(59))
    assert_equal("a", @outbox.next_entry(60)["text"])
  end

  def test_give_up
    @outbox.add(message("a"))
    @outbox.add(message("b"))
    @outbox.finish(@outbox.next_entry(0), :give_up, 0)
    assert_equal("b", @outbox.next_entry(0)["text"])
    assert_equal(1, @store.load.size)
  end

  def test_restart_keeps_key_and_text
    @outbox.add({ "kind" => "summary", "at" => 5, "text" => "まとめ\n2行目 \"引用\"" })
    @outbox.finish(@outbox.next_entry(0), :retry, 0)
    entry = open_outbox.next_entry(1)
    assert_equal("key1", entry["key"])
    assert_equal("summary", entry["kind"])
    assert_equal(5, entry["at"])
    assert_equal("まとめ\n2行目 \"引用\"", entry["text"])
  end

  def test_limit_drops_the_oldest
    25.times { |i| @outbox.add(message(i.to_s)) }
    assert_equal(20, @outbox.size)
    assert_equal("5", @outbox.next_entry(0)["text"])
    assert_equal(20, @store.load.size)
  end

  def test_finish_after_the_entry_was_dropped
    @outbox.add(message("a"))
    entry = @outbox.next_entry(0)
    20.times { |i| @outbox.add(message(i.to_s)) }
    @outbox.finish(entry, :ok, 1)
    assert_equal(20, @outbox.size)
  end

  def test_damaged_file
    @store.text = '[1,{"key":"k"},{"key":"good","text":"t"}]'
    outbox = open_outbox
    assert_equal(1, outbox.size)
    assert_equal("good", outbox.next_entry(0)["key"])
    @store.text = '{"key":"k"}'
    assert_equal(0, open_outbox.size)
  end

  def test_same_rule_for_every_result_of_line
    @outbox.add(message("a"))
    entry = @outbox.next_entry(0)
    @outbox.finish(entry, Mimomaru::Line.result(nil, nil), 80)
    assert_equal(1, @outbox.size)
    assert_nil(@outbox.next_entry(139))
    @outbox.finish(@outbox.next_entry(140), Mimomaru::Line.result(409, ""), 141)
    assert_equal(0, @outbox.size)
  end
end
