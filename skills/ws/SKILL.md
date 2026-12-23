---
name: ws
description: AI Agent Workspace Orchestrator & Multi-Repo Manager for Git worktrees, codebase-memory-mcp semantic graphs, and GitHub Actions deployment tracking. Use when creating task workspaces, mounting repositories, switching ticket contexts, indexing AST graphs, or tracking deployment runs.
---

# `ws` — AI Agent Workspace Orchestrator

`ws` manages task-isolated multi-repository Git worktrees in `~/workspaces/<TICKET>-<name>`. It pairs shared bare mirrors (`~/.cache/ws/repos/`) with automatic `codebase-memory-mcp` AST code intelligence indexing and GitHub Actions deployment tracking.

---

## When to Use `ws`

- **Starting a new task or JIRA ticket:** Create an isolated multi-repo workspace (`ws create`).
- **Working across multiple microservices:** Mount related services into one folder without cloning multiple times (`ws add`).
- **Checking task status & uncommitted edits:** Inspect all active workspaces and dirty git status (`ws list`).
- **Renaming ticket or scope:** Update workspace ticket key, slug, or notes cleanly (`ws update-details` / `ws rename`).
- **Indexing codebase knowledge graph:** Trigger AST indexing via codebase-memory-mcp (`ws reindex`).
- **Finishing a ticket:** Safely tear down worktrees while preserving unpushed branches in the mirror (`ws prune`).
- **Tracking deployments:** Monitor GitHub Actions runs with 1-minute auto-polling and completion alerts (`ws track`).
- **System readiness & updates:** Verify agent tools (`ws doctor`) and self-update toolchains (`ws update`).

---

## Core CLI Commands

### 1. List Workspaces
```bash
# Human-readable table with repos, branches, dirty file counts, and CMB status
ws list

# Machine-readable JSON output for automated agent planning
ws list --json
```

### 2. Create Task Workspace
```bash
# Format: ws create <ticket> <name-slug> <repo...>
ws create FINX-1234 credit-note-application multiplier-frontend billing-service

# Mount all repositories in organization catalog
ws create FINX-1234 full-stack-task --all
```
- Workspace path: `~/workspaces/<TICKET>-<slug>/`
- Automatically creates git worktrees on branch `<TICKET>`.
- Generates `workspace.md`, `.ws.json`, `.mcp.json`, and `opencode.json`.
- Automatically indexes AST semantic graph via `codebase-memory-mcp`.

### 3. Add & Remove Repositories
```bash
# Mount an extra repository into an existing workspace
ws add FINX-1234-credit-note-application accounting-notification-service

# Remove repository from workspace (branch is safely preserved in bare mirror)
ws remove FINX-1234-credit-note-application billing-service [--force]
```

### 4. Update Workspace Details & Rename
```bash
# Update ticket ID, name slug, or notes
ws update-details FINX-1234-credit-note-application --ticket FINX-5678 --name new-billing --notes "Updated task scope"

# Quick rename workspace slug
ws rename FINX-1234-credit-note-application billing-v2
```
- Renames directory in `~/workspaces/`.
- Renames git branches in mounted worktrees if ticket changed.
- Automatically repairs git worktree bidirectional pointers (`git worktree repair`).
- Updates `.ws.json`, `workspace.md`, MCP configs, and re-indexes code graph.

### 5. Re-index Semantic Code Graph
```bash
ws reindex FINX-1234-credit-note-application
```
- Updates AST code intelligence index in `.codebase-memory/`.
- Enables cross-repo symbol lookups, function call traces, and route graphs.

### 6. Prune Workspace
```bash
# Safe prune (blocks if any repo has uncommitted/dirty files)
ws prune FINX-1234-credit-note-application

# Force prune (discards uncommitted worktree edits; branches stay in mirror)
ws prune FINX-1234-credit-note-application --force
```

### 7. Track GitHub Actions Deployment
```bash
# Track deployment run with 1-min auto-polling and desktop notification
ws track https://github.com/Multiplier-Core/customer-integration-service/actions/runs/49233712618

# List tracked deployment runs and statuses
ws track

# Clear completed runs
ws track --clear
```

### 8. System Doctor & Toolchain Update
```bash
# Verify prerequisites, git auth, and coding agents
ws doctor

# Auto-fix missing prerequisites
ws doctor --fix

# Update all installed tools, agents, and sync LiteLLM model catalog
ws update
```

---

## Agent Guidelines & Best Practices

1. **Working Directory:** When working on a ticket, navigate to `~/workspaces/<TICKET>-<name>/` instead of editing root repositories directly.
2. **Multiple Services:** When changes span frontend and backend, mount both in the same workspace using `ws add`.
3. **AST Graph Queries:** Inside the workspace, use `codebase-memory-mcp` tools (`search_graph`, `query_graph`, `trace_path`) for accurate cross-service references.
4. **Safety Contract:** `ws prune` never deletes branches in `~/.cache/ws/repos/`. Re-creating a pruned workspace restores all unpushed commits instantly.
