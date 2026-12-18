#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "=== Running DevTools Test Suite ==="

# 1. Native macOS Sandbox Tests
"$REPO_ROOT/test/test-sandbox.sh"

# 2. Automated End-to-End Execution Tests
echo ""
"$REPO_ROOT/test/test-e2e.sh"

# 3. Optional Docker Container Tests
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  echo ""
  echo "=== Running Docker Container Test ==="
  "$REPO_ROOT/test/test-docker.sh"
else
  echo ""
  echo "Note: Docker is not active. Skipped containerized Linux tests."
fi

echo ""
echo "=== All Tests Complete ==="
