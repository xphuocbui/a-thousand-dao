---
trigger: glob
globs: "**/*"
---

# UI & Visual Parity Verification Rules

## 1. Oracle + Live-Fixture First (Never Treat v2 Code as Spec)
- Before filing or fixing any visual, map, or UI parity defect, inspect the **v1 oracle** (`my-game-oracle`) implementation directly AND query **real live-world data distributions** (e.g. `y200_prestate.json`, live snapshots, real on-disk assets).
- Never assume v2 Rust/TS output (`host_views.rs`, `map_palettes.ts`, etc.) is ground truth when it disagrees with v1 Godot rendering or visuals.
- Never guess field values from synthetic unit-test fixtures (e.g. testing `color_slot: 0` when all 54 live exclave holes have `color_slot: 10..13`).

## 2. Mandatory Wave-Opening & Wave-Closing Live Visual Gate
- Run the automated live visual fidelity audit at the **start and end of every UI/rendering wave**:
  `python -I v2/tools/qa/ui_visual_fidelity_audit.py --url http://127.0.0.1:4175/ --run-probe --mode gate`
- Required passing signals:
  - Sharpness ratios (`FIND_EDGES`, Laplacian, Sobel) and RGB MAD within manifest thresholds.
  - Zero blurry, broken, or aspect-distorted `<img>` elements (`blurryImgs == []`), and native canvas DPR (`effectiveDpr >= dpr * dprRatioMin`).
  - Live RAF animation delta on animated screens (`daoDoAnimation.renderCountDelta > 0`, `identicalFrames == false`; frozen under `--reduced-motion`).
  - Live map continuity when `mapAudit.lens == "sect_realms"`: `untintedInHeldRegionCount == 0` (`MAP_UNTINTED_EXCLAVES`) and `intraRegionDoubleBorderCount == 0` (`MAP_INTRA_REGION_DOUBLE_BORDERS`).
  - Zero interior dark-ink border fragmentation across Great-Sect interior ROIs (`interior_dark_ink_fragmentation`).

## 3. Live Rendered Proof & Region Crop Before Closing Visual Fixes
- Unit tests never close a visual or rendering defect on their own.
- Every visual fix requires a freshly captured live screenshot (`compare_v1_v2.py --visuals` / `ui_live_probe.mjs`) and visual inspection of the exact affected region crop side-by-side against v1 before marking the task done.
- Zero console errors (no missing-asset 404s) in the live browser capture.

## 4. Mandatory v1-vs-v2 Interaction & Hover-Card Parity Gate (Shift-Left)
- Never write unit or E2E assertions that encode drifted v2 behavior. Always verify click, hover, and visual behavior against the v1 Godot oracle (`src/ui/`) first.
- Required automated live-probe checks in `v2/tools/qa/ui_live_probe.mjs` and `v2/tools/qa/ui_visual_fidelity_audit.py`:
  1. **Campaign Map Click Parity**: Left-clicking an open province opens `[data-testid="window-provinces"]` (never a locked tooltip `[data-testid="tooltip-locked-0"]`); left-clicking a place opens place details (or `works` for GP); left-clicking a traveler opens `character`; left-clicking the player/abode medallion opens `character`/`abode`.
  2. **Campaign Map Zoomed-In Hover Parity**: Zooming into a land province (`pxPerTile >= 18`) and hovering renders a smooth screen-constant Chaikin vector outline with zero per-tile `isSeam` border-square lighting in `TERRAIN_FRAG` (verified via zoomed hover screenshot `map_zoom_hover_prov.png` + static shader guard on `v2/apps/web/src/render/map/map_terrain_shader.ts`).
  3. **Đạo Đồ Hover & Click Parity**: Hovering both a named notable and an unnamed road/small node renders the dedicated dark-lacquer PoE card (`[data-testid="dao-node-hover-card"]`) with non-empty `[data-testid="dao-hover-title"]`, painted medallion `[data-testid="dao-hover-medallion"]`, zero generic parchment `[data-testid="tooltip-card-0"]` or raw `[data-testid="breakdown-table"]` on node hover, and single-surface click behavior (no simultaneous locked tooltip + second inspector).
