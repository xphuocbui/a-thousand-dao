# Reusable Screen Capture, Layout Audit & Structured Run Logs

One parameterized screen-capture entrypoint ([`tools/qa/capture_screen.gd`](../tools/qa/capture_screen.gd)), a thin worktree-aware Python wrapper & persistent NDJSON client ([`tools/qa/capture.py`](../tools/qa/capture.py)), and one shared JSONL structured run-log schema (`ttd.run_log.v1`) across Python ([`tools/qa/run_log.py`](../tools/qa/run_log.py)) and GDScript ([`tools/qa/run_log.gd`](../tools/qa/run_log.gd)).

> **Existing one-off scripts**: All legacy `tools/qa/capture_*.gd` scripts remain untouched for backwards compatibility. Use `capture_screen.gd` for all new visual verification and QA evidence runs.

---

## 1. Screen Capture (`tools/qa/capture_screen.gd`)

### Headless Inspection & Dry-Run (CI / Agent Safe)

Real PNG screenshots require a live Vulkan window (never `--headless`), but `--list-targets` and `--dry-run` run cleanly under `--headless` with zero window popups:

```powershell
# List every built-in target key, alias, and map lens
& "C:\Godot\Godot_v4.7.1-stable_win64_console.exe" --headless --path . `
  -s res://tools/qa/capture_screen.gd -- --list-targets

# Validate flags and print planned captures as JSONL without rendering
& "C:\Godot\Godot_v4.7.1-stable_win64_console.exe" --headless --path . `
  -s res://tools/qa/capture_screen.gd -- --dry-run `
  --targets=map,character,sect,dao_do --res=1280x720 --locale=en `
  --log=reports/runs/capture-dry.jsonl
```

### Live Windowed Captures (Vulkan)

Batch multiple targets into **one launch** and rely on the content-hashed cached test world (`user://world_cache_<seed>_<sha12>_r<0|1>.json`, or `world_cache_obs_...` in Observer Mode — hashed over sorted `res://assets/data/*.json` SHA-256 digests so every linked git worktree on the same commit shares the exact same cache key, regardless of file mtimes) to avoid repeated ~35 s world generations and window spam:

```powershell
# Mortal mode multi-screen evidence batch (1920x1080, EN)
& "C:\Godot\Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . `
  -s res://tools/qa/capture_screen.gd -- `
  --targets=map,places,character,character:combat,sect,dao_do,economy,rankings,news,legends `
  --out=production/qa/evidence/smoke-1080p `
  --res=1920x1080 --locale=en --seed=7 --wait-frames=8 `
  --log=reports/runs/capture-smoke.jsonl

# Observer & God Mode batch (auto-enables --observer when only observer targets are listed)
& "C:\Godot\Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720 --path . `
  -s res://tools/qa/capture_screen.gd -- `
  --observer --targets=observer,watchlist,god_mode:sculpt,god_mode:weave,legends:eras,character `
  --out=production/qa/evidence/observer-720p `
  --res=1280x720 --locale=vi --seed=19 `
  --log=reports/runs/capture-observer-vi.jsonl

# Arbitrary custom scene capture
& "C:\Godot\Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720 --path . `
  -s res://tools/qa/capture_screen.gd -- `
  --scene=res://src/ui/windows/beasts_window.tscn `
  --out=production/qa/evidence/beasts-scene --res=1280x720
