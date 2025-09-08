# frozen_string_literal: true
module Gopher
  module RFC
    CRLF = "\r\n"

    def self.menu_line(type:, display:, selector:, host:, port:)
      "#{type}#{display}\t#{selector}\t#{host}\t#{port}#{CRLF}"
    end

    def self.menu_terminator
      ".#{CRLF}"
    end
  end
end