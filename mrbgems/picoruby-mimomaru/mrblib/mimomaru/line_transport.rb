class Mimomaru
  # Sends an entry of the outbox to the LINE group with the Messaging API.
  # The HttpClient decides the way: Net::HTTP over WiFi, or the Quectel module
  # over the cellular network.
  class LineTransport < IoT::HttpsTransport
    HOST = "api.line.me"
    PATH = "/v2/bot/message/push"

    # client: an IoT::HttpClient
    # dir: the directory of secret.yml
    def initialize(client, dir)
      super(client)
      @secret_path = "#{dir}/secret.yml"
    end

    # Read secret.yml for each message. This keeps the RAM free.
    def request(entry)
      token, to = load_secret
      body = JSON.generate({
        "to" => to,
        "messages" => [{ "type" => "text", "text" => entry["text"].to_s }]
      })
      [HOST, PATH, body, {
        "Content-Type" => "application/json",
        "Authorization" => "Bearer #{token}",
        # LINE does not send a message two times with the same key
        "X-Line-Retry-Key" => entry["key"].to_s
      }]
    end

    def classify(code, body)
      # A request with the same X-Line-Retry-Key was accepted before
      return :ok if code == 409
      # The rate limit ends soon, but the monthly limit does not
      return :give_up if code == 429 && body.to_s.include?("monthly limit")
      super
    end

    private

    def load_secret
      raise "secret.yml does not exist" unless File.exist?(@secret_path)
      text = File.open(@secret_path, "r") { |f| f.read }
      secret = YAML.load(text.to_s)
      line = secret.is_a?(Hash) ? secret["line"] : nil
      raise "line is missing in secret.yml" unless line.is_a?(Hash)
      [value(line, "token"), value(line, "to")]
    end

    def value(line, name)
      value = line[name]
      unless value.is_a?(String) && !value.empty?
        raise "line.#{name} is missing in secret.yml"
      end
      value
    end
  end
end
