# Fast JSON & Shard Data Query CLI (`tools/qa/data_query.py`)

Fast, pure-stdlib Python CLI for inspecting and querying large `assets/data/*.json` files (and future `_shard_manifest.json` shard directories per `docs/data-sharding-plan.md`) without loading multi-megabyte JSON files into context. Typically responds in **9–36 ms** with zero external dependencies and UTF-8 safe output on Windows and POSIX.

> **Why**: Files like `events_stories.json` (6.8 MB), `world_history.json` (4.8 MB), `combat_effects.json` (4.7 MB), and `world_provinces.json` (2.2 MB) exceed single-read windows. Use `data_query.py` to inspect schemas, list keys, fetch exact records, and filter slices cleanly; keep `tools/check.py` and `tools/qa/check_data_refs.py` for validation.

---

## Quick Command Reference

All subcommands accept `--json` (compact single-line machine-readable JSON) and `--root <dir>` either before or after the subcommand. `<target>` accepts a full/relative path (`assets/data/events_stories.json`), `res://` path, bare filename (`events_stories.json`), or bare stem (`events_stories` — automatically resolves `assets/data/<stem>.json` or `assets/data/<stem>/_shard_manifest.json`). Human-readable record output (`get`, `find --full`, `find --fields`) uses compact-leaf JSON (2-space outer indent, leaf/shallow values <= 120 chars on one line).

```powershell
# 1. List JSON files (and sharded dirs) under assets/data sorted by size descending (default --limit 40; 0 = all)
python -I tools/qa/data_query.py list
python -I tools/qa/data_query.py list --filter "combat" --limit 20

# 2. Inspect schema, counts, ID fields, and sample record keys
python -I tools/qa/data_query.py summary events_stories
python -I tools/qa/data_query.py summary world_history
python -I tools/qa/data_query.py summary combat_library

# 3. List record IDs / dict keys (default --limit 50; 0 = all)
python -I tools/qa/data_query.py keys events_stories --collection stories --limit 10
python -I tools/qa/data_query.py keys combat_effects --filter "Ice" --limit 20

# 4. Fetch exact record(s) by ID/key with optional field projection
python -I tools/qa/data_query.py get combat_effects "A Bite on the Line"
python -I tools/qa/data_query.py get combat_library a-branch-in-spring --collection arts --fields id,name,element,kind,cooldown
python -I tools/qa/data_query.py get world_history thien_xu --collection sects --fields key,name,alignment,kind

# 5. Filter records (compact 1-line summaries by default, --limit 20)
python -I tools/qa/data_query.py find world_history --collection sects --where alignment=trung --limit 5
python -I tools/qa/data_query.py find events_stories --collection events --where story_id=story_chronicle_lang_dao_03 --limit 5
python -I tools/qa/data_query.py find world_provinces --collection provinces --count-only --where coast=true
python -I tools/qa/data_query.py find combat_library --collection arts --where element=wood --where cooldown<=4 --fields id,name,cooldown --limit 5
```

---

## Common Workflows

### 1. Exploring an Unfamiliar Mega-JSON

Start with `summary`, then list keys or filter — never `read_file` a multi-megabyte JSON blindly:

```powershell
python -I tools/qa/data_query.py summary world_history
python -I tools/qa/data_query.py keys world_history --collection sects --limit 15
python -I tools/qa/data_query.py get world_history thien_xu --collection sects
```

### 2. Targeted Lookups & Projections (`get`)

Fetch one or multiple IDs in a single call and project only the fields you need (dotted paths supported, e.g. `meta.tier`, and `_key` for dict collections):

```powershell
python -I tools/qa/data_query.py get combat_library a-branch-in-spring --collection arts --fields id,name,element,cooldown
python -I tools/qa/data_query.py get combat_effects "A Bite on the Line" --max-chars 600 --json
```

Missing IDs exit non-zero (`1`) with closest-match suggestions via `difflib`.

### 3. Counting & Filtering Slices (`find`)

Use `--count-only` for quick census checks, default mode for compact 1-line summaries, `--fields` for targeted JSON slices, or `--full` (auto-capped at 20,000 chars unless `--max-chars 0` is passed) when you genuinely need full records:

```powershell
python -I tools/qa/data_query.py find world_provinces --collection provinces --count-only --where coast=true
python -I tools/qa/data_query.py find combat_effects --contains rule="linh lực" --limit 5
python -I tools/qa/data_query.py find events_stories --collection stories --text "abode" --limit 10
```

Omit `--collection` on `find` or `get` to search across all top-level record collections (each hit is tagged with its collection name).

---

## Subcommands & Flags

| Subcommand | Key Flags | What It Returns |
|---|---|---|
| `list` | `--dir <path>` (default `assets/data`), `--filter <substr>`, `--limit N` (default `40`, `0`=all), `--json` | JSON files and sharded data directories sorted by size descending with KB size and type (`file` or `sharded(N)`). |
| `summary <target>` | `--json` | Top-level keys, types/counts (`list[N]`, `dict[N]`, scalar), detected ID field (`id`, `key`, `name`, ...), sample keys, file size, and load ms. |
| `keys <target>` | `--collection <path>`, `--filter <substr>`, `--limit N` (default `50`, `0`=all), `--offset N`, `--json` | Record IDs or dict keys from a collection. Auto-selects the primary collection when unambiguous; suggests `--collection` when multiple exist. |
| `get <target> <id> [...]` | `--collection <path>`, `--fields f1,f2,...`, `--max-chars N` (default `20000`, `0`=unlimited), `--json` | Exact record lookup by dict key or `id`/`key`/`name` on list collections. Exits `1` with closest-match suggestions if any ID is missing. |
| `find <target>` | `--collection <path>`, `--where expr`, `--contains field=substr`, `--has field`, `--text substr`, `--fields f1,f2,...`, `--full`, `--max-chars N`, `--count-only`, `--limit N` (default `20`, `0`=all), `--json` | Filters records with `--where` (`=`, `!=`, `>=`, `<=`, `>`, `<`; numeric-aware, case-insensitive str/bool, list membership, dotted paths, `_key`), substring `--contains`, existence `--has`, and whole-record `--text`. |

---

## Shard Manifest Compatibility

When a domain is migrated from `assets/data/<stem>.json` to `assets/data/<stem>/` per [data-sharding-plan.md](data-sharding-plan.md), `data_query.py` transparently loads `_shard_manifest.json` + optional `_meta.json` + ordered `shards[]` using:

- `concat_list` (with optional `unique_key` duplicate rejection, either via object config `{"strategy": "concat_list", "unique_key": "id"}` or top-level `unique_keys`)
- `merge_dict` (strict duplicate-key rejection across shards)
- `scalar` / `meta` (strict duplicate-definition rejection against `_meta.json` or other shards)

Requesting either the bare stem (`events_stories`) or legacy filename (`events_stories.json`) resolves to the sibling shard directory once sharded.