```

### CLI Flags (passed after `--`)

| Flag | Default | Description |
|---|---|---|
| `--scene=<res://...>` | `res://src/ui/greybox/map_screen.tscn` | Scene to instantiate and capture |
| `--targets=<a,b,c>` | `map` (or `scene` for custom scenes) | Comma-separated target specs (`key` or `key:sub`) |
| `--out=<dir>` | `production/qa/evidence/capture-<ts>` | Output directory for numbered PNGs (`01_map.png`, ...) |
| `--res=<WxH>` | `1920x1080` | Viewport size (`1920x1080`, `1280x720`, or shorthand `1080`/`720`) |
| `--locale=<code >` | `en` | Active locale (`en`, `vi`, `en_PSEUDO`) |
| `--seed=<int>` | `7` | Deterministic world seed (reuses cached test world unless `--fresh-world`) |
| `--wait-frames=<N>` | `8` | Settling frames waited and timed before capturing each shot |
| `--lens=<mode>` | `""` (`terrain`) | Map lens applied to `map` target (`development`, `goods`, `economy_trade`, `diplomatic_war`, `world_happenings`, `sect_influence`, `realm_power`, `market_auctions`, `qi_danger`) |
| `--observer` | `false` | Boot in Observer Mode (auto-enabled if only observer/shared targets are requested; mixing mortal & observer targets without `--observer` fails fast) |
| `--ratings-on` | `false` | Keep Power Rankings fights enabled (default off for fast capture) |
| `--fresh-world` | `false` | Bypass `user://world_cache_*.json` and generate a fresh world |
| `--reduced-motion` | `false` | Enable `reduced_motion` accessibility setting |
| `--animate` | `false` | Keep UI entrance/exit fade tweens running (default: `WindowUiHelpers.force_instant_motion = true` so live captures never catch translucent/mid-fade windows) |
| `--fight-at-ms=<float>` | `6000` | Seek timestamp in ms when capturing `combat` |
| `--extra-args=<flags>` | `""` | Extra flags forwarded into `MapScreen._args` (supports `--extra-args="--cb --dev-locales"` and `--extra-args "--cb --dev-locales"`) |
| `--log=<path.jsonl>` | `""` | Write structured JSONL run log (`ttd.run_log.v1`) |
| `--audit-layout` | `true` | Walk visible `Control` tree on every live shot for clipped labels, offscreen controls, untranslated keys (`MISSING:`, `UI_*`, `EVT_*`, `ui.*`, `el:*`, `{token}`), overlapping interactive buttons, and blank frames; embeds `audit` into each `shot` record and writes `<out>/audit-summary.json` |
| `--no-audit` | `false` | Disable deterministic layout/l10n audit |
| `--fail-on-audit` | `false` | Exit `1` if any layout/l10n/blank-frame audit finding occurs |
| `--stay-open` | `false` | Persistent NDJSON UI driver reading commands from stdin (works in windowed Vulkan, headless state-audit mode, and `--headless --dry-run`) |
| `--list-targets` | `false` | Print supported target catalog and exit `0` (headless-safe) |
| `--dry-run` | `false` | Validate args and emit planned JSONL without rendering (headless-safe) |

### Python Wrapper (`tools/qa/capture.py`)

`tools/qa/capture.py` auto-resolves the Godot 4.7.1 console binary via `tools/run-tests-balanced.py`, anchors `--path` to the active worktree root, auto-enables `--headless` for `--dry-run` / `--list-targets`, defaults `--log` to `reports/runs/capture-<ts>.jsonl`, and prints a compact summary (or `--json` with `ok`, `shots`, `artifacts`, `audit_totals`, `audit_summary`, and `log`):

```powershell
# Headless-safe dry-run & target listing
python -I tools/qa/capture.py --list-targets --json
python -I tools/qa/capture.py --dry-run --targets map,character,sect --res 1280x720 --json

# Live windowed capture with layout/l10n audit gate
python -I tools/qa/capture.py --targets map,character,sect --res 1280x720 --locale en `
  --out production/qa/evidence/my-shot --fail-on-audit --json
```

### Deterministic Layout Oracle (`--audit-layout`)

Enabled by default on live captures (disable with `--no-audit`). Every `shot` record in the JSONL run log includes `"audit"`:

```json
{
  "clipped_labels": {"count": 0, "samples": []},
  "offscreen_controls": {"count": 0, "samples": []},
  "untranslated_keys": {"count": 0, "samples": []},
  "overlapping_buttons": {"count": 0, "samples": []},
  "blank_frame": false,
  "finding_count": 0
}
```

A companion `<out>/audit-summary.json` (`schema: "ttd.layout_audit.v1"`) aggregates per-shot audits and run totals. Pass `--fail-on-audit` to fail CI/QA gates with exit code `1` whenever `finding_count > 0`.

### Persistent NDJSON Driver (`--stay-open` & `CaptureClient`)

Boot Godot once and drive multiple targets, locales, map lenses, season advances, layout audits, and screenshots over newline-delimited JSON on stdin/stdout:

- Startup handshake: `{"type":"ready","protocol_version":1,"seed":7,"locale":"en","observer":false,...}`
- Commands:
  - `{"id": 1, "cmd": "open_target", "target": "character:combat"}`
  - `{"id": 2, "cmd": "set_locale", "locale": "vi"}`
  - `{"id": 3, "cmd": "set_lens", "lens": "economy_trade"}`
  - `{"id": 4, "cmd": "advance_seasons", "count": 1}`
  - `{"id": 5, "cmd": "audit_layout"}` (returns full layout audit dict without writing a PNG)
  - `{"id": 6, "cmd": "screenshot", "path": "production/qa/evidence/shot.png"}`
  - `{"id": 7, "cmd": "list_targets"}`
  - `{"id": 8, "cmd": "quit"}` -> emits `{"type":"bye","id":8,"ok":true}` and exits `0`

Drive it from Python via `CaptureClient` (with per-command timeouts and guaranteed teardown):

```python
from tools.qa.capture import CaptureClient

