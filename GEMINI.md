# Project rules for Antigravity sessions

`AGENTS.md` and `.agents/` (Antigravity Game Studios, same 1.3.0 base as `.claude/`)
carry the studio rules, skills and agents. This file adds what is specific to this repo.
How the two studio layers fit, how to update them (`/update-studio`) and how to fix
them: `docs/studio-layers.md`.

## Read first, every session
1. The user's standing rules: `C:\Users\xphuo\.claude\projects\C--Users-xphuo-IdeaProjects-my-game\memory\MEMORY.md`,
   then every memory file relevant to your task. They bind as much as AGENTS.md. Read only, never edit.
2. `production/session-state/active.md` (long; read the end first).

## Orchestrator & Subagent Routing (Default)
- The parent session is strictly an **orchestrator** (delegation, gating, verification summaries, and commits). Do NOT edit GDDs, `entities.yaml`, continuity files, or source code directly in the parent thread.
- Always call `orchestrator_capabilities` once per thread and delegate via **`delegate_task`** (on Windows when not directly bound as an MCP tool, pipe JSON to `& C:\Users\xphuo\.t3\userdata\acp\acp-mcp-call.cmd delegate_task -`) instead of native `invoke_subagent` so model/effort options apply explicitly and T3 subagent threads settle cleanly.
- **Substantive work** (GDD authoring, `/design-review`, complex fixes, coding, audits): `antigravity` / `gemini-4-neon` with `options: {"thought_level": "high"}`.
- **Mechanical / housekeeping syncs** (`entities.yaml`, `systems-index.md`, `todo.md`, `decision-log.md`, `active.md`, simple edits): `antigravity` / `gemini-4-hydrogen` with `options: {"thought_level": "medium"}` (or `"high"` for cross-file synthesis; never `"low"`).
- **Parallelism & barriers:** Up to 6 non-overlapping lanes; never run concurrent writers on overlapping paths (`entities.yaml` and continuity files run serially after parallel lanes finish).
- **`/swarm` vs `delegate_task` (user ruling 2026-12-06):** Recommend **`/swarm`** (only start when the user invokes or approves it) for multi-wave, cross-referenced content campaigns (stories, dialogue, hooks, quests, place lore, live QA loops) where persistent worker memory and peer `@mentions` compound across rounds—enforcing strict disjoint staging files, an upfront checker + shared cross-link contract, and a single `@qa-merger` writer for `assets/data/`. Use **`delegate_task`** for one-shot coding/engineering tasks, git worktree isolation, cross-provider routing, or interactive daytime runs where per-child progress in the T3 Code sidebar matters.
- See `.agents/rules/subagent-routing.md` for full routing rules.

## Headless jobs
A task that waives the ask-first protocol ("May I write...", drafts, approval) waives it
whether it names CLAUDE.md or AGENTS.md: write the files the task names without asking.

## Shared repo, two harnesses
- Another session (Claude Code or Antigravity) may share this checkout. Commit only when
  the user or your task says so, and only your own paths: `git commit -- <paths>`.
  Conventional Commits, task or doc reference in the body.
- Never run `rm -rf`, `git reset --hard`, `git clean -f`, `git push --force` or `git stash`
  (`.agents/hooks.json` blocks them).
- Never edit `design/gdd/*` or the entity registry unless the task says so.
- Python: `python -I`. Shell: Git Bash on Windows.
- **Default GdUnit4 test runner:** Use `python -I tools/run-tests-balanced.py <paths...>` (or `--all --jobs 8`, max 8 jobs); see `.agents/rules/test-runner.md`.
- **Fast pre-push gate:** `python -I tools/check.py` (add `--scripts` to parse-check changed `.gd` files, `--only <gates>`, or `--json`).
- **Project references & worktree setup:** system-to-GDD-to-test index in `docs/code-map.md`, fast GDScript symbol/caller index via `python -I tools/qa/gd_index.py` (`docs/gd-index.md`), runtime/screenshot/test flags in `docs/cli-flags.md`, linked worktree setup & `user://` save isolation via `python -I tools/dev/setup_worktree.py`, and full driving guide in `docs/how-to-drive.md`.
- Use the `.agents/` copies of skills, rules and docs; read a `.claude/` file only when a task names it.
  A project rule added to `.claude/rules/` must also go in `.agents/rules/` (with `trigger: glob` frontmatter).
