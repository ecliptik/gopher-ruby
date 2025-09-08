# frozen_string_literal: true
require "socket"
require_relative "../lib/gopher/server"

RSpec.describe "Gopher server" do
  it "serves root menu with terminator" do
    port = 9099
    root = File.expand_path(File.join(__dir__, "..", "content"))
    thr = Thread.new { Gopher::Server.new(host: "127.0.0.1", port: port, content_root: root).start }
    sleep 0.2

    socket = TCPSocket.new("127.0.0.1", port)
    socket.write("/\r\n")
    data = socket.readpartial(4096)
    socket.close

    expect(data).to include("\r\n.\r\n")
  ensure
    thr.kill if thr
  end
end