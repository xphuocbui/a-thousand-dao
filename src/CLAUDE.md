# Source Directory (`src/`)

Standards and project-specific pointers for GDScript code under `src/`.

## Engine Version Warning

The pinned engine is **Godot 4.7.1** (postdates model training cutoffs).
**Always check `docs/engine-reference/godot/VERSION.md` before using any Godot API.**

## Architecture Entry Points & Code Map

- **`GameSession`** (`src/gameplay/session/game_session.gd`): canonical state and mutation entry point.
- **`GameQuery`** (`src/gameplay/session/game_query.gd`): read-only UI and snapshot query facade.
- **System-to-GDD-to-test index:** `docs/code-map.md` / `docs/code-map.json` (`python -I tools/qa/validate_code_map.py --lookup-dir src/gameplay/<system>`). Update `docs/code-map.json` and run `--write-md` whenever adding a new `src/` directory.
- **Fast symbol/caller lookup & full driving guide:** `python -I tools/qa/gd_index.py` (`docs/gd-index.md`) and `docs/how-to-drive.md` (debug terminal, screen capture, UI crawler, fuzzers, worktree setup).

## Coding Standards & Ratchets

- Public APIs require doc comments (`## ...`); gameplay values belong in `assets/data/*.json`, never hardcoded.
- Prefer dependency injection over singletons so gameplay systems stay unit-testable.
- **File size ratchet (`tools/qa/check_file_sizes.py`):** 1500-line hard cap for new `src/**/*.gd` files; grandfathered monoliths are ratcheted in `tools/qa/file_size_baseline.json` and may not grow — extract sibling helper modules instead.
- **Exported data guard (`tools/qa/check_exported_data.py`):** never hand-edit `clean` exported JSONs under `assets/data/`, and never blindly re-run stale exporters on `drifted` JSONs.
- Architecture decisions go in `docs/architecture/` as ADRs per `modes.workflow`; commits use Conventional Commits referencing the design doc or story ID.

## Fast Checks & Verification

- **Parse check + non-Godot gates:** `python -I tools/check.py --scripts`
- **GdUnit4 tests (in `tests/`):** `python -I tools/run-tests-balanced.py --changed main --jobs 6` (or `<paths>` / `--all --jobs 8`; never invoke `GdUnitCmdTool.gd` directly — see `.claude/rules/test-runner.md`).
- **UI & Visual verification:** live Vulkan screenshots via `tools/qa/capture_screen.gd` (`docs/capture-and-logs.md`) and headless UI crawl via `tools/qa/crawl_ui.gd`.
