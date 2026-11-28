---
trigger: glob
globs: "**/*"
---

# Subagent Model Routing Rules

- **Substantive work (user ruling 2026-11-27):** Always use Google `antigravity` / `gemini-4-neon` with `options: {"thought_level": "high"}` for delegated coding, reviews, audits, design authoring, and complex fixes, unless the user explicitly specifies another provider or model.
- **Sync, housekeeping & simple/mechanical tasks (user ruling 2026-11-29):** Use Google `antigravity` / `gemini-4-hydrogen` with matched effort — **never `"low"`, always `"medium"` or higher** (`"medium"` for simple/mechanical edits and routine index/log/continuity syncs; `"high"` when a sync requires non-trivial cross-file synthesis), unless the user explicitly specifies another provider or model.
- **Orchestrator boundary:** Keep the parent orchestrator thread strictly for delegation, gating, and commits — do not perform direct implementation work in the orchestrator thread.
- **Parallelism & barriers:** Up to **6 parallel** non-conflicting lanes; never run concurrent writers on overlapping paths (`10-owner` serial barriers during batch work).