with CaptureClient(res="1280x720", locale="en", seed=7, dry_run=True) as client:
    client.open_target("character:combat")
    client.set_locale("vi")
    audit = client.audit_layout()["audit"]
    assert audit["finding_count"] == 0
    client.quit()
```

Use `dry_run=True` (or `headless=True` for headless live `audit_layout` without PNGs) in CI/unit tests to avoid popping GUI windows.

### Supported Target Keys

- **Map & Overlays**: `map` (`map:<lens>`), `places`, `menu` (`menu:menu|settings|new_game|save|load`), `settings`
- **Z6 Windows (`MapWindowRouter` / `WindowHost`)**: `character` (`character:<section>`), `inventory`, `sect`, `economy`, `rankings`, `news`, `legends` (`legends:eras|wars|dynasties|artifacts`; alias `world_legends`), `quests`, `relationships`, `beasts`, `market`, `provinces` (`provinces:<id>`; alias `province`), `codex`, `wiki`
- **Full-Screen Views (`FullScreenHost`)**: `dao_do`, `abode` (`abode:alchemy`), `refining`, `talismans`, `tribulation`, `succession`
- **Observer & God Mode**: `observer`, `watchlist`, `god_mode` (`god_mode:sculpt|weave|world|incarnate|ripples`)
- **Combat & Custom**: `combat` (aliases `fight`, `fights`), `scene`

---

## 2. Structured Run Logs (`ttd.run_log.v1`)

Both `tools/qa/run_log.py` and `tools/qa/run_log.gd` emit UTF-8 LF JSONL (one JSON object per line) with a shared schema:

```json
{
  "schema": "ttd.run_log.v1",
  "type": "shot",
  "ts": "2026-12-20T00:35:00.123Z",
  "elapsed_ms": 1842,
  "tool": "capture_screen",
  "run_id": "capture_screen-20261220T003500Z-a1b2c3",
  "status": "pass",
  "details": {
    "target": "character",
    "path": "production/qa/evidence/smoke/02_character.png",
    "width": 1920,
    "height": 1080,
    "duration_ms": 148,
    "fps": 60.0,
    "frame_time_ms": 16.67,
    "locale": "en",
    "mode": "mortal"
  }
}
```

### Schema Fields

- `schema`: `"ttd.run_log.v1"`
- `type`: `run_start` | `step` | `shot` | `metric` | `warning` | `error` | `run_end`
- `ts`: ISO-8601 UTC timestamp (`YYYY-MM-DDTHH:MM:SSZ` or with fractional seconds)
- `elapsed_ms`: non-negative integer milliseconds since `run_start`
- `tool`: logical tool name (e.g. `capture_screen`, `gdunit`, `check`)
- `run_id`: unique run identifier
- `status`: `running` | `ok` | `pass` | `fail` | `warn` | `skip` | `error` | `dry_run`
- `details`: JSON object with record-specific fields (`target`/`path` for `shot`, `name`/`value` for `metric`, `message` for `warning`/`error`, `exit_code`/`artifacts`/`duration_ms` for `run_end`)

Default output directory: `reports/runs/<tool>-<YYYYMMDD-HHMMSS>.jsonl` (`reports/` is gitignored).

---

## 3. CLI & Library Usage

### Python CLI (`tools/qa/run_log.py`)

```powershell
# Wrap any command, preserve exit code, and write a structured run log
python -I tools/qa/run_log.py wrap --tool gdunit --log reports/runs/gdunit-latest.jsonl -- `
  python -I tools/run-tests-balanced.py tests/unit/combat/

# Print an agent-friendly summary (text or --json)
python -I tools/qa/run_log.py summarize reports/runs/capture-smoke.jsonl
python -I tools/qa/run_log.py summarize reports/runs/capture-smoke.jsonl --json

# Validate every line against ttd.run_log.v1 (exits 0 if valid, 1 if invalid)
python -I tools/qa/run_log.py validate reports/runs/capture-smoke.jsonl
```

### Python Library (`RunLogger`)

```python
from tools.qa.run_log import RunLogger

with RunLogger("my_qa_tool", log_path="reports/runs/my_qa_tool.jsonl") as log:
    log.step("load_data", status="ok", duration_ms=42)
    log.metric("items_checked", 128)
    log.shot("map", "production/qa/evidence/smoke/01_map.png", width=1920, height=1080, status="pass")
```

### GDScript Library (`tools/qa/run_log.gd`)

```gdscript
const QaRunLog := preload("res://tools/qa/run_log.gd")

var log := QaRunLog.new("my_capture", "res://reports/runs/my_capture.jsonl")
log.start({"seed": 7})
log.shot("map", "production/qa/evidence/smoke/01_map.png", 1920, 1080, 120, 60.0, 16.67, "pass")
log.finish("pass", 0)
```
