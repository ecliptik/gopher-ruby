# frozen_string_literal: true
require "socket"
require_relative "router"
require_relative "response"

module Gopher
  class Server
    def initialize(host:, port:, content_root:)
      @host = host
      @port = port
      @content_root = content_root
      @router = Router.new(host: host, port: port, content_root: content_root)
    end

    def start
      TCPServer.open(@host, @port) do |server|
        loop do
          client = server.accept
          Thread.new(client) do |socket|
            handle(socket)
          rescue => e
            warn "[gopher] client error: #{e.class}: #{e.message}"
          ensure
            socket.close rescue nil
          end
        end
      end
    end

    private

    def handle(socket)
      socket.setsockopt(Socket::SOL_SOCKET, Socket::SO_KEEPALIVE, true) rescue nil
      line = socket.gets("\n") # CRLF-terminated, read to LF
      selector_raw = (line || "").gsub(/\r?\n\z/, "")
      selector, _query = selector_raw.split("\t", 2) # search intentionally ignored

      kind, payload = @router.route(selector)

      resp = Response.new(socket)
      case kind
      when :menu
        resp.write_menu(payload)
      when :text
        resp.write_text(payload)
      else
        resp.write_menu([])
      end
    end
  end
end