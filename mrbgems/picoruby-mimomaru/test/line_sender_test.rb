class LineSenderTest < Picotest::Test
  DIR = "/tmp/mimomaru_line_sender_test"
  SECRET = "line:\n  token: \"abc+/=\"\n  to: \"C0123\"\n"

  class FakeResponse
    attr_accessor :code, :body
  end

  class FakeHTTP
    attr_accessor :use_ssl, :ca_file, :response, :error
    attr_reader :path, :data, :header, :finished

    def post(path, data, header)
      @path = path
      @data = data
      @header = header
      raise @error if @error
      @response
    end

    def finish
      @finished = true
    end
  end

  def setup
    Dir.mkdir(DIR) unless Dir.exist?(DIR)
    write("secret.yml", SECRET)
    write("ca.pem", "PEM")
    @http = FakeHTTP.new
    @http.response = FakeResponse.new
    @http.response.code = "200"
    @http.response.body = "{}"
    @connections = 0
    @sender = Mimomaru::LineSender.new(DIR, Proc.new { @connections += 1; @http })
    @entry = { "key" => "key1", "kind" => "alert", "at" => 100, "text" => "動き\n\"なし\"" }
  end

  def teardown
    remove("secret.yml")
    remove("ca.pem")
    Dir.unlink(DIR)
  end

  def write(name, text)
    File.open("#{DIR}/#{name}", "w") { |f| f.write(text) }
  end

  def remove(name)
    File.unlink("#{DIR}/#{name}") if File.exist?("#{DIR}/#{name}")
  end

  def assert_not_connected
    assert_nil(@sender.deliver(@entry)[0])
    assert_equal(0, @connections)
  end

  def test_request
    assert_equal([200, "{}"], @sender.deliver(@entry))
    assert_equal("/v2/bot/message/push", @http.path)
    assert_equal({
      "to" => "C0123",
      "messages" => [{ "type" => "text", "text" => "動き\n\"なし\"" }]
    }, JSON.parse(@http.data))
    assert_equal("Bearer abc+/=", @http.header["Authorization"])
    assert_equal("application/json", @http.header["Content-Type"])
    assert_equal("key1", @http.header["X-Line-Retry-Key"])
    assert(@http.finished)
  end

  def test_verify_the_server
    @sender.deliver(@entry)
    assert_equal(true, @http.use_ssl)
    assert_equal("#{DIR}/ca.pem", @http.ca_file)
  end

  def test_error_of_line
    @http.response.code = "429"
    @http.response.body = '{"message":"You have reached your monthly limit."}'
    code, body = @sender.deliver(@entry)
    assert_equal(429, code)
    assert_equal(:give_up, Mimomaru::Line.result(code, body))
  end

  def test_no_response
    @http.error = IOError.new("handshake failed")
    assert_equal([nil, "handshake failed"], @sender.deliver(@entry))
    assert(@http.finished)
  end

  def test_no_ca
    write("ca.pem", "")
    assert_not_connected
    remove("ca.pem")
    assert_not_connected
  end

  def test_no_secret
    remove("secret.yml")
    assert_not_connected
    ["", "line:\n  token: \"a\"\n", "line:\n  token: \"\"\n  to: \"C\"\n"].each do |text|
      write("secret.yml", text)
      assert_not_connected
    end
  end
end
