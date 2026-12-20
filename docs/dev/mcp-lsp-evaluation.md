# MCP & GDScript LSP Worktree Evaluation (Godot 4.7.1 / Windows)

*Evaluated 2026-12-20 in worktree `t3-agent-friendly-workf-a4bd924e5083f3e2` (branch `t3/agent-friendly-workflow`) on Windows with Godot `4.7.1.stable.official.a13da4feb`, Node `v22.19.0`, and Python `3.15.2`. All downloads, builds, and scratch projects were isolated under `$env:TEMP\ttd-mcp-lsp-trial\` with zero commits or persistent repo mutations.*

---

## 1. Executive Verdict

| Candidate | Verdict | Summary Rationale |
|---|---|---|
| **GDScript LSP** (`Sods2/claude-code-gdscript-lsp` + Godot 4.7.1 `--editor --headless --lsp-port`) | **Optional (Opt-In, Single-Session Only)** | Works accurately on Godot 4.7.1 Windows (`6 ms` live type diagnostics on normal files, `38–235 ms` cross-file go-to-definition and hover), **but** incurs a **33–39 s** cold boot, **1.25–2.13 GB RAM** per daemon, `EditorFileSystem` working-tree noise (`default_bus_layout.tres` LF rewrite + auto-created `.uid` files), and **6.3 s** tail latency on 23k-line files (`map_screen.gd`). Worth enabling only for long single-worktree Claude Code refactor sessions (or when the Godot GUI editor is already open). |
| **Runtime MCP** (`Erodenn/godot-mcp-runtime` v4.0.1) | **Skip (Default) / Optional Niche** | Verified compatible with Godot 4.7.1 Windows (`background: true` screenshots, UI tree inspection, `simulate_input`, and live `run_script` all pass), **but** adds **43 tools / ~30.1K schema tokens** (`120,448 bytes`) to non-lazy MCP clients, transiently mutates `project.godot` (injects `McpBridge` autoload), **permanently appends `.mcp/` to `.gitignore`** (dirtying `git status`), and overlaps heavily with our zero-mutation native CLI/QA stack. Keep opt-in only for ad-hoc interactive live-UI debugging. |

---

## 2. Measured Benchmark Table

### 2.1 Godot 4.7.1 Headless LSP (`--editor --headless --lsp-port`) + `claude-code-gdscript-lsp`

Tested directly against this worktree (`1,089` `.gd` scripts, `23` scenes) using isolated `APPDATA` from `python -I tools/dev/setup_worktree.py --env`.

| Metric | Measured Result | Notes |
|---|---|---|
| **Cold startup to TCP accept** | **14.20 s** | First run with fresh isolated `APPDATA` |
| **Cold `initialize` response** | **24.84 s** (**39.03 s** total to first ready) | Runs `first_scan_filesystem` + class cache + layout init |
| **Warm startup to TCP accept** | **11.52 s** | Second run reusing warm isolated `APPDATA` |
| **Warm `initialize` response** | **21.92 s** (**33.44 s** total to first ready) | Re-connecting to an already-running daemon took **30.76 ms** |
| **Memory & CPU (real engine child)** | **1,254.8 MB WS** (startup) -> **2,133.7 MB WS** (`2,169.2 MB` private, **35.47 CPU-s**, 29 threads) after queries | `Godot_v4.7.1-stable_win64_console.exe` is a 6.4 MB wrapper; the child `Godot_v4.7.1-stable_win64.exe` holds the 2.1 GB footprint |
| `breakdown.gd` (150 lines) — `didOpen` / `didChange` live type-error diagnostics | **11.19 ms** / **6.11 ms** | Caught injected `"Cannot assign a value of type String as int"` accurately in-memory |
| `breakdown.gd` (150 lines) — `documentSymbol` | **1.35 ms** (direct TCP) / **67.51 ms** (via Node `gdscript-lsp-bridge`) | Node bridge roundtrip (boot + `initialize` + `documentSymbol` + exit): **116.73 ms**, exit `0` |
| `game_session.gd` (16,784 lines) — `didOpen` diagnostics | **2,627.81 ms** | Returned 7 diagnostics |
| `game_session.gd` (16,784 lines) — `documentSymbol` | **17.91 ms** | Returned 1 top-level + **601** child symbols |
| `game_session.gd` — `definition` (`Character`) | **38.38 ms** | Resolved to `src/gameplay/character/character.gd:1` |
| `game_session.gd` — cross-file `definition` / `hover` (`TribulationRules.is_enabled`) | **234.57 ms** / **214.38 ms** | Resolved to `src/gameplay/tribulation/tribulation_rules.gd:26`; hover returned full signature + doc comment |
| `map_screen.gd` (23,442 lines) — `documentSymbol` / `definition` (`_win`) | **136.95 ms** (1,118 children) / **6,289.42 ms** | Accurate (`map_screen.gd:416`), but >6 s on a 23k-line file |
| **Side effects on `project.godot`** | **None** (`git diff project.godot` empty) | Safe for `project.godot` |
| **Side effects on working tree & `.godot/`** | **Dirty working tree** | Rewrote `default_bus_layout.tres` line endings (CRLF -> LF); auto-created 2 missing `.uid` files (`tests/unit/ui/observer_world_pulse_and_lenses_test.gd.uid`, `tools/qa/capture_ui_motion_evidence.gd.uid`); updated `.godot/editor/`, `.godot/uid_cache.bin`, `.godot/global_script_class_cache.cfg` mtime (zero git diff on class cache) |
| **Windows + Godot 4.7.1 compatibility** | **Works with caveats** | `shutdown` returns `-32601 Method not found` and daemon stays running after `exit`; console wrapper requires process-tree kill (`taskkill /F /T /PID`); upstream `scripts/install.sh` & `start-godot-lsp.sh` are bash-only and lack `APPDATA` isolation |

**Harness compatibility note:** `claude-code-gdscript-lsp` ships a Claude Code plugin manifest (`.claude-plugin/marketplace.json` `lspServers`), so it integrates with **Claude Code** terminal sessions (0 runtime npm deps in its ~200-line Node stdio-to-TCP bridge). For MCP-only clients (Antigravity, Cursor, etc.), `@ryanmazzolini/minimal-godot-mcp` (Node 22+) connects to the same Godot LSP TCP port and exposes `get_diagnostics` + `scan_workspace_diagnostics` over MCP.

---

### 2.2 `godot-mcp-runtime` v4.0.1 (`Erodenn/godot-mcp-runtime`)

Read-only `check_project` was tested against this worktree; full mutating/runtime lifecycle (`validate`, `run_project`, `get_ui_elements`, `take_screenshot`, `simulate_input`, `run_script`, `stop_project`) was tested against a throwaway Godot 4.7 Forward+ scratch project in `$env:TEMP\ttd-mcp-lsp-trial\scratch-proj` with `GODOT_MCP_DISABLE_ELICITATION=true`.

| Metric | Measured Result | Notes |
|---|---|---|
| **MCP server boot + `initialize`** | **248.74 ms** | Node `v22.19.0`, `dist/index.js` |
| **`tools/list` latency & schema size** | **3.91 ms** — **43 tools**, **120,448 bytes (~30.1K tokens)** | Significant context-window cost on clients that eagerly inject MCP tool schemas |
| **`check_project` (this worktree, read-only)** | **73.02 ms** | Detected Godot `4.7.1.stable.official.a13da4feb`, `23` scenes, `1,089` scripts, zero repo writes |
| **`validate` (headless `godot_operations.gd`, scratch `main.gd`)** | **292.14 ms** | Passed cleanly (`valid: true, errors: []`) on Godot 4.7.1 |
| **`run_project` (`background: true`, scratch scene)** | **1,172.60–1,483.16 ms** | Window hidden on Windows; auto-selected free TCP bridge port; real game boot on Ten Thousand Daos is much heavier (~25–35 s uncached world gen, or a few seconds with cached test world) |
| **`get_ui_elements`** | **12.17 ms** | Returned all 5 visible `Control` nodes with rects, text, and clipping metadata |
| **`take_screenshot` (`responseMode: "path_only"`)** | **62.94–64.82 ms** | Captured `1152x648` PNG in `background: true` mode with `likelyBlank: false` and pixel color stats |
| **`simulate_input` (`click_element` on `ClickBtn`)** | **18.47 ms** | Fired `pressed` signal and returned live UI delta (`StatusLabel`: `"Clicks: 1"`) |
| **`run_script` (live GDScript on `SceneTree`)** | **8.48 ms** | Compiled and returned live dictionary `{"clicks": 1, "label": "Clicks: 1"}` |
| **`stop_project`** | **166.35 ms** | Stopped Godot process tree cleanly and removed injected `McpBridge` autoload |
| **Side effects DURING `run_project`** | **Mutates `project.godot` + `.gitignore` + `.mcp/`** | Adds `[autoload] McpBridge="*res://.mcp/godot-runtime/bridge/mcp_bridge.gd"` to `project.godot`; creates `.mcp/.gdignore`, `.mcp/godot-runtime/bridge/mcp_bridge.gd`, and `owners/<pid>-<id>.json` |
| **Side effects AFTER `stop_project`** | **`project.godot` clean; `.gitignore` & `.mcp/` dirty** | `project.godot` matched pre-launch byte-for-byte after clean stop, **but `.gitignore` retained the appended `.mcp/` line** and `.mcp/.gdignore` + `.mcp/godot-runtime/screenshots/*.png` remained on disk |
| **Windows + Godot 4.7.1 compatibility** | **Full pass** | `@warning_ignore_start(...)` in `mcp_bridge.gd` / `godot_operations.gd` compiles cleanly on 4.7.1; `background: true` renders non-blank screenshots on Windows; parent-watch auto-cleans if server is killed (except attach mode or simultaneous machine crash) |

**Security & multi-agent notes:**
- `godot-mcp-runtime` v4.0 removed its prior GDScript static policy scanner (`SECURITY.md`): `run_script` executes arbitrary GDScript with full OS user permissions.
- While a runtime session is active, `project.godot` carries the transient `McpBridge` autoload line. Concurrent headless tooling, `git status` checks, or parallel agent lanes sharing the same checkout will see a modified `project.godot` and `.gitignore` (never share one worktree between `godot-mcp-runtime` and other git/test lanes).
- **`RatingWorkerPool` autoload caveat:** Because `McpBridge` is injected into `project.godot` `[autoload]`, Godot loads it in **every** spawned child engine process before `AppBootstrap._ready()` runs — including headless `RatingWorkerPool` rating workers (`--rating-worker` / `TTD_RATING_WORKER=1`). Always launch `godot-mcp-runtime` sessions with `--ratings-off` (or `--set combat_rankings.enabled=false`) so child rating workers do not spin up duplicate `McpBridge` autoloads or contend on bridge files/ports.

---

## 3. Why Our Native Tooling Covers Most Needs

This branch already ships purpose-built, zero-mutation, deterministic tools that cover nearly every workflow `godot-mcp-runtime` and `gdscript-lsp` target—without `project.godot` edits, `.gitignore` drift, 30K-token MCP schemas, or 2.1 GB resident editor daemons:

| Need | Native Tooling in This Repo | Why It Beats External MCP / LSP Here |
|---|---|---|
| **Stateful gameplay stepping & inspection** | Headless Debug Terminal (`--json --stay-open`, `--commands`, `--cmd`) — see [`docs/debug-terminal.md`](../debug-terminal.md) | **5–500 ms** per command on one live world boot; structured NDJSON (`data` + `changes` diffs); zero GUI windows; zero `project.godot` mutation; works identically in Claude Code, Antigravity, and CI |
| **Multi-screen visual screenshots & metrics** | [`tools/qa/capture_screen.gd`](../../tools/qa/capture_screen.gd) + `ttd.run_log.v1` JSONL logs — see [`docs/capture-and-logs.md`](../capture-and-logs.md) | Captures any batch of 30+ named screens/lenses/locales in one Vulkan launch, reuses cached test worlds, emits structured FPS/frame-time/path JSONL logs, and supports `--headless --dry-run` |
| **Broad UI layout, l10n & runtime regression sweeps** | [`tools/qa/crawl_ui.gd`](../../tools/qa/crawl_ui.gd) | Headless wall-clock-watchdog crawler traversing MapScreen states, Z6 windows, FullScreenHost views, FightScreen, `en`/`vi` switches, and 1080p/720p automatically |
| **Runtime flags & deterministic config overrides** | 171 documented CLI flags — see [`docs/cli-flags.md`](../cli-flags.md) | `--seed`, `--set file.key=value`, `--locale`, `--observer`, `--ratings-off`, `--no-llm`, etc., all reproducible from a single CLI command |
| **Fast GDScript parse & repo integrity checks** | `python -I tools/check.py --scripts` + `python -I tools/run-tests-balanced.py` | Zero-RAM resident footprint; verifies changed `.gd` parse errors, architecture layers, l10n, data schemas, and GdUnit4 unit/integration tests in parallel (up to 8 jobs) |
| **Static GDScript symbol, definition & call lookup** | `python -I tools/qa/gd_index.py` | Zero-RAM static GDScript index across `src/`, `tools/`, and `tests/` — instant cross-file symbol/definition lookup without booting a 2.1 GB headless Godot LSP daemon or dirtying `.uid` / `.tres` files |
| **System & entry-point discovery** | [`docs/code-map.md`](../code-map.md) / [`docs/code-map.json`](../code-map.json) | Instant lookup across all 31 systems, 48 `src/` dirs, GDDs, test suites, and entry points with 0 ms startup |

**Only remaining gaps where opt-in external tools add real value:**
1. **Real-time inline type diagnostics & cross-file go-to-definition during large GDScript refactors** -> opt-in **Godot LSP** (especially if you already have the Godot GUI editor open).
2. **Ad-hoc interactive clicking, live SceneTree `run_script` probing, or frame-level Visual Profiler capture on a running GUI scene** -> opt-in **`godot-mcp-runtime`** in a dedicated worktree.

---

## 4. Opt-In Worktree-Scoped Setup Instructions

Neither tool should be registered in global `~/.claude/` configs or committed into `.mcp.json` / `.gitignore` / `project.godot`. Use these worktree-scoped steps only when you explicitly want one for a session.

### 4.1 Opt-In: Godot 4.7.1 Headless LSP + `claude-code-gdscript-lsp` (Claude Code)

1. **Build the Node.js stdio-to-TCP bridge outside the repo** (one-time):
   ```powershell
   $lspRoot = Join-Path $env:LOCALAPPDATA "ttd-tools\claude-code-gdscript-lsp"
   git clone --depth 1 https://github.com/Sods2/claude-code-gdscript-lsp.git $lspRoot
   Push-Location (Join-Path $lspRoot "bridge")
   npm ci
   npm run build
   npm link
   Pop-Location
   ```

2. **Start Godot 4.7.1 headless LSP for ONE worktree with isolated `APPDATA` and a dedicated port** (pick a unique port per worktree, e.g. `6015`, to avoid colliding with a GUI editor on `6005`):
   ```powershell
   # From inside your worktree root:
   $envLines = python -I tools/dev/setup_worktree.py --env
   foreach ($line in $envLines) {
     if ($line -match '^([^=]+)=(.*)$') { Set-Item "Env:$($Matches[1])" $Matches[2] }
   }
   New-Item -ItemType Directory -Force -Path $env:APPDATA | Out-Null

   $lspPort = 6015
   $lspProc = Start-Process -FilePath "C:\Godot\Godot_v4.7.1-stable_win64_console.exe" `
     -ArgumentList @("--editor", "--headless", "--path", (Get-Location).Path, "--lsp-port", "$lspPort") `
     -PassThru -NoNewWindow
   Write-Host "Started Godot LSP wrapper PID=$($lspProc.Id) on 127.0.0.1:$lspPort (allow ~35s for first scan)"
   ```

3. **Launch Claude Code in that worktree with the matching port and plugin dir** (no global install required):
   ```powershell
   $env:GODOT_LSP_PORT = "6015"
   $env:GODOT_LSP_HOST = "127.0.0.1"
   claude --plugin-dir (Join-Path $env:LOCALAPPDATA "ttd-tools\claude-code-gdscript-lsp")
   ```
   *(For MCP clients instead of Claude Code, point `@ryanmazzolini/minimal-godot-mcp` at `GODOT_LSP_PORT=6015` and `GODOT_WORKSPACE_PATH=<worktree>`.)*

4. **Clean teardown (CRITICAL on Windows):**
   Godot's console wrapper spawns a child `Godot_v4.7.1-stable_win64.exe` (~2.1 GB) and ignores LSP `exit`. Always kill the full process tree and inspect working-tree side effects before committing:
   ```powershell
   taskkill /F /T /PID $lspProc.Id
   git status --short
   # Inspect whether Godot --editor rewrote default_bus_layout.tres line endings or emitted untracked .uid files.
   # WARNING: Do NOT blindly run `git checkout -- default_bus_layout.tres` if you have intentional audio bus edits;
   # check the diff first (`--ignore-cr-at-eol` is empty if only CRLF->LF line endings changed):
   git diff --stat default_bus_layout.tres
   git diff --ignore-cr-at-eol default_bus_layout.tres
   git diff project.godot   # should always be empty
   ```

---

### 4.2 Opt-In: `godot-mcp-runtime` (Worktree-Scoped, Untracked)

Use **only** in a dedicated worktree (never alongside parallel git/test agents sharing the same checkout).

1. **Create a temporary, untracked `.mcp.json` inside the worktree root** (or register via your client's session-only MCP config—**never commit `.mcp.json`**):
   ```json
   {
     "mcpServers": {
       "godot-runtime": {
         "command": "npx",
         "args": ["-y", "godot-mcp-runtime@4.0.1"],
         "env": {
           "GODOT_PATH": "C:/Godot/Godot_v4.7.1-stable_win64_console.exe",
           "APPDATA": "C:/Users/xphuo/AppData/Roaming/Ten Thousand Daos/worktrees/<worktree-slug>/editor_appdata"
         }
       }
     }
   }
   ```
   *Note:* Only add `"GODOT_MCP_DISABLE_ELICITATION": "true"` if your MCP client cannot render elicitation confirmation dialogs, and rely on your client's per-tool approval instead. Always pin the version (`4.0.1`) rather than unpinned `@latest`. When calling `run_project`, pass `--ratings-off` so `RatingWorkerPool` does not spawn child worker processes that also load the injected `McpBridge` autoload.

2. **Before ending your session or committing**, always call `stop_project`, delete the untracked `.mcp.json` and `.mcp/` folder, and restore `.gitignore`:
   ```powershell
   # Verify project.godot is clean and revert the .mcp/ line appended to .gitignore
   git diff project.godot
   git checkout -- .gitignore
   Remove-Item -ErrorAction SilentlyContinue ".mcp.json"
   Remove-Item -Recurse -Force -ErrorAction SilentlyContinue ".mcp"
   git status --short
   ```
