# Markdown Heading & Section Index (`tools/qa/doc_index.py`)

Fast, pure-stdlib Python CLI for navigating large GDDs (`design/gdd/*.md`, up to ~248 KB each), UX specs (`design/ux/*.md`), and technical docs (`docs/**/*.md`) by exact 1-based inclusive line spans (`L<start>-L<end>`). Zero external dependencies, UTF-8 safe (including Vietnamese headings), and code-fence aware.

> **Why (`AGENTS.md` Rule #6)**: Locate headings first and read only the target `StartLine`/`EndLine` range instead of reading a >40 KB doc whole. `doc_index.py` reports exact `L<start>-L<end>`, line count, and approximate token size (`bytes // 4`) before you pull a section into context.

---

## Quick Command Reference

All subcommands accept `--json` (compact single-line machine-readable JSON) and `--root <dir>` either before or after the subcommand.

```powershell
# 1. Doc counts, total KB/lines/headings, and top-N largest Markdown docs
python -I tools/qa/doc_index.py stats --top 15
python -I tools/qa/doc_index.py stats --scope gdd --top 10

# 2. Table of contents with exact L<start>-L<end> spans & token estimates
python -I tools/qa/doc_index.py toc design/gdd/combat.md --max-depth 2
python -I tools/qa/doc_index.py toc combat --filter mitigation

# 3. Extract a single section (default cap: 200 lines; L<n>: prefixes enabled by default)
python -I tools/qa/doc_index.py section design/gdd/spirit-beasts.md "Overview" --max-lines 20
python -I tools/qa/doc_index.py section combat "Hit damage" --shallow --no-line-numbers
python -I tools/qa/doc_index.py section combat "Formulas" --max-lines 0
python -I tools/qa/doc_index.py section combat "Edge Cases" --index 1 --json

# 4. Search headings across all docs (default) or include section bodies (--body)
python -I tools/qa/doc_index.py search "Mitigation" --scope gdd --limit 15
python -I tools/qa/doc_index.py search "spirit stone" --scope gdd --body --limit 25
```

---

## Subcommands & Flags

| Subcommand | Key Flags | What It Returns |
|---|---|---|
| `toc <file.md>` | `--max-depth N`, `--filter <substr>`, `--json` | Indented table of contents with exact `L<start>-L<end>`, line count, and `~tok` estimate per heading. Accepts full/relative path or shorthand name under `design/gdd/`, `design/ux/`, `docs/`. |
| `section <file.md> <query>` | `--exact`, `--shallow`, `--max-lines N` (default `200`; `0` = unlimited), `--line-numbers` / `--no-line-numbers`, `--index N`, `--json` | Exact text of the matched section. Ranks exact title -> normalized/unnumbered title -> slug -> prefix -> substring -> breadcrumb. `--shallow` stops at `own_end_line` (before child headings). Truncated output reminds you of `--shallow`, `toc` subheadings, and `--max-lines 0`. `--json` emits compact JSON with `text` and flat metadata (no duplicated `lines` array). |
| `search <query>` | `--scope gdd\|ux\|docs\|design\|all`, `--headings-only`, `--body`, `--limit N` (default `25`; `0` = unlimited), `--json` | Heading search by default (`file:L<start>-L<end>  [H<lvl>] <breadcrumb> (<lines>L)`). Pass `--body` to also search section body lines with exact line number, enclosing leaf heading (truncated to 64 chars in plain text; full `breadcrumb` in `--json`), and a centered snippet clipped to at most ~140 chars around the first match (`…` prefix/suffix when clipped). |
| `stats` | `--scope gdd\|ux\|docs\|design\|all`, `--top N` (default `15`), `--json` | Document counts, total KB, lines, headings, approximate tokens, per-scope breakdown, and largest docs. |

---

## Parsing & Scope Details

- **Code-fence aware**: Ignores `#` lines inside fenced blocks (`` ``` ``, ```` ```` ````, `~~~`) matching the opening fence character and at least the opening length (up to 3 leading spaces).
- **Heading normalization**: Strips trailing ATX closing hashes (e.g. `## Title ##` -> `Title`, preserving `## C#`). Supports Unicode / Vietnamese headings for display, slugging, and diacritic-folded matching (`đ`/`Đ` -> `d`).
- **Scopes**: `all` (default) covers `design/gdd/`, `design/ux/`, and `docs/`. `design` covers all `design/**/*.md` excluding `reviews/` directories.
- **Shorthand resolution**: `toc combat` or `section market.md "Overview"` resolves unambiguously under `design/gdd/`, `design/ux/`, and `docs/`; multiple matches fail cleanly with a candidate list.
