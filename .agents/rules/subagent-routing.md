---
trigger: glob
globs: "**/*"
---

# Subagent Model Routing Rules

> **Scope by active studio harness / provider:**
> - **Claude Code sessions (`claudeAgent` / `CLAUDE.md` / `.claude/` — user ruling 2026-12-05):** Default to **Claude Opus 5.5 (`claude-opus-5-5`, effort `high`)** for all Claude work (main session, subagents, headless `claude -p`), following `CLAUDE.md`, `default-opus-high.md`, native tools (`Read`, `Grep`, `Agent`), and `.claude/settings.json`, unless the user explicitly specifies another provider or model.
> - **Antigravity-hosted / T3 `delegate_task` orchestration sessions (`antigravity` / `AGENTS.md` + `GEMINI.md` / `.agents/`):** Follow the Gemini Neon / Helium / read-only Opus 5.5 routing matrix, `/swarm`, `run_workflow`, `read_file`, `manage_task`, and `.agents/hooks/guard_shell.py` rules below.

## 1. 3-Model Active Routing Matrix

| Tier / Role | Provider / Model | Thought Level / Effort | Scope & Boundary |
| --- | --- | --- | --- |
| **Parent Orchestrator** | `antigravity` / `gemini-4-neon` (optional `gemini-helium` only for pure content/housekeeping threads) | `high` (`options: {"thought_level": "high"}`) | Strictly delegation, gating, verification summaries, brief `active.md` session-checkpoint appends (only when no Tier-2 `active.md` sync is running), and commits. Zero direct edits to source code, GDDs, `entities.yaml`, `assets/data/`, continuity files, tests, tools, or docs. |
| **Tier 0 — Invariant-Critical** | `antigravity` / `gemini-4-neon` | `high` (`xhigh` only after 2 failed passes on the same invariant) | `world_core` C++17<->GDScript parity, `MoneyLedger` conservation, save/pruning schema, `SessionSuccession`/`GodModeOps`, `RatingService`, threading/races, security/parser lexers, discovery-coupled bugs, GDDs & ADRs. Single-owner end-to-end (no Planner/Executor ping-pong). Remains on Neon until Helium passes a 5-ticket Godot 4.7.1 benchmark gate. |
| **Tier 1 — Bounded, Test-Gated Execution** | `antigravity` / `gemini-helium` | `high` default (`medium` only for strict validator-backed templates/packs; never `low`) | Routine GDScript features/fixes, UI/HUD/l10n fixes, GdUnit4 tests, soak/tooling scripts, staged content packs (`production/staging/`). |
| **Tier 2 — Mechanical Sync & Housekeeping** | `antigravity` / `gemini-helium` | `medium` for 1–2 file mechanical edits; `high` for cross-file synthesis; never `low` | Replaces `gemini-4-hydrogen` on `entities.yaml`, `systems-index.md`, `todo.md`, `decision-log.md`, heavy `active.md` compaction/sync, `{vi,en}.po` sync (never `zh_CN.po`; see `l10n-zh-sync.md`), doc mirroring. |
| **Independent Blind Gate Audit** | `claudeAgent` / `claude-opus-5-5` (separate quota pool) | `high` (`options: {"effort": "high"}`) | Strictly read-only, 1 opening blind audit per phase gate — never coding/fixing in Antigravity-orchestrated runs (2026-12-15 ruling). |

- **Retired / Excluded (subagent / interactive delegation only):** Retire `gemini-4-hydrogen` to break-glass fallback only; `gemini-4-carbon` is rare read-only/capacity fallback; exclude `Orchestrator (Neon/Carbon)` from defaults and `delegate_task` leaves. Batch API pipelines under `l10n-zh-sync.md` / `docs/gemini-ultra-workflows.md` stay on `gemini-4-hydrogen --thinking-level low` and never use `gemini-4-carbon`.
- *All routing defaults yield whenever the user explicitly specifies another provider or model.*

## 2. Orchestration Mechanisms

