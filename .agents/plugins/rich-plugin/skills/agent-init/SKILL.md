---
name: agent-init
description: "Set up the RichPlugin agent stack in the current project (.agents/stack.json, vault folders, .gitignore, and AI/ML API config check). Never overwrites existing files."
---

# Initialize project for RichPlugin (Antigravity + AI/ML API)

Run the initializer script on the current workspace:

```bash
bash .agents/plugins/rich-plugin/scripts/init.sh "$PWD"
```

It only creates what is missing and never overwrites existing files. It also auto-detects `typecheck`, `lint`, and `test` commands for Node/TypeScript, Python, Go, and Rust projects when creating `.agents/stack.json`.

After running it, tell the user in plain words:
1. What it created or skipped (from the script output).
2. If `~/.config/rich-plugin/env` does not exist yet (or is still using placeholders), remind them to configure their `AIMLAPI_API_KEY` (and optional `AIMLAPI_FALLBACK_MODELS`) once in `~/.config/rich-plugin/env` (used across all plugged-in projects; optional per-project overrides can go in `.env`).
3. To verify `.agents/stack.json` matches the project's `typecheck`, `lint`, and `test` commands.

Do not read or print `.env` or `~/.config/rich-plugin/env`.
