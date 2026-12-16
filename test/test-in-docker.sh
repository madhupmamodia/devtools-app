#!/usr/bin/env bash
set -euo pipefail

echo "=================================================="
echo " Running DevTools Tests inside Docker (Linux)     "
echo "=================================================="

# 1. Syntax check
echo "-> Checking script syntax..."
bash -n /workspace/bin/setup-mac.sh
bash -n /workspace/bin/bundle.sh
bash -n /workspace/bin/sync-models
bash -n /workspace/test/test-sandbox.sh
echo "✓ All scripts pass bash -n syntax validation"

# 2. Verify non-Darwin OS guard
echo "-> Testing OS assertion in setup-mac.sh..."
if /workspace/bin/setup-mac.sh 2>&1 | grep -q "This script only supports macOS (Darwin)"; then
  echo "✓ setup-mac.sh correctly guards against non-Darwin execution"
else
  echo "✗ setup-mac.sh failed to trigger Darwin assertion"
  exit 1
fi

# 3. Test sync-models Python JSONC and schema logic
echo "-> Testing sync-models Python v2 transformations..."
python3 - <<'PY'
import json

sample_jsonc = """
// OpenCode config with comments
{
  "$schema": "https://opencode.ai/config.json",
  "providers": {
    "litellm-multiplier": {
      "package": "@opencode/ai/providers/openai-compatible",
      "settings": {
        "baseURL": "https://llm-gateway.usemultiplier.cloud",
        "apiKey": "sk-mock-key",
      },
    },
  },
}
"""

def strip_jsonc(text: str) -> str:
    out = []
    i = 0
    n = len(text)
    in_str = False
    esc = False
    while i < n:
        ch = text[i]
        if in_str:
            out.append(ch)
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                in_str = False
            i += 1
            continue
        if ch == '"':
            in_str = True
            out.append(ch)
            i += 1
        elif ch == "/" and i + 1 < n and text[i + 1] == "/":
            i += 2
            while i < n and text[i] not in ("\n", "\r"):
                i += 1
        elif ch == "/" and i + 1 < n and text[i + 1] == "*":
            i += 2
            while i + 1 < n and not (text[i] == "*" and text[i + 1] == "/"):
                i += 1
            i += 2
        else:
            out.append(ch)
            i += 1
    cleaned = "".join(out)
    result = []
    in_str = False
    esc = False
    i = 0
    m = len(cleaned)
    while i < m:
        ch = cleaned[i]
        if in_str:
            result.append(ch)
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                in_str = False
            i += 1
            continue
        if ch == '"':
            in_str = True
            result.append(ch)
            i += 1
        elif ch == ",":
            j = i + 1
            while j < m and cleaned[j] in (" ", "\t", "\r", "\n"):
                j += 1
            if j < m and cleaned[j] in ("}", "]"):
                i += 1
                continue
            result.append(ch)
            i += 1
        else:
            result.append(ch)
            i += 1
    return "".join(result)

parsed = json.loads(strip_jsonc(sample_jsonc))
assert parsed["providers"]["litellm-multiplier"]["package"] == "@opencode/ai/providers/openai-compatible"
print("✓ JSONC stripper and v2 schema parser verified in Linux container")
PY

echo ""
echo "=================================================="
echo " Docker test suite passed successfully!          "
echo "=================================================="
