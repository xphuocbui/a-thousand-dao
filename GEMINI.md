# Project rules for Antigravity sessions

> **ACTIVE PRIMARY BRANCH (`main-rust`)**
> - **`main-rust`** is now the **new primary/main development branch** for *Ten Thousand Daos* (v2 Rust + Electron + Web rewrite, promoted after Waves 16–23b closeout).
> - Legacy Godot branch **`main`** is **kept intact (do not delete or overwrite)** until explicitly confirmed ready for deprecation; do not commit new v2 feature work to `main`.

`AGENTS.md` and `.agents/` (Antigravity Game Studios, same 1.3.0 base as `.claude/`)
carry the studio rules, skills and agents. This file adds what is specific to this repo.
How the two studio layers fit, how to update them (`/update-studio`) and how to fix
them: `docs/studio-layers.md`.

## Read first, every session
1. The user's standing rules: `C:\Users\xphuo\.claude\projects\C--Users-xphuo-IdeaProjects-my-game\memory\MEMORY.md`,
   then every memory file relevant to your task. They bind as much as AGENTS.md. Read only, never edit.
2. `production/session-state/active.md` (long; read the end first).

## Orchestrator & Subagent Routing (Default)
- **Parent orchestrator:** `antigravity` / `gemini-4-neon` (`options: {"thought_level": "high"}`; optional `gemini-helium` `high` only for pure content/housekeeping threads). Strictly delegation, gating, verification summaries, brief `active.md` session-checkpoint appends (only when no Tier-2 `active.md` sync is running), and commits — zero direct edits to source code, GDDs, `entities.yaml`, `assets/data/`, continuity files, tests, tools, or docs.
- **Delegation:** Call `orchestrator_capabilities` once per thread and delegate via **`delegate_task`** (on Windows when unbound, pipe JSON to `& C:\Users\xphuo\.t3\userdata\acp\acp-mcp-call.cmd delegate_task -`) instead of native `invoke_subagent`.
- **3-model matrix:** Tier 0 invariant-critical / GDDs / ADRs -> `gemini-4-neon` (`high`; `xhigh` only after 2 failed passes). Tier 1 bounded execution / tests / staging packs -> `gemini-helium` (`high` default; `medium` only for strict validator-backed templates; never `low`). Tier 2 mechanical sync & housekeeping -> `gemini-helium` (`medium` 1–2 files; `high` cross-file; never `low`; `{vi,en}.po` sync only, never `zh_CN.po`). Blind gate audit -> `claudeAgent` / `claude-opus-5-5` (`options: {"effort": "high"}`, read-only, 1 opening pass/gate). Subagent/interactive delegation only: `gemini-4-hydrogen` retired to break-glass fallback (Batch API pipelines under `l10n-zh-sync.md` / `docs/gemini-ultra-workflows.md` stay on `gemini-4-hydrogen --thinking-level low`); `gemini-4-carbon` rare read-only/capacity fallback (never Batch API); `Orchestrator (Neon/Carbon)` excluded.
- **Mechanisms & barriers:** `delegate_task` is the default spine (up to 12 parallel disjoint lanes, `worktree` for C++/DLL or overlapping refactors); `/swarm` only when user-invoked/approved (multi-wave content, Debate Councils, 2-agent Proposer/Critic; always `kill` workers at phase close); `run_workflow` for deterministic fan-outs. Serial barriers: `entities.yaml`, `systems-index.md`, `active.md`, live `assets/data/*`, `world_core` DLL rebuilds, full `--all --jobs 8` / soak runs.
- **Gates, briefs & escalation:** Proof-backed review gate (`BLOCKING`/`P0`/`P1` need runnable proof; 2-round remediation cap); 4-field brief (`Goal` | `Finish Check & Proof` | `Raw Evidence` | `Writable Paths` + `Laziness Protocol`); 2-strike escalation (`helium-medium` -> `helium-high` on 1st failure or `>2 files`; max 1 `helium-high` retry before fresh `neon-high` on 2nd failure -> `neon-xhigh` with `Attack the Premise`); `t3_thread_send` only for operational interruptions, fresh `delegate_task` for retries/escalations/re-checks.
- Full rules (review tiers, two-speed loop, Vulkan screenshot isolation, shell guard, ACP recovery): `.agents/rules/subagent-routing.md` (mirrored in `.claude/rules/subagent-routing.md`).

## Headless jobs
A task that waives the ask-first protocol ("May I write...", drafts, approval) waives it
whether it names CLAUDE.md or AGENTS.md: write the files the task names without asking.

## Shared repo, two harnesses
- Another session (Claude Code or Antigravity) may share this checkout. Commit only when
  the user or your task says so, and only your own paths: `git commit -- <paths>`.
  Conventional Commits, task or doc reference in the body.
- Never run `rm -rf`, `git reset --hard`, `git clean -f`, `git push --force`, `git stash`, or `rmdir /s`
  (`.agents/hooks.json` blocks these destructive commands plus direct `GdUnitCmdTool.gd` and bare `grep`/`egrep`/`fgrep`).
- Never edit `design/gdd/*` or the entity registry unless the task says so.
- Python: `python -I`. Shell: Git Bash on Windows.
- **Default GdUnit4 test runner:** Use `python -I tools/run-tests-balanced.py <paths...>` (or `--all --jobs 8`, max 8 jobs); see `.agents/rules/test-runner.md`.
- **Fast pre-push gate:** `python -I tools/check.py` (add `--scripts` to parse-check changed `.gd` files, `--only <gates>`, or `--json`).
- **Project references & worktree setup:** system-to-GDD-to-test index in `docs/code-map.md`, fast GDScript symbol/caller index via `python -I tools/qa/gd_index.py` (`docs/gd-index.md`), runtime/screenshot/test flags in `docs/cli-flags.md`, linked worktree setup & `user://` save isolation via `python -I tools/dev/setup_worktree.py`, and full driving guide in `docs/how-to-drive.md`.
- Use the `.agents/` copies of skills, rules and docs; read a `.claude/` file only when a task names it.
  A project rule added to `.claude/rules/` must also go in `.agents/rules/` (with `trigger: glob` frontmatter).
