# frozen_string_literal: true
$LOAD_PATH.unshift(File.join(__dir__, "lib"))
require "gopher/server"

host = ENV.fetch("GOPHER_HOST", "0.0.0.0")
port = Integer(ENV.fetch("GOPHER_PORT", "70"), 10)  # default: 70 as requested

content_root = File.expand_path(File.join(__dir__, "content"))
puts "[gopher] starting on #{host}:#{port}, content=#{content_root}"

Gopher::Server.new(host: host, port: port, content_root: content_root).start