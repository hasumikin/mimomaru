class Mimomaru
  # Rules of the LINE Messaging API
  module Line
    # What to do after a request. code is the HTTP status, or nil if there is no
    # response (a timeout, a connection error or a certificate error).
    #   :ok      LINE accepted the message
    #   :retry   send the same message again with the same key
    #   :give_up another request cannot succeed
    def self.result(code, body)
      return :retry if code.nil?
      return :ok if 200 <= code && code <= 299
      # A request with the same X-Line-Retry-Key was accepted before
      return :ok if code == 409
      if code == 429
        # The rate limit ends soon, but the monthly limit does not
        return body.to_s.include?("monthly limit") ? :give_up : :retry
      end
      return :give_up if 400 <= code && code <= 499
      :retry
    end

    # Make a version 4 UUID for X-Line-Retry-Key from 16 random bytes
    def self.uuid(bytes)
      hex = ""
      i = 0
      while i < 16
        byte = bytes.getbyte(i).to_i
        byte = byte & 0x0f | 0x40 if i == 6
        byte = byte & 0x3f | 0x80 if i == 8
        hex << "-" if i == 4 || i == 6 || i == 8 || i == 10
        hex << "0" if byte < 16
        hex << byte.to_s(16)
        i += 1
      end
      hex
    end
  end
end
