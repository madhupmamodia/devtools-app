#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

if ! command -v docker >/dev/null 2>&1; then
  echo "Docker CLI not found on PATH. Install Docker Desktop or run ./test/test-sandbox.sh" >&2
  exit 1
fi

if ! docker info >/dev/null 2>&1; then
  echo "Docker daemon is not running. Start Docker Desktop and re-run." >&2
  exit 1
fi

echo "Building devtools-app test image in Docker..."
docker build -t devtools-app-test -f "$SCRIPT_DIR/Dockerfile" "$REPO_ROOT"

echo ""
echo "Running test suite inside Docker..."
docker run --rm devtools-app-test
