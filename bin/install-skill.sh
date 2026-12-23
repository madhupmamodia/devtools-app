#!/usr/bin/env bash
set -euo pipefail

# install-skill.sh - Installs ws agent skill across OpenCode, Claude Code, and Cursor via symlinks
# Single source of truth: all agents symlink to ~/.agents/skills/ws -> devtools-app/skills/ws

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

SOURCE_SKILL=""
if [[ -d "$REPO_ROOT/skills/ws" ]]; then
  SOURCE_SKILL="$REPO_ROOT/skills/ws"
elif [[ -d "/Applications/DevTools.app/Contents/Resources/skills/ws" ]]; then
  SOURCE_SKILL="/Applications/DevTools.app/Contents/Resources/skills/ws"
elif [[ -d "$HOME/workspace/devtools-app/skills/ws" ]]; then
  SOURCE_SKILL="$HOME/workspace/devtools-app/skills/ws"
fi

if [[ -z "$SOURCE_SKILL" || ! -f "$SOURCE_SKILL/SKILL.md" ]]; then
  echo "Error: ws skill directory with SKILL.md not found." >&2
  exit 1
fi

echo "Installing 'ws' agent skill via symlinks..."
echo "Source: $SOURCE_SKILL"

# 1. Central shared skill hub (~/.agents/skills/ws)
AGENTS_SKILLS_DIR="$HOME/.agents/skills"
mkdir -p "$AGENTS_SKILLS_DIR"
ln -sfn "$SOURCE_SKILL" "$AGENTS_SKILLS_DIR/ws"
echo "  ✓ Linked ~/.agents/skills/ws -> $SOURCE_SKILL"

# 2. OpenCode (~/.config/opencode/skills/ws)
OPENCODE_SKILLS_DIR="$HOME/.config/opencode/skills"
mkdir -p "$OPENCODE_SKILLS_DIR"
ln -sfn "$AGENTS_SKILLS_DIR/ws" "$OPENCODE_SKILLS_DIR/ws"
echo "  ✓ Linked OpenCode: ~/.config/opencode/skills/ws -> ~/.agents/skills/ws"

# 3. Claude Code (~/.claude/skills/ws)
CLAUDE_SKILLS_DIR="$HOME/.claude/skills"
mkdir -p "$CLAUDE_SKILLS_DIR"
ln -sfn "$AGENTS_SKILLS_DIR/ws" "$CLAUDE_SKILLS_DIR/ws"
echo "  ✓ Linked Claude Code: ~/.claude/skills/ws -> ~/.agents/skills/ws"

# 4. Cursor (~/.cursor/skills/ws) if present
CURSOR_DIR="$HOME/.cursor"
if [[ -d "$CURSOR_DIR" ]]; then
  mkdir -p "$CURSOR_DIR/skills"
  ln -sfn "$AGENTS_SKILLS_DIR/ws" "$CURSOR_DIR/skills/ws"
  echo "  ✓ Linked Cursor: ~/.cursor/skills/ws -> ~/.agents/skills/ws"
fi

# 5. Codex (~/.codex/skills/ws) if present
CODEX_DIR="$HOME/.codex"
if [[ -d "$CODEX_DIR" ]]; then
  mkdir -p "$CODEX_DIR/skills"
  ln -sfn "$AGENTS_SKILLS_DIR/ws" "$CODEX_DIR/skills/ws"
  echo "  ✓ Linked Codex: ~/.codex/skills/ws -> ~/.agents/skills/ws"
fi

echo ""
echo "Done. 'ws' skill is active in OpenCode, Claude Code, and Cursor via shared symlink."
