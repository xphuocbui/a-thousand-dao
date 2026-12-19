<!-- PROTOTYPE - NOT FOR PRODUCTION -->
<!-- Question: what would Emil Kowalski's motion rules change in our UI, shown side by side? -->
<!-- Date: 2026-12-19 -->

# UI motion demo (throwaway)

Six side-by-side cases for [`production/qa/reports/ui-motion-review-2026-12-19.md`](../../production/qa/reports/ui-motion-review-2026-12-19.md).
**Left** = the game's current motion, values copied from `src/ui` (file:line in each case header). **Right** = the suggestion.
Standalone Godot project: `prototypes/` is `.gdignore`'d, so the game never loads it.

| File | What |
|---|---|
| `demo_main.gd` | All six cases, chrome, scripted inputs, `CASE <id> <start> <end>` frame log |
| `motion.gd` | Draft shared motion tokens: `cubic_bezier()` solver, strong ease-out / ease-in-out, durations |
| `plot.gd` | Value-over-time plot under each side |
| `encode.py` | Cuts the frame dump into per-case MP4 + GIF + labelled key-frame strip |

## Re-record

```powershell
$o="$env:TEMP\uimotion"; New-Item -ItemType Directory -Force $o | Out-Null
& C:\Godot\Godot_v4.7.1-stable_win64_console.exe --path prototypes\ui-motion-demo --windowed --resolution 1280x720 `
  --write-movie "$o\frame.png" 2>&1 | Tee-Object "$o\log.txt"
python -I prototypes\ui-motion-demo\encode.py $o production\qa\evidence\ui-motion-review-2026-12-19
```

One window, about 75 s. Add `-- --case=03` to record a single case. Dry run with no window:
`--headless --fixed-fps 60 --path prototypes\ui-motion-demo`.
