class LineTransportTest < Picotest::Test
  DIR = "/tmp/mimomaru_line_transport_test"
  SECRET = "line:\n  token: \"abc+/=\"\n  to: \"C0123\"\n"

  class FakeClient
    attr_accessor :response
    attr_reader :requests

    def initialize
      @response = [200, "{}"]
      @requests = []
    end

    def post(host, path, body, headers)
      @requests << [host, path, body, headers]
      response = @response
      raise response if response.is_a?(String)
      response
    end

    def time_limit
      120
    end
  end

  def setup
    Dir.mkdir(DIR) unless Dir.exist?(DIR)
    write("secret.yml", SECRET)
    @client = FakeClient.new
    @transport = Mimomaru::LineTransport.new(@client, DIR)
    @entry = { "key" => "key1", "kind" => "alert", "at" => 100, "text" => "動き\n\"なし\"" }
  end

  def teardown
    remove("secret.yml")
    Dir.unlink(DIR)
  end

  def write(name, text)
    File.open("#{DIR}/#{name}", "w") { |f| f.write(text) }
  end

  def remove(name)
    File.unlink("#{DIR}/#{name}") if File.exist?("#{DIR}/#{name}")
  end

  # Not "result": Picotest::Test has a method of that name
  def answer(code, body)
    @client.response = [code, body]
    @transport.deliver(@entry)[0]
  end

  def test_request
    assert_equal([:ok, "200 {}"], @transport.deliver(@entry))
    host, path, body, headers = @client.requests[0]
    assert_equal("api.line.me", host)
    assert_equal("/v2/bot/message/push", path)
    assert_equal({
      "to" => "C0123",
      "messages" => [{ "type" => "text", "text" => "動き\n\"なし\"" }]
    }, JSON.parse(body))
    assert_equal("Bearer abc+/=", headers["Authorization"])
    assert_equal("application/json", headers["Content-Type"])
    assert_equal("key1", headers["X-Line-Retry-Key"])
  end

  def test_accepted
    assert_equal(:ok, answer(200, "{}"))
    assert_equal(:ok, answer(409, '{"message":"The retry key is already accepted"}'))
  end

  def test_temporary_errors
    assert_equal(:retry, answer(500, ""))
    assert_equal(:retry, answer(503, ""))
    assert_equal(:retry, answer(429, '{"message":"The API rate limit has been exceeded."}'))
    @client.response = "handshake failed"
    assert_equal([:retry, "handshake failed"], @transport.deliver(@entry))
  end

  def test_permanent_errors
    assert_equal(:give_up, answer(400, ""))
    assert_equal(:give_up, answer(401, ""))
    assert_equal(:give_up, answer(429, '{"message":"You have reached your monthly limit."}'))
  end

  def test_no_secret
    remove("secret.yml")
    assert_equal(:retry, @transport.deliver(@entry)[0])
    ["", "line:\n  token: \"a\"\n", "line:\n  token: \"\"\n  to: \"C\"\n"].each do |text|
      write("secret.yml", text)
      assert_equal(:retry, @transport.deliver(@entry)[0])
    end
    assert_equal(0, @client.requests.size)
  end

  def test_time_limit_of_the_client
    assert_equal(120, @transport.time_limit)
  end
end
