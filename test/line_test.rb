class LineTest < Picotest::Test
  def test_accepted
    assert_equal(:ok, Line.result(200, "{}"))
    assert_equal(:ok, Line.result(409, '{"message":"The retry key is already accepted"}'))
  end

  def test_temporary_errors
    assert_equal(:retry, Line.result(nil, nil))
    assert_equal(:retry, Line.result(500, ""))
    assert_equal(:retry, Line.result(503, ""))
    assert_equal(:retry, Line.result(429, '{"message":"The API rate limit has been exceeded."}'))
    assert_equal(:retry, Line.result(429, nil))
  end

  def test_permanent_errors
    assert_equal(:give_up, Line.result(400, ""))
    assert_equal(:give_up, Line.result(401, ""))
    assert_equal(:give_up, Line.result(429, '{"message":"You have reached your monthly limit."}'))
  end

  def test_uuid
    assert_equal("00000000-0000-4000-8000-000000000000", Line.uuid("\x00" * 16))
    assert_equal("ffffffff-ffff-4fff-bfff-ffffffffffff", Line.uuid("\xff" * 16))
    bytes = ""
    16.times { |i| bytes << i.chr }
    assert_equal("00010203-0405-4607-8809-0a0b0c0d0e0f", Line.uuid(bytes))
  end

  def test_uuid_from_random_bytes
    uuid = Line.uuid(Random.urandom(16))
    assert_equal(36, uuid.length)
    assert_not_equal(uuid, Line.uuid(Random.urandom(16)))
  end
end
