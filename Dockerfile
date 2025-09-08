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