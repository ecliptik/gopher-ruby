# frozen_string_literal: true
require "yaml"

module Gopher
  module Markdown
    Front = Struct.new(:title, :gopher_mode, keyword_init: true)

    # Parse Jekyll-style front matter; return [front, body]
    def self.parse_front_matter(text)
      if text.start_with?("---\n")
        parts = text.split(/^---\s*$\n/, 3)
        if parts.size >= 3
          # parts[1] is YAML, parts[2] is body
          data = YAML.safe_load(parts[1]) || {}
          front = Front.new(
            title: data["title"],
            gopher_mode: (data["gopher_mode"] || "text").to_s
          )
          return [front, parts[2]]
        end
      end
      [Front.new(title: nil, gopher_mode: "text"), text]
    end

    # Very small Markdown to plaintext converter (sufficient for Gopher)
    def self.to_text(md)
      lines = md.gsub("\r\n", "\n").split("\n")
      out = []
      in_code = false
      lines.each do |line|
        if line.strip.start_with?("```")
          in_code = !in_code
          out << "---"
          next
        end
        if in_code
          out << line
          next
        end
        # headings: #, ##, ### -> uppercase + underline
        if line =~ /^(#+)\s+(.*)$/
          level = $1.length
          title = $2.strip.upcase
          out << title
          out << ("-" * [title.length, 3].max)
          next
        end
        # lists
        if line =~ /^\s*[-*+]\s+(.*)$/
          out << "* #{$1}"
          next
        end
        # links: [text](url) -> text (url)
        line = line.gsub(/\[([^\]]+)\]\(([^)]+)\)/, '\1 (\2)')
        # emphasis: *em* or _em_ -> em
        line = line.gsub(/(\*|_)([^*_]+)\1/, '\2')
        out << line
      end
      out.join("\n") + "\n"
    end

    # Extract markdown links -> [{label:, href:}]
    def self.extract_links(md)
      md.scan(/\[([^\]]+)\]\(([^)]+)\)/).map { |label, href| { label: label.strip, href: href.strip } }
    end

    # Build gopher menu lines from markdown links
    def self.to_menu(md, host:, port:)
      links = extract_links(md)
      return [] if links.empty?
      links.map do |ln|
        href = ln[:href]
        type = href.end_with?("/") ? "1" : "0"
        Gopher::RFC.menu_line(type: type, display: ln[:label], selector: href, host: host, port: port)
      end
    end
  end
end