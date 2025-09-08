# Ruby Gopher Server (RFC 1436)

A modern Ruby implementation of the classic Gopher protocol (RFC 1436) with Jekyll-style Markdown support, Docker-first deployment, and multi-architecture builds.

## Features

- **RFC 1436 Compliant**: Classic Gopher protocol implementation on port 70
- **Jekyll Markdown Support**: `.md` files with YAML front matter
- **Dual Rendering Modes**: 
  - `gopher_mode: text` - Markdown to plaintext conversion
  - `gopher_mode: menu` - Markdown links to Gopher menu items
- **Docker-First**: Multi-arch builds (x86_64 & arm64)
- **Systemd Ready**: Optional bare-metal deployment
- **Ruby Standard Library**: Minimal dependencies, lightweight implementation

## Quick Start

### Docker (Recommended)

```bash
# Build single-arch for testing
docker build -t ruby-gopher:dev .

# Run with privileged port binding
docker run --rm --cap-add NET_BIND_SERVICE -p 70:70 ruby-gopher:dev
```

### Multi-Architecture Build

```bash
# Make buildx script executable first
chmod +x buildx.sh

# Build for multiple architectures (OPTIONAL - includes --push)
./buildx.sh yourrepo/ruby-gopher:latest
```

### Native Ruby

```bash
# Install test dependencies
bundle install

# Run server (requires root for port 70 or use systemd capabilities)
GOPHER_PORT=70 ruby server.rb

# For testing on non-privileged port
GOPHER_PORT=7070 ruby server.rb
```

## Project Structure

```
ruby-gopher/
├─ server.rb                 # Main entry point
├─ lib/gopher/              # Core implementation
│  ├─ server.rb             # TCP server
│  ├─ router.rb             # Request routing
│  ├─ response.rb           # Response handling
│  ├─ rfc.rb                # RFC 1436 protocol
│  └─ markdown.rb           # Jekyll Markdown support
├─ content/                 # Gopher content
│  ├─ index.md              # Root menu (gopher_mode: menu)
│  ├─ about.md              # Sample text page
│  └─ sub/                  # Submenu example
├─ spec/                    # RSpec tests
├─ Dockerfile               # Multi-arch container
├─ buildx.sh               # Multi-arch build helper
└─ gopher.service          # Systemd unit file
```

## Content Creation

### Markdown Menu (gophermap)

```markdown
---
title: Main Menu
gopher_mode: menu
---

# Welcome to Gopher

- [About](/about)
- [Blog](/blog/)
- [Contact](/contact)
```

### Markdown Text Page

```markdown
---
title: About
gopher_mode: text
---

# About This Server

This is a **Gopher server** written in Ruby.
Links like [RFC 1436](https://tools.ietf.org/rfc/rfc1436.txt) 
will render as: RFC 1436 (https://tools.ietf.org/rfc/rfc1436.txt)
```

## Testing

```bash
# Run RSpec tests
bundle exec rspec -fd

# Test with Gopher client
echo "/" | nc localhost 70
```

## Safety & Operations

### Security Guidelines

- **Port 70 Binding**: Use `--cap-add NET_BIND_SERVICE` for Docker or systemd capabilities for native deployment
- **Path Restrictions**: Server only serves whitelisted file types (`.txt`, `.md`, menu files)
- **No Path Traversal**: `..` directory traversal is prevented
- **No TLS**: Classic Gopher is plaintext by design - use upstream proxy for TLS if needed

### Deployment Safety

- **Non-Root Operation**: Process can run as non-root user with proper capabilities
- **Container Security**: Runs as root in container for simplicity, but container provides isolation
- **File Permissions**: Only serves content from designated `content/` directory

### Operational Commands

All commands below are for **documentation and manual execution only**:

```bash
# Native deployment setup (manual execution)
sudo useradd --system --no-create-home --shell /usr/sbin/nologin gopher
sudo mkdir -p /opt/ruby-gopher
sudo cp -r . /opt/ruby-gopher
sudo chown -R gopher:gopher /opt/ruby-gopher

# Systemd service installation (manual execution)  
sudo cp gopher.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now gopher.service

# Git repository initialization (manual execution)
git init --initial-branch=main
git add -A
git commit -m "Initial commit: RFC1436 Ruby Gopher server"
```

### Build Commands Reference

```bash
# Make buildx script executable (required once)
chmod +x buildx.sh

# Local single-arch build
docker build -t ruby-gopher:dev .

# Multi-arch build without push
docker buildx build --platform linux/amd64,linux/arm64 -t ruby-gopher:latest .

# Multi-arch build with push (OPTIONAL)
docker buildx build --platform linux/amd64,linux/arm64 -t yourrepo/ruby-gopher:latest . --push
```

## Environment Variables

- `GOPHER_HOST`: Bind address (default: `0.0.0.0`)
- `GOPHER_PORT`: Port number (default: `70`)

## RFC 1436 Compliance

- Menu lines use TAB-separated fields with CRLF endings
- Menus terminated with single `.` line + CRLF  
- Text items stream content and close connection
- No Gopher+ extensions or TLS modifications

## Troubleshooting

- **Empty root menu**: Ensure `content/index.md` exists with `gopher_mode: menu`
- **Permission denied port 70**: Use Docker with `--cap-add NET_BIND_SERVICE` or systemd with capabilities
- **Markdown not rendering**: Check YAML front matter syntax
- **Menu terminator issues**: Server automatically appends required `.\r\n` terminator

## License

MIT License