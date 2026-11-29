---
trigger: glob
globs: "**/*"
---

# Subagent Model Routing Rules

- **Delegation mechanism:** Always call `orchestrator_capabilities` once per thread and delegate via **`delegate_task`** (on Windows when not directly bound as an MCP tool, pipe JSON to `& C:\Users\xphuo\.t3\userdata\acp\acp-mcp-call.cmd delegate_task -`) instead of native `invoke_subagent`, so model/effort options apply explicitly and T3 subagent threads settle cleanly.
- **Substantive work (user ruling 2026-11-27):** Always use Google `antigravity` / `gemini-4-neon` with `options: {"thought_level": "high"}` for delegated coding, reviews, audits, design authoring, and complex fixes, unless the user explicitly specifies another provider or model.
- **Sync, housekeeping & simple/mechanical tasks (user ruling 2026-11-29):** Use Google `antigravity` / `gemini-4-hydrogen` with matched effort — **never `"low"`, always `"medium"` or higher** (`"high"` for multi-file syncs or cross-file synthesis; `"medium"` only for tiny 1–2 file mechanical edits; never `"low"`), unless the user explicitly specifies another provider or model.
- **Orchestrator boundary:** Keep the parent orchestrator thread strictly for delegation, gating, verification summaries, and commits — do not perform direct implementation work (editing GDDs, `entities.yaml`, continuity files, or source code) in the orchestrator thread.
- **Parallelism & barriers:** Up to **6 parallel** non-conflicting lanes; never run concurrent writers on overlapping paths (`10-owner` serial barriers during batch work; `entities.yaml` and continuity files run serially after parallel lanes finish).
- **Stream-close hang recovery (Antigravity ACP):** Never poll running delegates (`task_status`, `sleep`, watchers, `Monitor`, `ScheduleWakeup`). If the user reports a child thread finished without waking the parent (Antigravity ACP stream-close drop where status stays `"running"` with a frozen `assistant_message`), inspect via `t3_thread_read(view="activity")`, harvest the finished message, cancel cleanly with `task_cancel` (never `t3_thread_interrupt`), verify disk outputs, and recommend restarting T3 Code at the next clean checkpoint if drops recur late in a heavy session.
