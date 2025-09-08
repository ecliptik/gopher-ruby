#!/usr/bin/env bash
set -euo pipefail
IMAGE="${1:-yourrepo/ruby-gopher:latest}"
docker buildx create --use --name gopher-builder >/dev/null 2>&1 || true
docker buildx build --platform linux/amd64,linux/arm64 -t "$IMAGE" . --push