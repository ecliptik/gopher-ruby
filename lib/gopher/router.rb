# frozen_string_literal: true
require_relative "rfc"
require_relative "markdown"

module Gopher
  class Router
    def initialize(host:, port:, content_root:)
      @host = host
      @port = port
      @root = content_root
    end

    def route(selector, query: nil) # query ignored; search not implemented by request
      selector = "/" if selector.nil? || selector.empty?

      # Menus:
      #   "/" -> content/menu.root.txt (mini-DSL) or content/index.md (gopher_mode: menu)
      #   "/sub" -> content/sub/menu.txt or content/sub/menu.md or index.md
      if directory_menu?(selector)
        return [:menu, build_menu_lines(selector)]
      end

      # Text: .txt or .md (gopher_mode: text or default)
      md_path = resolve_markdown_path(selector)
      if File.file?(md_path)
        text = render_markdown(md_path, mode: :text)
        return [:text, text]
      end

      txt_path = resolve_text_path(selector)
      if File.file?(txt_path)
        return [:text, File.read(txt_path)]
      end

      # Not found -> minimal menu
      nf_lines = [
        Gopher::RFC.menu_line(
          type: "i",
          display: "Not found: #{selector}",
          selector: "error",
          host: @host,
          port: @port
        )
      ]
      [:menu, nf_lines]
    end

    private

    def directory_menu?(selector)
      return true if selector == "/"
      # menu files in directory
      base = File.join(@root, selector.sub(%r{\A/}, ""))
      return true if File.file?(File.join(base, "menu.txt"))
      return true if File.file?(File.join(base, "menu.md"))
      return true if File.file?(File.join(base, "index.md"))
      false
    end

    def build_menu_lines(selector)
      if selector == "/"
        # prefer menu.root.txt, else index.md (gopher_mode: menu), else fallback
        root_txt = File.join(@root, "menu.root.txt")
        root_md  = File.join(@root, "index.md")
        if File.file?(root_txt)
          return render_mini_dsl(root_txt)
        elsif File.file?(root_md)
          return render_markdown(root_md, mode: :menu)
        else
          return [Gopher::RFC.menu_line(type: "i", display: "Empty root menu", selector: "x", host: @host, port: @port)]
        end
      else
        base = File.join(@root, selector.sub(%r{\A/}, ""))
        menu_txt = File.join(base, "menu.txt")
        menu_md  = File.join(base, "menu.md")
        index_md = File.join(base, "index.md")
        if File.file?(menu_txt)
          return render_mini_dsl(menu_txt)
        elsif File.file?(menu_md)
          return render_markdown(menu_md, mode: :menu)
        elsif File.file?(index_md)
          return render_markdown(index_md, mode: :menu)
        else
          return [Gopher::RFC.menu_line(type: "i", display: "Empty menu", selector: "x", host: @host, port: @port)]
        end
      end
    end

    def render_mini_dsl(path)
      lines = []
      File.foreach(path, chomp: true) do |raw|
        line = raw.strip
        next if line.empty? || line.start_with?("#")

        type, rest = line.split(/\s+/, 2)
        unless rest
          lines << Gopher::RFC.menu_line(type: "i", display: line, selector: "info", host: @host, port: @port)
          next
        end
        display, selector_path = rest.split("|", 2)
        display = display.strip
        selector_path = selector_path ? selector_path.strip : "/"
        lines << Gopher::RFC.menu_line(type: type, display: display, selector: selector_path, host: @host, port: @port)
      end
      lines
    end

    def render_markdown(path, mode: :text)
      md = File.read(path, mode: "r:bom|utf-8")
      front, body = Gopher::Markdown.parse_front_matter(md)
      case mode
      when :menu
        # Only render menu if requested (either via mode or front matter)
        if front.gopher_mode == "menu" || mode == :menu
          return Gopher::Markdown.to_menu(body, host: @host, port: @port)
        else
          # If file isn't marked as menu, show a single info line
          title = front.title || File.basename(path)
          return [Gopher::RFC.menu_line(type: "i", display: title, selector: "info", host: @host, port: @port)]
        end
      when :text
        # text mode regardless of front matter to serve selector target
        return Gopher::Markdown.to_text(body)
      else
        raise "unknown render mode"
      end
    end

    def resolve_text_path(selector)
      rel = selector.sub(%r{\A/}, "")
      File.join(@root, "#{rel}.txt")
    end

    def resolve_markdown_path(selector)
      rel = selector.sub(%r{\A/}, "")
      File.join(@root, "#{rel}.md")
    end
  end
end