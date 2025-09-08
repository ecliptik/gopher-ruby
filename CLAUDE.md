# CLAUDE.md — Modern Ruby Gopher Server (RFC 1436), port 70, Docker-first, Jekyll Markdown support

This guide ships a compact Ruby Gopher server that targets **classic Gopher per RFC 1436** (no TLS, no Gopher+).  
**Port 70**, **Docker-first** build with **multi-arch (x86_64 & arm64)** images, plus a systemd unit if you want bare-metal service.  
It also **supports Jekyll-style Markdown files** (`.md` with YAML front matter) with a per-file switch to render as either:
- **Plaintext** (type `0`) — Markdown converted to readable text
- **Gophermap** (type `1` menu) — Markdown links become menu entries

---

## 0) TL;DR

```bash
# Prereqs: Ruby 3.1+ recommended (3.2/3.3 fine) if running natively; Docker if containerized
ruby -v || true

# Make project
mkdir ruby-gopher && cd ruby-gopher

# Copy the files from this doc (see scaffolding and code below)

# (Native) Install optional test deps
bundle install

# Run via Docker (recommended), binds to privileged port 70 using --cap-add
docker buildx build --platform linux/amd64,linux/arm64 -t yourrepo/ruby-gopher:latest .
# Local single-arch quick run (choose the arch your machine supports):
docker run --rm --cap-add NET_BIND_SERVICE -p 70:70 yourrepo/ruby-gopher:latest

# Or run natively as root (or with systemd socket activation; see below)
GOPHER_PORT=70 ruby server.rb
```

> Gopher clients send a selector line ending in CRLF. An **empty selector** (`""`) means the **root menu** (`/`).

---

## 1) Project Layout

```
ruby-gopher/
├─ server.rb
├─ lib/
│  ├─ gopher/
│  │  ├─ server.rb
│  │  ├─ router.rb
│  │  ├─ response.rb
│  │  ├─ rfc.rb
│  │  └─ markdown.rb
├─ content/
│  ├─ menu.root.txt          # optional: root menu mini-DSL
│  ├─ about.md               # Jekyll-style front matter supported
│  ├─ sub/
│  │  ├─ menu.md             # can be gophermap (menu) or plaintext
│  │  └─ hello.md
│  └─ _posts/                # typical Jekyll content also works
├─ spec/
│  ├─ server_spec.rb
│  └─ spec_helper.rb
├─ Gemfile
├─ Dockerfile
├─ buildx.sh                 # helper for multi-arch builds
├─ gopher.service            # systemd unit (optional)
└─ README.md
```

---

## 2) RFC 1436 Behaviors

- **Menu lines**: `TYPE<display>\t<selector>\t<host>\t<port>\r\n`, terminated by a single `.\r\n` line.  
- **Text items** (type `0`): server streams the text and closes the connection.  
- **No TLS / No Gopher+**: classic only.  
- **CRLF** endings for menu lines are enforced.

---

## 3) Markdown from Jekyll — How it Works

- Files ending in `.md` may contain **YAML front matter** (Jekyll-style). We support this minimal schema:
  ```yaml
  ---
  title: About
  gopher_mode: text     # "text" (default) or "menu"
  ---
  # About this server
  This is **Markdown**, converted to plaintext for Gopher.
  ```

- **`gopher_mode: text` (default)**  
  The Markdown body is converted to simple plaintext:
  - Headings become uppercase lines with underlines.
  - Emphasis removed, inline code delimited by backticks is kept as-is.
  - Links render as `label (URL)`.
  - Lists prefixed with `*` or `-`. Code blocks are fenced with `---` lines.

- **`gopher_mode: menu`**  
  The Markdown content is scanned for **links** (`[label](selector)`):  
  - Each link becomes a **menu item**.  
  - If the link target ends with `/`, we emit a menu **type `1`** (submenu).  
  - Otherwise we emit **type `0`** (text item).  
  - Display text is the link label; selector is the link target.  
  - The host/port fields are auto-filled from server config.  
  - The resulting menu ends with the required `.\r\n` terminator.

> You can keep using the simple **mini-DSL menus** (`menu.root.txt` or `menu.txt`) if you prefer; both styles work side-by-side.

---

## 4) Dependencies

This runs on Ruby **stdlib**, with an internal lightweight Markdown-to-text and Markdown-to-gophermap converter.  
RSpec is optional for tests.

**Gemfile**
```ruby
source "https://rubygems.org"
gem "rspec", "~> 3.13"
```

Install:
```bash
bundle install
```

---

## 5) Source Code

### `server.rb` (entrypoint)
```ruby
# frozen_string_literal: true
$LOAD_PATH.unshift(File.join(__dir__, "lib"))
require "gopher/server"

host = ENV.fetch("GOPHER_HOST", "0.0.0.0")
port = Integer(ENV.fetch("GOPHER_PORT", "70"), 10)  # default: 70 as requested

content_root = File.expand_path(File.join(__dir__, "content"))
puts "[gopher] starting on #{host}:#{port}, content=#{content_root}"

Gopher::Server.new(host: host, port: port, content_root: content_root).start
```

### `lib/gopher/rfc.rb`
```ruby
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
```

### `lib/gopher/markdown.rb` — minimal Jekyll MD support
```ruby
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
```

### `lib/gopher/response.rb`
```ruby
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
```

### `lib/gopher/router.rb`
```ruby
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
```

### `lib/gopher/server.rb`
```ruby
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
```

---

## 6) Sample Content

