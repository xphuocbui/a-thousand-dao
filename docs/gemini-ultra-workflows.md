# Gemini Ultra & Content Pipeline Workflows

Practical reference for the Gemini Batch API pipelines, local content exporters, and audio/font tooling configured for **Ten Thousand Daos**.

---

## 1. Overview & Billing / Model Policy

- **API Key & Dependency:** All Gemini scripts read `GEMINI_API_KEY` from `os.environ` with an automatic Windows `HKCU\Environment` (`winreg`) fallback. Paid/API subcommands lazy-import `google-genai`; `plan` and `render` run offline with `0` API calls.
- **Google AI Ultra 20x Credit Pools (separate buckets):**
  - `€91.06/mo` (`$100/mo`) **AI Studio / GCP Developer Program credits** -> consumed by `GEMINI_API_KEY` Batch/Live scripts below.
  - `25,000/mo` **Google One AI credits** -> Flow Video & Antigravity overages.
  - `30,000/mo` **Flow Music credits** -> `flowmusic.app` (imported into `assets/audio/` via `install_audio.py`).
- **Model & Cost Rules:**
  - Always use **`gemini-4-hydrogen`** (`--thinking-level low` for translation and visual QA; `--thinking-level medium` for prose QA).
  - Batch API is **50% off** Live rates: **`$0.75 / $3.75` per 1M input/output tokens** on `gemini-4-hydrogen`, subject to a **`3,000,000` Tier-1 concurrent Batch token cap**.
  - **Never use `gemini-4-carbon`** (`$2.00 / $10.00` Batch — too expensive).
- **Incremental-First Rule:** `translate_zh_batch.py`, `gemini_prose_qa.py`, and `gemini_visual_qa.py` cache SHA-256 input hashes under `build/` (gitignored) and support **`--changed-only`**, so recurring runs only process **new or edited** items (pennies per run). Always run `plan` first and confirm estimated spend before passing `--confirm-spend` to `run`.

---

## 2. What Was Shipped (2026-12-05 – 2026-12-06)

- **Simplified Chinese (`zh_CN`) Localization:** `assets/l10n/ui/zh_CN.po` (`4,728` UI entries) + `41` Tier-2 overlays under `assets/data/l10n/zh_CN/` (`53,687` data entries); live Settings switcher enabled in `assets/data/l10n_config.json`; CJK subset font `assets/fonts/cjk/noto_serif_cjk_subset.otf` at `3.205 MiB <= 4.0 MiB` with `G_tofu = 0`.
- **Full EN Overlay Backfill:** `5,071` missing story/hook choices and untranslated VI stubs resolved -> `443/443` stories + `573/573` hooks `100%` EN-complete.
- **Content & Canon QA Fixes:** `81` initial + `31` post-merge Prose QA findings fixed across `events_hooks`, `events_stories`, `cast_life_events`, `npc_dialogue_lines`, `world_scripted_events`, and `quest_templates` (`0` `canon_gender` bugs, `0` non-intentional Hanzi leaks in VI/EN, `K_collision = 0`, `lint_strings = 0`).
- **5 Visual QA UI Polish Fixes:** `RefiningWindow` localized affix words + bottom-left clipping, `FightStatBar` Bodyshield WCAG AA contrast (`5.80:1`), `DaoDoScreen`/`FightScreen` stripped `(bt_tree)`/`(p_keep)` leaks, and `BeastsWindow` `TileVitality` truncation.
- **Agent Sync Exclusion Rule:** Mirrored `.agents/rules/l10n-zh-sync.md` and `.claude/rules/l10n-zh-sync.md` keep routine LLM sessions from reading, grepping, or hand-editing `zh_CN`.
- **Deferred:** Combat VFX prototype (Flow / Veo / Canvas2D) moved to a separate session.

---

## 3. Tool-by-Tool Quick Reference

### 3.1 `tools/l10n/translate_zh_batch.py`
- **When to run:** Only when explicitly syncing `zh_CN` after VI/EN UI or data string changes (per `.agents/rules/l10n-zh-sync.md`).
- **Incremental:** Yes — pass `--changed-only` (skips entries whose VI+EN SHA-256 matches `<out>/cache.json`).
- **Cache / output:** `build/l10n-zh/zh_CN/` (default `--locale zh_CN`, `--model gemini-4-hydrogen`, `--thinking-level low`, `--mode batch`).
```powershell
python -I tools/l10n/translate_zh_batch.py plan --changed-only
python -I tools/l10n/translate_zh_batch.py run --changed-only --confirm-spend
python -I tools/l10n/translate_zh_batch.py status --out build/l10n-zh/zh_CN
python -I tools/l10n/translate_zh_batch.py collect --out build/l10n-zh/zh_CN
python -I tools/l10n/translate_zh_batch.py apply --src build/l10n-zh/zh_CN --locale zh_CN
```
Useful filters: `--scope {ui,data,all}`, `--files ui_terms,events_stories`, `--limit N`.

**Mandatory post-apply font rebuild** (whenever new CJK glyphs may have been added):
```powershell
python -I tools/asset-pipeline/ui/build_font_subsets.py
C:\Godot\Godot_v4.7.1-stable_win64_console.exe --headless --path . --import
C:\Godot\Godot_v4.7.1-stable_win64_console.exe --headless --path . --script tools/asset-pipeline/ui/font_check.gd
```
`--import` is required so Godot updates `.godot/imported/` instead of checking a stale cached `.otf`.