- **Delegation API:** Always call `orchestrator_capabilities` once per thread and delegate via **`delegate_task`** (on Windows when not directly bound as an MCP tool, pipe JSON to `& C:\Users\xphuo\.t3\userdata\acp\acp-mcp-call.cmd delegate_task -`) instead of native `invoke_subagent`, so model/effort options apply explicitly and T3 child threads settle cleanly.
- **`delegate_task` (default spine):** Default coding and review spine — up to **12 parallel disjoint lanes** (`shared` workspace), or `worktree` for C++/DLL or overlapping refactors.
- **`/swarm` (user-invoked or user-approved ONLY, never unprompted):** Always `kill` workers at phase close (T3 Code does not render the desktop Swarm Overview pane). Choose composition by risk:
  - **Pure Helium (`helium-high`):** multi-wave content/lore campaigns (disjoint `production/staging/`, upfront validator + cross-link contract, early 25–50% QA, single `@qa-merger` for live `assets/data/`), fast 2–4 agent research / Proposer-Critic checks, and routine doc/rule audits.
  - **Mixed Neon + Helium (default for Councils & cross-model debates):** Major architecture / Phase 0 / Release Councils (`2× neon-high` invariant seats + `4× helium-high` breadth seats) — union recall at ~30–40% lower quota cost.
  - **Pure Neon (`neon-high`, rare):** 2–3 seat swarms ONLY for hard Tier-0 architectural/parity/economy/GDD deadlocks where every seat reasons across interdependent invariants.
- **`run_workflow`:** Deterministic Python-orchestrated fan-outs (batch validators, soak/parity matrices, log aggregation).
- **Hard serial barriers (single-owner after parallel lanes finish):** `entities.yaml`, `systems-index.md`, `active.md`, live `assets/data/*`, `world_core` DLL rebuilds, and full `--all --jobs 8` / soak runs.

## 3. Tiered Review Gates

