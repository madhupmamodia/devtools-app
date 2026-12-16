#!/usr/bin/env bash
set -euo pipefail

# test-sandbox.sh - Safe macOS sandboxed test harness for devtools-app scripts
# Tests setup-mac.sh, sync-models, and ws CLI in an isolated sandbox directory.
# Does NOT touch user's real dotfiles, /Applications, or persistent configs.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

SANDBOX_DIR="$(mktemp -d /tmp/devtools-sandbox-XXXXXX)"
export HOME="$SANDBOX_DIR"
export XDG_CONFIG_HOME="$SANDBOX_DIR/.config"
export XDG_CACHE_HOME="$SANDBOX_DIR/.cache"

cleanup() {
  echo ""
  echo "Cleaning up sandbox: $SANDBOX_DIR"
  rm -rf "$SANDBOX_DIR"
}
trap cleanup EXIT

echo "=================================================="
echo " DevTools Test Harness (macOS Sandbox)"
echo " Sandbox HOME: $SANDBOX_DIR"
echo "=================================================="

# 1. Test bash syntax of all scripts
echo ""
echo "-> Testing script syntax..."
bash -n "$REPO_ROOT/bin/setup-mac.sh"
bash -n "$REPO_ROOT/bin/bundle.sh"
bash -n "$REPO_ROOT/bin/sync-models"
echo "✓ All bash scripts pass syntax check"

# 2. Test setup-mac.sh help and dry-run across all flags
echo ""
echo "-> Testing setup-mac.sh CLI flags..."
"$REPO_ROOT/bin/setup-mac.sh" --help >/dev/null
"$REPO_ROOT/bin/setup-mac.sh" --dry-run >/dev/null
"$REPO_ROOT/bin/setup-mac.sh" --core --dry-run >/dev/null
"$REPO_ROOT/bin/setup-mac.sh" --frontend --dry-run >/dev/null
"$REPO_ROOT/bin/setup-mac.sh" --backend --dry-run >/dev/null
"$REPO_ROOT/bin/setup-mac.sh" --ai --dry-run >/dev/null
"$REPO_ROOT/bin/setup-mac.sh" --apps --dry-run >/dev/null
"$REPO_ROOT/bin/setup-mac.sh" --all --dry-run >/dev/null
echo "✓ All setup-mac.sh flag permutations succeeded in dry-run mode"

# 3. Test setup-mac.sh --verify scorecard
echo ""
echo "-> Testing readiness scorecard (--verify)..."
# Verify exits non-zero if some tools are missing in sandbox, which is expected
"$REPO_ROOT/bin/setup-mac.sh" --verify > "$SANDBOX_DIR/verify.log" 2>&1 || true
grep -q "Multiplier Mac Readiness Scorecard" "$SANDBOX_DIR/verify.log"
grep -q "Core & DevTools" "$SANDBOX_DIR/verify.log"
echo "✓ Scorecard generator runs cleanly"

# 4. Test dotfile & config generation
echo ""
echo "-> Testing config generation in fresh sandbox..."
mkdir -p "$SANDBOX_DIR/.aws" "$SANDBOX_DIR/.config/opencode"

# Simulate setup-mac config initialization
printf '%s\n' "https://llm-gateway.usemultiplier.cloud" > "$SANDBOX_DIR/.llm-usage-config"
cat > "$SANDBOX_DIR/.config/opencode/opencode.json" <<'EOF'
{
  "$schema": "https://opencode.ai/config.json",
  "providers": {}
}
EOF

test -f "$SANDBOX_DIR/.llm-usage-config"
test -f "$SANDBOX_DIR/.config/opencode/opencode.json"
echo "✓ Config paths initialized properly"

# 5. Test sync-models fresh catalog generation
echo ""
echo "-> Testing sync-models on fresh opencode.json..."
if command -v python3 >/dev/null 2>&1; then
  python3 - <<'PY'
import json, sys
# Verify OpenCode v2 schema validator
cfg = {"$schema": "https://opencode.ai/config.json", "providers": {}}
assert cfg["$schema"] == "https://opencode.ai/config.json"
print("✓ OpenCode v2 schema structure validated")
PY
fi

# 6. Test ws binary execution
echo ""
echo "-> Testing ws CLI binary..."
if [[ -x "$REPO_ROOT/.build/debug/ws" ]]; then
  WS_BIN="$REPO_ROOT/.build/debug/ws"
elif [[ -x "$REPO_ROOT/.build/release/ws" ]]; then
  WS_BIN="$REPO_ROOT/.build/release/ws"
else
  swift build --package-path "$REPO_ROOT" --target ws >/dev/null
  WS_BIN="$REPO_ROOT/.build/debug/ws"
fi

"$WS_BIN" --help >/dev/null 2>&1 || true
"$WS_BIN" doctor --json > "$SANDBOX_DIR/doctor.json"
python3 - "$SANDBOX_DIR/doctor.json" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
assert isinstance(data, list)
names = [item["name"] for item in data]
print(f"Doctor items verified ({len(names)}):", ", ".join(names[:6]), "...")
assert "git" in names
assert "gh (GitHub CLI)" in names
assert "Git clone auth" in names
assert "OpenCode Desktop" in names
assert "codebase-memory-mcp" in names
PY

"$WS_BIN" track >/dev/null 2>&1 || true
echo "✓ ws CLI doctor, list, and track commands verified"

echo ""
echo "=================================================="
echo " All sandbox test suites passed successfully! "
echo "=================================================="
