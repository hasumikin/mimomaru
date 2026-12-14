class HeartbeatTest < Picotest::Test
  def test_no_task
    assert(Mimomaru::Heartbeat.new.alive?(1000))
  end

  def test_deadline
    heartbeat = Mimomaru::Heartbeat.new
    heartbeat.beat("main", 100, 120)
    assert(heartbeat.alive?(220))
    assert_false(heartbeat.alive?(221))
    heartbeat.beat("main", 221, 120)
    assert(heartbeat.alive?(341))
  end

  def test_each_task_has_its_limit
    heartbeat = Mimomaru::Heartbeat.new
    heartbeat.beat("main", 100, 120)
    heartbeat.beat("sensor", 100, 30)
    assert_nil(heartbeat.stalled(130))
    assert_equal("sensor", heartbeat.stalled(131))
  end
end