- **Routine slice / docs / test-hygiene:** Fast automated gates + optional `1× helium-high` fast review (~3× faster, 0 FPs; add `neon-high` spot diff only if touching Tier-0).
- **Standard phase / security / parser / invariant gate:** `1× claudeAgent / claude-opus-5-5` (`effort: high`, opening pass on phase gates) + parallel mixed pair (`1× neon-high` `@lead-programmer` + `1–2× helium-high` `@qa-lead` / domain seat — captures union defect recall inside Neon's wall-clock shadow; never self-reviewing own diff).
- **Major architecture / Phase 0 / Release gate:** `1× claudeAgent / claude-opus-5-5` (`effort: high`) + 6-seat mixed Council (`/swarm` with user approval, or 6 parallel read-only `delegate_task` seats otherwise: `@lead-programmer` & `@economy-sim-tester` on `neon-high`; breadth seats `@qa-lead`, `@ux-designer`, `@game-designer`, `@grand-strat-tester` on `helium-high`).
- **Proof-Backed Review Gate:** `BLOCKING` / `P0` / `P1` findings must include runnable proof (repro command, failing test/hash, `file:line` trace, or screenshot; exact conflicting `file:line` for GDDs); test-coverage or docstring gaps are P2/NIT unless they mask an unexecuted CI/hook entrypoint or a live false positive. Unproven claims drop to `SPECULATIVE` (advisory) and never trigger remediation rounds. Pre-flight automated gates must be green before convening Opus or Council; cap remediation loops at **2 rounds** before pausing to re-scope.

## 4. Brief, Escalation & Reliability Rules

- **4-Field Goal-First Delegate Brief:** `Goal` | `Finish Check & Proof` | `Raw Evidence` (file paths/lines/logs, not parent paraphrases) | `Writable Paths` + `Laziness Protocol` (smallest diff, delete dead weight).
- **2-Strike Escalation Ladder:** `helium-medium` -> `helium-high` on 1st failure or `>2 files`; tickets on `helium-high` get at most 1 retry on `helium-high` before escalating to **fresh** `neon-high` on 2nd failure (or immediately on Tier-0 invariant touch or assertion/tolerance weakening); `neon-high` -> `neon-xhigh` only after 2 failed passes on the same invariant. Escalation handoffs must include **`Attack the Premise`** (the shared assumption tested and disproved).
- **Resume vs. Fresh Split:** Use `t3_thread_send(threadId=<childThreadId>, message="...", mode="auto")` ONLY for same-task operational interruptions (accidental Stop, T3 restart, quota hit, mid-turn ACP disconnect — not completed-turn stream-close hangs; see below). Spawn a **fresh `delegate_task`** with a consolidated brief for bug retries, 2-strike Helium->Neon escalations, scope pivots, or new reviews/post-fix re-checks.
- **Two-speed verification loop:** Targeted tests/fast validators in inner loop; full `--all --jobs 8`, `crawl_ui.gd`, and 800s soaks at phase gates only.
- **Visual screenshot isolation:** Use disposable short-lived `delegate_task` workers for inspecting live Vulkan screenshots (prevents 24 MiB `mediaresolve` parent brick).
- **Windows shell hygiene:** `.agents/hooks/guard_shell.py` blocks bare `grep`/`egrep`/`fgrep` and `bash -c '...grep...'`; use `Select-String`, `git grep`, `python -I`, or `read_file`, and kill any accidentally backgrounded non-daemon task via `manage_task(Action="kill")` before ending turn.
- **ACP stream-close hang recovery:** Never poll running delegates (`task_status`, `sleep`, watchers, `Monitor`, `ScheduleWakeup`). If a child finishes without waking the parent (frozen `assistant_message` while status stays `"running"`), inspect via `t3_thread_read(view="activity")`, harvest the output, cancel cleanly with `task_cancel` (never `t3_thread_interrupt`), and verify disk outputs. Recommend restarting T3 Code at the next clean checkpoint if stream-close drops recur late in a heavy session.

## Disk Hygiene & Post-Usage Cleanup

1. **Lean Rust Swarm Slots (Windows PDB/Incremental Cap):**
   - All parallel Rust swarm/verification lanes using `CARGO_TARGET_DIR=v2/.targets/slot-*` MUST set `CARGO_INCREMENTAL=0` and `CARGO_PROFILE_TEST_DEBUG=0` (and `CARGO_PROFILE_DEV_DEBUG=0` for check/clippy/test-only lanes) unless debugging a crash backtrace, preventing 100 MB `.pdb` + incremental cache accumulation per compile hash.
   - Read-only review/interrogation agents MUST NEVER create a new `CARGO_TARGET_DIR` slot (reuse static inspection or existing target dirs only when explicitly authorized).
   - Reuse at most `slot-1..8` across waves — NEVER invent ad-hoc `slot-cl04` / `slot-perf` / `slot-foo` directories.
2. **Mandatory Post-Wave Cleanup Barrier (Closeout Gate):**
   - Immediately after EVERY wave commit lands on `main-rust`:
     1. Remove every merged wave worktree (`git worktree remove <path>` + `git worktree prune`) and delete its merged local `t3/*` branch (`git branch -D <branch>` only after verifying its diff is committed on `main-rust`).
     2. Delete any zero-commit aborted/rate-limited `t3-*` worktrees immediately after confirming `0` commits ahead and no needed edits.
     3. Clean wave `v2/.targets/slot-1..8` (via `python -I v2/tools/dev/cleanup_artifacts.py --clean-slots all --apply`) once the wave Swarm workers are killed, keeping only `v2/target` (or recreating fresh slots on the next wave).
3. **Per-Lane Self-Cleanup (Before Commit / Done Receipt):**
   - Every Web/Playwright worktree agent MUST delete temporary port-override Playwright configs, temp patch files, and `test-results/` / `playwright-report/` before creating its local commit.
   - Every Rust agent MUST remove any temporary scratch files / scratch tests before posting `[done]`.
