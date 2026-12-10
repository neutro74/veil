# Clean Claude Code (without --bare)

Verified against Claude Code `2.1.340` (`claude --help`).

`--bare` is the only flag that fully turns off auto-memory and `CLAUDE.md` auto-discovery, but it also
forces `ANTHROPIC_API_KEY` auth (OAuth/keychain are never read). If you want to stay on your normal
login, use this isolated-config recipe instead.

## Two earlier errors, explained

- `--mcp-config '{}'` → `Invalid MCP configuration: mcpServers: Invalid input: expected record, received undefined`.
  `--mcp-config` needs an object with an `mcpServers` record (`'{"mcpServers":{}}'`). Simpler: omit it and
  keep only `--strict-mcp-config` (that already means "load no MCP servers").
- `--no-session-persistence` → `only works with --print`.
  It is a print/one-shot flag. Interactive sessions cannot use it; use the interactive recipe below and
  delete the isolated config dir when done. The one-shot recipe keeps it.

## Interactive (normal login) — Bash

```bash
mkdir -p /tmp/opencode/cc-clean && cd /tmp/opencode/cc-clean

CLAUDE_CONFIG_DIR=/tmp/opencode/cc-clean/.claude \
claude --strict-mcp-config \
  --disable-slash-commands \
  --no-chrome \
  --settings '{}' \
  --add-dir /home/davidc/shroud-ui \
  --append-system-prompt 'You are a UI-only frontend engineer. Do not read or modify executor, engine, or backend files. Work only inside the added directory.'
```

## Interactive (normal login) — Fish

```fish
mkdir -p /tmp/opencode/cc-clean; cd /tmp/opencode/cc-clean
env CLAUDE_CONFIG_DIR=/tmp/opencode/cc-clean/.claude claude --strict-mcp-config --disable-slash-commands --no-chrome --settings '{}' --add-dir /home/davidc/shroud-ui --append-system-prompt 'You are a UI-only frontend engineer. Do not read or modify executor, engine, or backend files. Work only inside the added directory.'
```

Interactive sessions are still written, but under `/tmp/opencode/cc-clean/.claude`, not your normal
profile. To forget everything afterwards:

```bash
rm -rf /tmp/opencode/cc-clean
```

## One-shot, truly no session written (Bash)

```bash
mkdir -p /tmp/opencode/cc-clean && cd /tmp/opencode/cc-clean
CLAUDE_CONFIG_DIR=/tmp/opencode/cc-clean/.claude \
claude --no-session-persistence --strict-mcp-config --disable-slash-commands \
  --no-chrome --settings '{}' --add-dir /home/davidc/shroud-ui \
  -p 'Your one-shot prompt here'
```

Fish:

```fish
mkdir -p /tmp/opencode/cc-clean; cd /tmp/opencode/cc-clean
env CLAUDE_CONFIG_DIR=/tmp/opencode/cc-clean/.claude claude --no-session-persistence --strict-mcp-config --disable-slash-commands --no-chrome --settings '{}' --add-dir /home/davidc/shroud-ui -p 'Your one-shot prompt here'
```

## What each part does

- `CLAUDE_CONFIG_DIR=/tmp/opencode/cc-clean/.claude` — fresh config dir: no user settings, no user
  `CLAUDE.md`, no cached memory, no installed plugins/skills from your normal profile.
- `--strict-mcp-config` — ignore all user/project MCP servers; with no `--mcp-config`, none are loaded.
- `--disable-slash-commands` — no skills/commands resolve.
- `--no-chrome` — no browser extension connection.
- `--settings '{}'` — an empty settings document for this run.
- `--add-dir /home/davidc/shroud-ui` — grants access to the target directory without making it the
  working directory.
- Empty cwd (`/tmp/opencode/cc-clean`) — no project `.claude/` and no `CLAUDE.md` in the tree.
- `--no-session-persistence` + `-p` — one-shot only; nothing is written to session history.

If you specifically want an explicit empty MCP config, the valid form is:

```bash
claude --strict-mcp-config --mcp-config '{"mcpServers":{}}' ...
```

## Caveat

Without `--bare`, auto-memory and `CLAUDE.md` discovery are not *disabled*, only made inert by the
empty cwd + fresh config dir. If it still reports loading something, run it from a deeper empty
directory and confirm `CLAUDE_CONFIG_DIR` points at the fresh path.

## Verify it is clean

```bash
cd /tmp/opencode/cc-clean
CLAUDE_CONFIG_DIR=/tmp/opencode/cc-clean/.claude \
claude --no-session-persistence --strict-mcp-config --disable-slash-commands \
  -p 'List any CLAUDE.md, memory files, MCP servers, or skills you loaded. Print "none" if empty.'
```
