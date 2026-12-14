class Mimomaru
  # Sends a message to the LINE group
  class LineSender
    HOST = "api.line.me"
    PATH = "/v2/bot/message/push"

    # dir: the directory of secret.yml and ca.pem
    # new_http: a Proc that returns a new Net::HTTP for HOST
    def initialize(dir, new_http)
      @secret_path = "#{dir}/secret.yml"
      @ca_path = "#{dir}/ca.pem"
      @new_http = new_http
    end

    # entry: an entry of Outbox
    # Return [HTTP status, body], or [nil, reason] if there is no response
    def deliver(entry)
      code, body = request(entry)
      puts "LINE: #{entry["kind"]} #{code}"
      puts body if code != 200
      [code, body]
    rescue => e
      puts "LINE: #{entry["kind"]} is not sent: #{e.message}"
      [nil, e.message]
    end

    private

    def request(entry)
      # Read the files for each message. This keeps the RAM free
      token, to = load_secret
      check_ca
      data = JSON.generate({
        "to" => to,
        "messages" => [{ "type" => "text", "text" => entry["text"] }]
      })
      http = @new_http.call
      http.use_ssl = true
      http.ca_file = @ca_path
      begin
        response = http.post(PATH, data, {
          "Content-Type" => "application/json",
          "Authorization" => "Bearer #{token}",
          "X-Line-Retry-Key" => entry["key"]
        })
        [response.code.to_i, response.body.to_s]
      ensure
        # Net::HTTP does not close the connection after a request
        http.finish
      end
    end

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

    # Without a CA, Net::HTTP connects and does not verify the certificate
    def check_ca
      size = File.exist?(@ca_path) ? File.open(@ca_path, "r") { |f| f.size } : 0
      raise "ca.pem does not exist or is empty" if size == 0
    end
  end
end
