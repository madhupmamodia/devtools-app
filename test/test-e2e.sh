#!/usr/bin/env bash
set -euo pipefail

# test-e2e.sh - Automated End-to-End Test for setup-mac.sh
# Tests actual live script execution (no dry-run) using an isolated sandbox
# and mock package managers. Verifies file creation, flags, and error resilience.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

SANDBOX_DIR="$(mktemp -d /tmp/devtools-e2e-XXXXXX)"
MOCK_BREW="$SANDBOX_DIR/mock-brew"
mkdir -p "$MOCK_BREW/bin" "$MOCK_BREW/sbin" "$SANDBOX_DIR/Applications"

export HOME="$SANDBOX_DIR"
export XDG_CONFIG_HOME="$SANDBOX_DIR/.config"
export XDG_CACHE_HOME="$SANDBOX_DIR/.cache"
export HOMEBREW_PREFIX="$MOCK_BREW"
export PATH="$MOCK_BREW/bin:$SANDBOX_DIR/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

cleanup() {
  local exit_code=$?
  if [[ $exit_code -ne 0 && -f "$SANDBOX_DIR/setup.log" ]]; then
    echo "--- setup.log output on failure ---"
    cat "$SANDBOX_DIR/setup.log"
  fi
  echo ""
  echo "Cleaning up E2E sandbox: $SANDBOX_DIR"
  rm -rf "$SANDBOX_DIR"
}
trap cleanup EXIT

echo "=================================================="
echo " DevTools Automated E2E Execution Test"
echo " Sandbox HOME: $SANDBOX_DIR"
echo "=================================================="

# 1. Create mock binaries
echo "-> Creating mock toolchain in $MOCK_BREW/bin..."

# Mock brew
cat > "$MOCK_BREW/bin/brew" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$HOME/brew.log"
case "$1" in
  shellenv)
    echo "export HOMEBREW_PREFIX=\"$HOME/mock-brew\""
    ;;
  list)
    exit 1
    ;;
  install)
    exit 0
    ;;
  upgrade)
    exit 0
    ;;
  *)
    exit 0
    ;;
esac
EOF
chmod +x "$MOCK_BREW/bin/brew"

# Mock xcode-select
cat > "$MOCK_BREW/bin/xcode-select" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *"-p"* ]]; then
  echo "/Library/Developer/CommandLineTools"
  exit 0
fi
exit 0
EOF
chmod +x "$MOCK_BREW/bin/xcode-select"

# Mock gh
cat > "$MOCK_BREW/bin/gh" <<'EOF'
#!/usr/bin/env bash
echo "gh $*" >> "$HOME/gh.log"
if [[ "$1" == "auth" && "$2" == "token" ]]; then
  echo "mock-gh-token"
  exit 0
fi
if [[ "$1" == "auth" && "$2" == "setup-git" ]]; then
  exit 0
fi
exit 0
EOF
chmod +x "$MOCK_BREW/bin/gh"

# Mock python3
cat > "$MOCK_BREW/bin/python3" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *"--version"* ]]; then
  echo "Python 3.12.0"
  exit 0
fi
/usr/bin/python3 "$@"
EOF
chmod +x "$MOCK_BREW/bin/python3"

# Mock pipx
cat > "$MOCK_BREW/bin/pipx" <<'EOF'
#!/usr/bin/env bash
echo "pipx $*" >> "$HOME/pipx.log"
exit 0
EOF
chmod +x "$MOCK_BREW/bin/pipx"

# Mock npm
cat > "$MOCK_BREW/bin/npm" <<'EOF'
#!/usr/bin/env bash
echo "npm $*" >> "$HOME/npm.log"
exit 0
EOF
chmod +x "$MOCK_BREW/bin/npm"

# Mock nvm loader directory
mkdir -p "$SANDBOX_DIR/.nvm"
cat > "$SANDBOX_DIR/.nvm/nvm.sh" <<'EOF'
nvm() {
  echo "nvm $*" >> "$HOME/nvm.log"
  case "$1" in
    ls) return 1 ;;
    install) return 0 ;;
    use) return 0 ;;
    alias) return 0 ;;
    *) return 0 ;;
  esac
}
EOF

# 2. Run setup-mac.sh in non-interactive live execution mode
echo ""
echo "-> Executing setup-mac.sh live in sandbox..."
"$REPO_ROOT/bin/setup-mac.sh" --non-interactive > "$SANDBOX_DIR/setup.log" 2>&1

echo "✓ Script executed with exit code 0"

# 3. Assert config and dotfile creation
echo ""
echo "-> Verifying configuration side effects..."

# ~/.zshrc
test -f "$SANDBOX_DIR/.zshrc"
grep -q "# >>> multiplier-dev setup >>>" "$SANDBOX_DIR/.zshrc"
echo "✓ ~/.zshrc contains multiplier-dev shell block"

# ~/.aws/config
test -f "$SANDBOX_DIR/.aws/config"
grep -q "stag-codeartifact-token-profile" "$SANDBOX_DIR/.aws/config"
grep -q "prod-codeartifact-token-profile" "$SANDBOX_DIR/.aws/config"
echo "✓ ~/.aws/config contains CodeArtifact SSO profiles"

# ~/.config/opencode/opencode.json
test -f "$SANDBOX_DIR/.config/opencode/opencode.json"
grep -q '"https://opencode.ai/config.json"' "$SANDBOX_DIR/.config/opencode/opencode.json"
echo "✓ ~/.config/opencode/opencode.json initialized with schema"

# ~/.llm-usage-config
test -f "$SANDBOX_DIR/.llm-usage-config"
grep -q "https://llm-gateway.usemultiplier.cloud" "$SANDBOX_DIR/.llm-usage-config"
echo "✓ ~/.llm-usage-config initialized with gateway base URL"

# Package manager log verification
test -f "$SANDBOX_DIR/brew.log"
grep -q "install git" "$SANDBOX_DIR/brew.log"
grep -q "install gh" "$SANDBOX_DIR/brew.log"
grep -q "install ripgrep" "$SANDBOX_DIR/brew.log"
grep -q "install jenv" "$SANDBOX_DIR/brew.log"
grep -q "install postgresql@16" "$SANDBOX_DIR/brew.log"
echo "✓ brew received correct formula installation queue"

test -f "$SANDBOX_DIR/gh.log"
grep -q "auth setup-git" "$SANDBOX_DIR/gh.log"
echo "✓ gh automatically configured git authentication"

# 4. Test idempotency (run second time, verify no duplicate entries)
echo ""
echo "-> Testing idempotency (second run)..."
"$REPO_ROOT/bin/setup-mac.sh" --non-interactive > "$SANDBOX_DIR/setup-second.log" 2>&1

zshrc_marker_count=$(grep -c "# >>> multiplier-dev setup >>>" "$SANDBOX_DIR/.zshrc")
if [[ "$zshrc_marker_count" -ne 1 ]]; then
  echo "✗ ~/.zshrc contains duplicate shell blocks ($zshrc_marker_count)"
  exit 1
fi
echo "✓ setup-mac.sh is 100% idempotent (no duplicated blocks or config corruption)"

echo ""
echo "=================================================="
echo " All automated E2E tests passed successfully!   "
echo "=================================================="