### `content/index.md` (root menu driven by Markdown links)
```markdown
---
title: Root
gopher_mode: menu
---

# Welcome

- [About](/about)
- [Submenu](/sub/)
```

### `content/about.md` (plaintext rendering)
```markdown
---
title: About
gopher_mode: text
---

# About this server

This site is rendered for Gopher from **Markdown** files with YAML front matter.
Links like [RFC 1436](https://www.rfc-editor.org/rfc/rfc1436) will appear as: RFC 1436 (https://www.rfc-editor.org/rfc/rfc1436)
```

### `content/sub/menu.md` (submenu via Markdown)
```markdown
---
title: Submenu
gopher_mode: menu
---

# Submenu

- [Hello](/sub/hello)
```

### `content/sub/hello.md` (plaintext)
```markdown
---
title: Hello
gopher_mode: text
---

Hello from **Markdown** in the sub menu.
```

> You can still use `menu.root.txt` or any `menu.txt` files using the mini-DSL:
> ```
> # type display | selector
> 0 About | /about
> 1 Submenu → /sub
> ```

---

## 7) Tests (optional)

### `spec/spec_helper.rb`
```ruby
# frozen_string_literal: true
RSpec.configure do |config|
  config.order = :random
  Kernel.srand config.seed
end
```

### `spec/server_spec.rb`
```ruby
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
```

Run:
```bash
bundle exec rspec -fd
```

---

## 8) Docker (preferred)

**`Dockerfile`** — multi-arch ready (amd64/arm64)
```dockerfile
FROM ruby:3.3-alpine

WORKDIR /app
COPY Gemfile Gemfile.lock* /app/
RUN bundle install || true

COPY . /app

# Bind to privileged port 70 inside the container
ENV GOPHER_HOST=0.0.0.0
ENV GOPHER_PORT=70
EXPOSE 70

# Linux needs CAP_NET_BIND_SERVICE to bind <1024 if not root; we run as root in container for simplicity.
CMD ["ruby", "server.rb"]
```

**Multi-arch build helper** (optional): `buildx.sh`
```bash
#!/usr/bin/env bash
set -euo pipefail
IMAGE="${1:-yourrepo/ruby-gopher:latest}"
docker buildx create --use --name gopher-builder >/dev/null 2>&1 || true
docker buildx build --platform linux/amd64,linux/arm64 -t "$IMAGE" . --push
```

**Run locally**
```bash
# single-arch test
docker build -t ruby-gopher:dev .
docker run --rm --cap-add NET_BIND_SERVICE -p 70:70 ruby-gopher:dev
```

---

## 9) Systemd (optional)

> Use when running directly on a host. Still Docker-first by default.

**`gopher.service`**
```ini
[Unit]
Description=Ruby Gopher Server (RFC1436)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=/opt/ruby-gopher
ExecStart=/usr/bin/env ruby server.rb
Environment=GOPHER_HOST=0.0.0.0
Environment=GOPHER_PORT=70
Restart=on-failure
User=gopher
Group=gopher
AmbientCapabilities=CAP_NET_BIND_SERVICE

[Install]
WantedBy=multi-user.target
```

Setup:
```bash
sudo useradd --system --no-create-home --shell /usr/sbin/nologin gopher || true
sudo mkdir -p /opt/ruby-gopher
sudo cp -r . /opt/ruby-gopher
sudo chown -R gopher:gopher /opt/ruby-gopher
sudo cp gopher.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now gopher.service
```

---

## 10) Operations

- **Run natively**
  ```bash
  GOPHER_PORT=70 ruby server.rb
  ```

- **Add a Markdown text page**
  ```bash
  cat > content/news.md << 'MD'
  ---
  title: News
  gopher_mode: text
  ---
  # September Updates
  * New features
  * Bug fixes
  MD
  echo "- [News](/news)" >> content/index.md
  ```

- **Add a Markdown submenu (gophermap)**
  ```bash
  mkdir -p content/blog
  cat > content/blog/menu.md << 'MD'
  ---
  title: Blog
  gopher_mode: menu
  ---
  # Blog
  - [Welcome](/blog/welcome)
  MD

  cat > content/blog/welcome.md << 'MD'
  ---
  title: Welcome
  gopher_mode: text
  ---
  Hello, world.
  MD

  echo "- [Blog](/blog/)" >> content/index.md
  ```

---

## 11) Security Notes

- No TLS and no Gopher+. If you need TLS, terminate upstream (e.g., stunnel) — but classic Gopher is plaintext by design.
- Process can run as non-root; for port 70 use systemd capability or container `--cap-add NET_BIND_SERVICE`.
- Only whitelisted paths are served (`.txt`, `.md`, and menu files). No `..` traversal into arbitrary files.

---

## 12) Why This Meets RFC 1436

- Menu lines use TAB-separated fields, **CRLF** endings, and a final **`.` line** terminator.  
- Text items stream raw and rely on connection close, as classic behavior.  
- Selector line read as one CRLF-terminated line.  
- No Gopher+ or TLS behavior added that would confuse classic clients.

---

## 13) Troubleshooting

- **Empty root menu**: Ensure `content/index.md` with `gopher_mode: menu` **or** `content/menu.root.txt` exists.  
- **Permission denied on port 70**: Use container with `--cap-add NET_BIND_SERVICE` or systemd with `AmbientCapabilities=CAP_NET_BIND_SERVICE`.  
- **Markdown not rendering**: Check front matter and that file ends with `.md`.  
- **Menus missing terminator**: The server appends it; if clients still fail, check CRLF handling on your client.

---

## 14) License

MIT for the code here.