### 3.2 `tools/l10n/backfill_en_overlays.py`
- **When to run:** After adding new stories/hooks in `assets/data/events_{stories,hooks}.json` whose `assets/data/l10n/en/` choices or fields are incomplete or still VI stubs.
- **Incremental:** Built-in — automatically scans and queues only omitted/incomplete `choices` and untranslated VI stub fields.
- **Cache / output:** User-specified `--out <dir>` (**required before the subcommand**). Defaults: `gemini-4-hydrogen`, `low` thinking, `--max-cost-usd 6.0`.
```powershell
python -I tools/l10n/backfill_en_overlays.py --out build/l10n-en-backfill plan
python -I tools/l10n/backfill_en_overlays.py --out build/l10n-en-backfill run --confirm-spend
python -I tools/l10n/backfill_en_overlays.py --out build/l10n-en-backfill poll --job <batches/...>
python -I tools/l10n/backfill_en_overlays.py --out build/l10n-en-backfill collect --retry-live
python -I tools/l10n/backfill_en_overlays.py --out build/l10n-en-backfill apply
```
Optional all-in-one flags on `run`: `--wait --retry-live --apply`.

### 3.3 `tools/qa/gemini_prose_qa.py`
- **When to run:** After editing or adding narrative content (`stories`, `hooks`, `dialogue`, `world_events`, `cast_life`, `quests`).
- **Incremental:** Yes — pass `--changed-only` (SHA-256 vs `<out>/cache.json`).
- **Cache / output:** `build/qa-prose/` (`plan.json`, `cache.json`, `report.json`, `report.md`; defaults: `gemini-4-hydrogen`, `--thinking-level medium`, `--max-usd 15.0`).
```powershell
python -I tools/qa/gemini_prose_qa.py plan --changed-only
python -I tools/qa/gemini_prose_qa.py run --changed-only --confirm-spend
python -I tools/qa/gemini_prose_qa.py status --job latest
python -I tools/qa/gemini_prose_qa.py collect --job latest
```
Filter scopes with `--scope stories,hooks` or cap volume with `--limit N`.

### 3.4 `tools/qa/gemini_visual_qa.py`
- **When to run:** After capturing new or updated UI screenshots under `production/qa/evidence/`.
- **Incremental:** Yes — pass `--changed-only` (SHA-256 of screenshot bytes vs `<out>/cache.json`). Converts uploads in-memory to `webp` (`--max-edge 1280`, originals untouched).
- **Cache / output:** `build/qa-visual/` (`batch_manifest.json`, `cache.json`, `report.json`, `report.md`, `report.html`; defaults: `gemini-4-hydrogen`, `--thinking-level low`).
```powershell
python -I tools/qa/gemini_visual_qa.py plan --changed-only
python -I tools/qa/gemini_visual_qa.py run --changed-only --confirm-spend
python -I tools/qa/gemini_visual_qa.py status
python -I tools/qa/gemini_visual_qa.py collect
```
Offline re-render (`0` API calls): `python -I tools/qa/gemini_visual_qa.py render --input build/qa-visual/report.json`.

### 3.5 `tools/design/export_notebooklm_bundle.py`
- **When to run:** Local/free — run whenever GDDs, ADRs, glossary, or `assets/data/` canon change and you want to refresh NotebookLM sources.
- **Incremental:** No — deterministic full export (identical bytes for unchanged inputs).
- **Output:** `build/notebooklm/` (`01-systems-gdd/`, `02-world-lore-canon/`, `README_NOTEBOOKLM.md` — 67 consolidated Markdown sources).
```powershell
python -I tools/design/export_notebooklm_bundle.py
```
Optional flags: `--bundle {systems,lore,all}`, `--out build/notebooklm`, `--max-words-per-file 250000`.

### 3.6 `tools/audio/install_audio.py`
- **When to run:** Local/free (`status` and `install`) when checking audio pool coverage or importing curated Flow Music MP3s / SFX / ambience into `assets/audio/`. (`generate-lyria` is an optional paid fallback requiring `--confirm-spend`.)
- **Incremental:** `install` skips existing destination files by default unless `--overwrite` is passed.
- **Output:** `assets/audio/{music,ambience,sfx,ui}/` (normalized via `ffmpeg` to `.ogg` libvorbis `-q:a 5`, or direct copy with `--copy-only`).
```powershell
python -I tools/audio/install_audio.py status -v
python -I tools/audio/install_audio.py install --src <staging_dir> --dry-run
python -I tools/audio/install_audio.py install --src <file_or_dir> --kind music --target map_peace
```
Useful flags on `install`: `--copy-only`, `--overwrite`, `--single-file` (for `sfx`/`ui`), `--lufs`, `--vorbis-quality 5.0`.

---

## 4. Operational Gotchas

- **Font cache staleness:** Always run `Godot --headless --path . --import` after `tools/asset-pipeline/ui/build_font_subsets.py` before running `font_check.gd`, or Godot reads stale `.godot/imported/` font data.
- **3M Tier-1 concurrent Batch token cap:** Keep concurrent Batch token volume under `3,000,000` on `gemini-4-hydrogen`. Use `--limit` if a large wave exceeds 3M tokens, or wait for one large Batch job to finish before submitting another.
- **Unified L10n CI Gate:** Run `python -I tools/l10n/run_l10n_ci.py` on `main` (requires gitignored `export_presets.cfg` for preset verification; pass `--skip-godot` for static Python checks only).
- **Routine LLM hygiene:** Follow `.agents/rules/l10n-zh-sync.md` — author strings in VI/EN only and never grep or hand-edit `zh_CN` outside explicit Chinese localization tasks.
