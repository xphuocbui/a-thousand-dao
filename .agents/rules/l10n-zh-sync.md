---
trigger: glob
globs: "**/*"
---

# Simplified Chinese (zh_CN) Localization Sync Rules

- **Machine-synced files:** `assets/l10n/ui/zh_CN.po` and `assets/data/l10n/zh_CN/*.json` are generated and updated from VI/EN sources via `tools/l10n/translate_zh_batch.py` (cache in `build/l10n-zh/zh_CN/`).
- **Exclude from routine searches & edits:** Do **not** read, grep, or hand-edit `assets/data/l10n/zh_CN/` or `assets/l10n/ui/zh_CN.po` during ordinary feature, UI, narrative, balance, or bug-fix tasks. Exclude those paths from broad repo text searches to avoid bloating context.
- **Author VI/EN normally:** Add and update strings in `assets/l10n/ui/{vi,en}.po` and `assets/data/l10n/{vi,en}/*.json` (and base `assets/data/*.json`) as usual; `zh_CN` catches up via periodic incremental batch syncs.
- **When to touch `zh_CN`:** Only when the user explicitly requests a `zh_CN` sync, CJK font rebuild, or Chinese localization fix.
- **Incremental sync workflow:** Run `python -I tools/l10n/translate_zh_batch.py plan --changed-only` (default `gemini-4-hydrogen`, `--thinking-level low`; **never** `gemini-4-carbon`), confirm spend with the user, then run `run --changed-only --confirm-spend` -> `collect` -> `apply` (see `docs/gemini-ultra-workflows.md` for full reference).
- **CJK font rebuild (if new CJK glyphs were introduced):** Run `python -I tools/asset-pipeline/ui/build_font_subsets.py`, then `Godot --headless --path . --import`, then `tools/asset-pipeline/ui/font_check.gd` (`G_tofu == 0`, CJK font `<= 4.0 MiB`).
