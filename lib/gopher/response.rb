# frozen_string_literal: true
require_relative "rfc"

module Gopher
  class Response
    def initialize(io)
      @io = io
    end

    def write_menu(lines)
      lines.each { |line| @io.write(line) }
      @io.write(Gopher::RFC.menu_terminator)
      @io.flush
    end

    def write_text(enum_or_str)
      if enum_or_str.is_a?(String)
        @io.write(enum_or_str)
      else
        enum_or_str.each { |chunk| @io.write(chunk) }
      end
      @io.flush
    end
  end
end