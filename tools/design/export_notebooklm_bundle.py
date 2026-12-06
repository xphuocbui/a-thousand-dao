#!/usr/bin/env python3
"""Export deterministic, NotebookLM-ready Markdown source bundles for Ten Thousand Daos.

Generates up to two curated Markdown bundles under ``--out`` (default:
``build/notebooklm``):

1. ``01-systems-gdd/`` — All top-level GDDs from ``design/gdd/*.md`` (excluding
   ``.claude/`` and ``reviews/``), ``docs/architecture/architecture.md``,
   ``docs/architecture/control-manifest.md``, the entity registry YAML wrapped
   as Markdown, and a deterministic ``00_INDEX.md`` manifest.
2. ``02-world-lore-canon/`` — Compiled canon reference documents built directly
   from live ``assets/data/`` JSON files and ``design/glossary.md``:
   - ``00_INDEX.md``
   - ``01_glossary_han_viet.md``
   - ``02_sects_and_factions.md``
   - ``03_places_by_region.md``
   - ``04_cast_by_sect.md``
   - ``05_chronicles_and_world_events.md``
   - ``06_stories_hooks_and_quests.md``
3. ``README_NOTEBOOKLM.md`` — Short 4-step upload / Google Drive sync guide.

Files exceeding ``--max-words-per-file`` (default: 250,000, safely below
NotebookLM's 500,000-word per-source limit) are automatically split on section
boundaries into ``<stem>_part1.md``, ``<stem>_part2.md``, etc.

Output is strictly deterministic (no timestamps, sorted keys, UTF-8 LF) so
repeated runs against unchanged inputs produce identical bytes.
"""

from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from dataclasses import dataclass
import json
from pathlib import Path
import re
import sys
from typing import Any


DEFAULT_OUT_REL = Path("build/notebooklm")
DEFAULT_MAX_WORDS = 250_000
SKIP_GDD_DIRS = {".claude", "reviews"}

REALM_ORDER: dict[str, int] = {
    "luyen_khi": 0,
    "truc_co": 1,
    "ket_dan": 2,
    "nguyen_anh": 3,
    "hoa_than": 4,
}

REALM_DISPLAY_FALLBACK: dict[str, tuple[str, int]] = {
    "luyen_khi": ("Luyện Khí (Qi Refining)", 120),
    "truc_co": ("Trúc Cơ (Foundation Establishment)", 200),
    "ket_dan": ("Kết Đan (Core Formation)", 500),
    "nguyen_anh": ("Nguyên Anh (Nascent Soul)", 1000),
    "hoa_than": ("Hóa Thần (Deity Transformation)", 2000),
}

REALM_EN_NAMES: dict[str, str] = {
    "luyen_khi": "Qi Refining",
    "truc_co": "Foundation Establishment",
    "ket_dan": "Core Formation",
    "nguyen_anh": "Nascent Soul",
    "hoa_than": "Deity Transformation",
}

STAGE_LABELS: tuple[str, ...] = (
    "Early (Sơ kỳ)",
    "Mid (Trung kỳ)",
    "Late (Hậu kỳ)",
    "Peak (Đại viên mãn)",
)

SEASON_LABELS: dict[int, str] = {
    0: "Spring",
    1: "Summer",
    2: "Autumn",
    3: "Winter",
}

ELEMENT_LABELS: dict[str, str] = {
    "kim": "Metal (Kim)",
    "moc": "Wood (Mộc)",
    "thuy": "Water (Thủy)",
    "hoa": "Fire (Hỏa)",
    "tho": "Earth (Thổ)",
    "quang": "Light (Quang)",
    "am": "Darkness (Ám)",
    "bang": "Ice (Băng)",
    "loi": "Thunder (Lôi)",
    "phong": "Wind (Phong)",
    "huyet": "Blood (Huyết)",
    "hu_khong": "Void (Hư Không)",
    "hon_don": "Chaos (Hỗn Độn)",
}

TIER_SORT_ORDER: dict[str, int] = {
    "S": 0,
    "A": 1,
    "B": 2,
    "C": 3,
    "D": 4,
}

QUEST_TIER_ORDER: dict[str, int] = {
    "errand": 0,
    "ordinary": 1,
    "major": 2,
    "legendary": 3,
}

PLACE_KIND_PRIORITY: dict[str, int] = {
    "great_seat": 0,
    "minor_seat": 1,
    "sect_hall": 2,
    "city": 3,
    "market": 4,
    "town": 5,
    "village": 6,
    "spirit_vein": 7,
    "ruin": 8,
    "peak": 9,
    "volcano": 10,
    "island": 11,
    "lake": 12,
    "gorge": 13,
    "mine": 14,
    "forest": 15,
    "hot_spring": 16,
    "lava_vent": 17,
    "lightning_wood": 18,
    "beast_lair": 19,
}


@dataclass(frozen=True)
class ExportedFile:
    """Metadata for a single written Markdown file."""

    path: Path
    rel_name: str
    category: str
    source_desc: str
    words: int
    size_bytes: int


def count_words(text: str) -> int:
    """Return deterministic whitespace-delimited word count."""
    return len(text.split())


def clean_inline(value: Any) -> str:
    """Normalize arbitrary scalar text into a clean single-line string."""
    if value is None:
        return ""
    text = str(value).replace("\r\n", "\n").replace("\r", "\n").strip()
    return re.sub(r"\s+", " ", text)


def clean_block(value: Any) -> str:
    """Normalize multi-line prose with LF endings and trimmed trailing whitespace."""
    if value is None:
        return ""
    text = str(value).replace("\r\n", "\n").replace("\r", "\n").strip()
    return "\n".join(line.rstrip() for line in text.splitlines())


def md_escape_cell(value: Any) -> str:
    """Escape pipe characters and newlines for Markdown table cells."""
    return clean_inline(value).replace("|", "\\|")


def load_json(path: Path, default: Any = None) -> Any:
    """Load a UTF-8 JSON file, returning ``default`` if absent."""
    if not path.is_file():
        return default
    return json.loads(path.read_text(encoding="utf-8"))


def load_l10n_records(repo_root: Path, locale: str, filename: str) -> dict[str, dict[str, Any]]:
    """Load ``records`` dict from ``assets/data/l10n/<locale>/<filename>``."""
    data = load_json(repo_root / "assets/data/l10n" / locale / filename, {})
    if isinstance(data, dict) and isinstance(data.get("records"), dict):
        return data["records"]
    return {}


def prepare_bundle_dir(bundle_dir: Path) -> None:
    """Ensure ``bundle_dir`` exists and remove stale top-level ``.md`` files."""
    bundle_dir.mkdir(parents=True, exist_ok=True)
    for existing in sorted(bundle_dir.glob("*.md")):
        if existing.is_file():
            existing.unlink()


def _extract_title_and_body(content: str) -> tuple[str, str]:
    """Split a leading H1 title line from the rest of a Markdown document."""
    lines = content.splitlines()
    if lines and lines[0].startswith("# "):
        return lines[0], "\n".join(lines[1:]).lstrip("\n")
    return "", content


def _split_into_chunks(body: str, budget_words: int, heading_pattern: str = r"(?m)^(?=## )") -> list[str]:
    """Split Markdown text into chunks each under ``budget_words``.

    Prefers splitting on H2 boundaries, then H3 boundaries, then blank lines,
    then single lines, and finally hard word slices if a single line is giant.
    Tracks fenced code blocks so any split inside a fence closes and reopens it.
    """
    if count_words(body) <= budget_words:
        return [body]

    def split_units(text: str, level: int) -> list[str]:
        if level == 0:
            return [u for u in re.split(heading_pattern, text) if u]
        if level == 1:
            return [u for u in re.split(r"(?m)^(?=### )", text) if u]
        if level == 2:
            parts = text.split("\n\n")
            return [p + "\n\n" for p in parts[:-1]] + ([parts[-1]] if parts else [])
        if level == 3:
            lines = text.splitlines(keepends=True)
            return lines if lines else [text]
        # Hard word-level fallback for pathological single lines
        words = text.split(" ")
        out: list[str] = []
        buf: list[str] = []
        for w in words:
            buf.append(w)
            if len(buf) >= max(1, budget_words - 20):
                out.append(" ".join(buf) + "\n")
                buf = []
        if buf:
            out.append(" ".join(buf))
        return out

    def flatten_to_budget(text: str, level: int = 0) -> list[str]:
        if count_words(text) <= budget_words:
            return [text]
        units = split_units(text, level)
        if len(units) <= 1:
            if level < 4:
                return flatten_to_budget(text, level + 1)
            return [text]
        result: list[str] = []
        for unit in units:
            if count_words(unit) > budget_words and level < 4:
                result.extend(flatten_to_budget(unit, level + 1))
            else:
                result.append(unit)
        return result

    atomic_units = flatten_to_budget(body, 0)
    chunks: list[str] = []
    current_parts: list[str] = []
    current_words = 0

    for unit in atomic_units:
        u_words = count_words(unit)
        if current_parts and current_words + u_words > budget_words:
            chunks.append("".join(current_parts).strip())
            current_parts = [unit]
            current_words = u_words
        else:
            current_parts.append(unit)
            current_words += u_words

    if current_parts:
        chunks.append("".join(current_parts).strip())

    # Repair fenced code blocks if a split occurred inside one.
    repaired: list[str] = []
    active_fence: str | None = None
    for chunk in chunks:
        prefix = f"{active_fence}\n" if active_fence else ""
        fence_state = active_fence
        for line in chunk.splitlines():
            stripped = line.strip()
            if stripped.startswith("```"):
                if fence_state is None:
                    fence_state = stripped
                else:
                    fence_state = None
        suffix = "\n```" if fence_state is not None else ""
        repaired.append((prefix + chunk + suffix).strip())
        active_fence = fence_state

    return [c for c in repaired if c]


def write_markdown_with_split(
    out_dir: Path,
    stem: str,
    content: str,
    max_words: int,
    category: str,
    source_desc: str,
) -> list[ExportedFile]:
    """Write ``content`` as ``<stem>.md`` or split into ``<stem>_partN.md``."""
    normalized = content.replace("\r\n", "\n").replace("\r", "\n").rstrip() + "\n"
    total_words = count_words(normalized)
    if total_words <= max_words:
        target = out_dir / f"{stem}.md"
        target.write_text(normalized, encoding="utf-8", newline="\n")
        return [
            ExportedFile(
                path=target,
                rel_name=target.name,
                category=category,
                source_desc=source_desc,
                words=total_words,
                size_bytes=target.stat().st_size,
            )
        ]

    title, body = _extract_title_and_body(normalized)
    header_reserve = count_words(title) + 25 if title else 25
    budget = max(100, max_words - header_reserve)
    chunks = _split_into_chunks(body, budget)
    total_parts = len(chunks)

    written: list[ExportedFile] = []
    for idx, chunk in enumerate(chunks, start=1):
        part_header = (
            f"{title} (Part {idx} of {total_parts})\n\n"
            f"> Auto-split part {idx}/{total_parts} of `{stem}.md` "
            f"(limit: {max_words:,} words/file).\n\n"
            if title
            else f"# {stem} (Part {idx} of {total_parts})\n\n"
        )
        part_text = (part_header + chunk).rstrip() + "\n"
        target = out_dir / f"{stem}_part{idx}.md"
        target.write_text(part_text, encoding="utf-8", newline="\n")
        written.append(
            ExportedFile(
                path=target,
                rel_name=target.name,
                category=category,
                source_desc=f"{source_desc} (part {idx}/{total_parts})",
                words=count_words(part_text),
                size_bytes=target.stat().st_size,
            )
        )
    return written


# ---------------------------------------------------------------------------
# Bundle 1: 01-systems-gdd
# ---------------------------------------------------------------------------


def build_systems_bundle(
    repo_root: Path,
    out_root: Path,
    max_words: int,
) -> list[ExportedFile]:
    """Export GDDs, architecture docs, and the entity registry into 01-systems-gdd/."""
    bundle_dir = out_root / "01-systems-gdd"
    prepare_bundle_dir(bundle_dir)

    exported: list[ExportedFile] = []
    used_stems: set[str] = {"00_INDEX"}

    def unique_stem(desired: str) -> str:
        stem = desired
        counter = 2
        while stem in used_stems:
            stem = f"{desired}_{counter}"
            counter += 1
        used_stems.add(stem)
        return stem

    # 1. Copy design/gdd/*.md (and any non-skipped subdir markdowns with prefix)
    gdd_dir = repo_root / "design/gdd"
    if gdd_dir.is_dir():
        gdd_files: list[Path] = []
        for path in sorted(gdd_dir.rglob("*.md")):
            rel_parts = path.relative_to(gdd_dir).parts
            if any(part in SKIP_GDD_DIRS for part in rel_parts[:-1]):
                continue
            gdd_files.append(path)

        for path in gdd_files:
            rel = path.relative_to(gdd_dir)
            if len(rel.parts) == 1:
                stem = unique_stem(path.stem)
            else:
                prefix = "__".join(rel.parts[:-1])
                stem = unique_stem(f"{prefix}__{path.stem}")
            text = path.read_text(encoding="utf-8")
            exported.extend(
                write_markdown_with_split(
                    out_dir=bundle_dir,
                    stem=stem,
                    content=text,
                    max_words=max_words,
                    category="Systems GDD",
                    source_desc=path.relative_to(repo_root).as_posix(),
                )
            )

    # 2. Copy core architecture documents
    arch_docs = [
        ("architecture", repo_root / "docs/architecture/architecture.md", "Architecture"),
        ("control-manifest", repo_root / "docs/architecture/control-manifest.md", "Architecture"),
    ]
    for desired_stem, src_path, category in arch_docs:
        if src_path.is_file():
            stem = unique_stem(desired_stem)
            text = src_path.read_text(encoding="utf-8")
            exported.extend(
                write_markdown_with_split(
                    out_dir=bundle_dir,
                    stem=stem,
                    content=text,
                    max_words=max_words,
                    category=category,
                    source_desc=src_path.relative_to(repo_root).as_posix(),
                )
            )

    # 3. Wrap entity registry YAML as Markdown (NotebookLM does not accept .yaml)
    registry_candidates = [
        repo_root / "design/registry/entities.yaml",
        repo_root / "design/entities.yaml",
    ]
    registry_path = next((p for p in registry_candidates if p.is_file()), None)
    if registry_path is not None:
        raw_yaml = registry_path.read_text(encoding="utf-8").replace("\r\n", "\n").replace("\r", "\n").rstrip()
        rel_src = registry_path.relative_to(repo_root).as_posix()
        wrapped = (
            "# Entity Registry (entities.yaml)\n\n"
            f"> Wrapped from `{rel_src}` into Markdown so NotebookLM can ingest it directly.\n\n"
            "```yaml\n"
            f"{raw_yaml}\n"
            "```\n"
        )
        stem = unique_stem("entities-registry")
        exported.extend(
            write_markdown_with_split(
                out_dir=bundle_dir,
                stem=stem,
                content=wrapped,
                max_words=max_words,
                category="Entity Registry",
                source_desc=rel_src,
            )
        )

    # 4. Write deterministic 00_INDEX.md
    total_words = sum(f.words for f in exported)
    total_bytes = sum(f.size_bytes for f in exported)
    cat_counts = Counter(f.category for f in exported)

    lines = [
        "# Ten Thousand Daos — Systems & Architecture Bundle Index",
        "",
        "NotebookLM source bundle containing the game design documents (GDDs), core technical",
        "architecture, control manifest, and canonical entity registry for *Ten Thousand Daos*.",
        "",
        "## Bundle Summary",
        "",
        f"- **Source files exported:** {len(exported)} (excluding this index)",
        f"- **Total words:** {total_words:,}",
        f"- **Total size:** {total_bytes:,} bytes",
        f"- **Per-file word cap:** {max_words:,}",
        "- **Categories:** "
        + ", ".join(f"{cat}: {cat_counts[cat]}" for cat in sorted(cat_counts)),
        "",
        "## File Manifest",
        "",
        "| File | Category | Source | Words | Bytes |",
        "|---|---|---|---:|---:|",
    ]
    for item in sorted(exported, key=lambda f: f.rel_name):
        lines.append(
            f"| `{item.rel_name}` | {md_escape_cell(item.category)} | "
            f"`{item.source_desc}` | {item.words:,} | {item.size_bytes:,} |"
        )

    index_files = write_markdown_with_split(
        out_dir=bundle_dir,
        stem="00_INDEX",
        content="\n".join(lines),
        max_words=max_words,
        category="Index",
        source_desc="Generated manifest",
    )
    return index_files + exported


# ---------------------------------------------------------------------------
# Bundle 2: 02-world-lore-canon
# ---------------------------------------------------------------------------


def _format_element(key: str) -> str:
    return ELEMENT_LABELS.get(key, key)


def _format_realm_info(
    realm_id: str | None,
    stage: Any,
    realms_map: dict[str, dict[str, Any]],
) -> str:
    if not realm_id:
        return "Unknown"
    rec = realms_map.get(realm_id, {})
    name_hv = rec.get("name") or REALM_DISPLAY_FALLBACK.get(realm_id, (realm_id, 120))[0]
    en_name = REALM_EN_NAMES.get(realm_id)
    label = f"{name_hv} ({en_name})" if en_name and en_name not in name_hv else name_hv
    if isinstance(stage, int) and 0 <= stage < len(STAGE_LABELS):
        return f"{label} — {STAGE_LABELS[stage]}"
    if isinstance(stage, int):
        return f"{label} — Stage {stage}"
    return label


def _compute_aging_phase(
    born: Any,
    died: Any,
    alive: bool,
    realm_id: str | None,
    start_year: int,
    realms_map: dict[str, dict[str, Any]],
) -> tuple[str, str]:
    """Compute (age_text, aging_phase_text) matching PortraitPicker.phase_for()."""
    if not isinstance(born, (int, float)):
        return ("Unknown", "Unknown")
    born_i = int(born)
    realm_idx = REALM_ORDER.get(realm_id or "luyen_khi", 0)
    lifespan = int(
        realms_map.get(realm_id or "", {}).get(
            "lifespan",
            REALM_DISPLAY_FALLBACK.get(realm_id or "luyen_khi", ("", 120))[1],
        )
    )
    if not alive:
        if isinstance(died, (int, float)):
            age = max(0, int(died) - born_i)
            return (f"{age} at death (Y{born_i}–Y{int(died)})", "Deceased (Historical)")
        return (f"Born Y{born_i}", "Deceased (Historical)")

    age = max(0, start_year - born_i)
    ratio = age / max(1, lifespan)
    if ratio < 0.3:
        look = "youth"
    elif ratio > 0.75:
        look = "elder"
    else:
        look = "prime"

    if realm_idx >= 3 or (realm_idx >= 2 and look == "elder") or age >= 85:
        phase = "Phase 2 (Transcendent / Elder)"
    elif realm_idx >= 2 or age >= 32 or (look != "youth" and realm_idx >= 1):
        phase = "Phase 1 (Prime / Core Formation)"
    else:
        phase = "Phase 0 (Youth / Base)"

    pct = int(round(ratio * 100))
    return (
        f"{age} yrs (Born Y{born_i}; {pct}% of {lifespan}y lifespan)",
        f"{phase}, look={look}",
    )


def _format_bi_text(vi_text: str, en_text: str) -> str:
    """Format bilingual VI/EN text compactly without duplicating identical strings."""
    vi = clean_inline(vi_text)
    en = clean_inline(en_text)
    if vi and en and vi != en:
        return f"**VI:** {vi} | **EN:** {en}"
    return en or vi


def _collect_flags_from_node(node: Any, read_flags: set[str], write_flags: set[str]) -> None:
    """Recursively extract flag names read in conditions or set in effects/branches."""
    if isinstance(node, list):
        for item in node:
            _collect_flags_from_node(item, read_flags, write_flags)
        return
    if not isinstance(node, dict):
        return

    node_type = node.get("type")
    if node_type == "has_flag" and node.get("flag"):
        read_flags.add(str(node["flag"]))
    elif node_type == "set_flag" and node.get("flag"):
        write_flags.add(str(node["flag"]))
    elif node_type == "chronicle_hidden" and node.get("chronicle_id"):
        read_flags.add(f"chronicle_hidden:{node['chronicle_id']}")
    elif node_type == "uncover_chronicle" and node.get("chronicle_id"):
        write_flags.add(f"uncover_chronicle:{node['chronicle_id']}")
    elif node_type == "has_event_hook" and node.get("hook"):
        read_flags.add(f"hook:{node['hook']}")

    for key in ("requires_flags", "forbidden_flags", "fail_flags", "protected_romance_flags"):
        val = node.get(key)
        if isinstance(val, list):
            for flag in val:
                if flag:
                    prefix = "!" if key == "forbidden_flags" else ""
                    read_flags.add(f"{prefix}{flag}")
    for key in ("set_world_flags", "clear_world_flags"):
        val = node.get(key)
        if isinstance(val, list):
            for flag in val:
                if flag:
                    prefix = "-" if key == "clear_world_flags" else ""
                    write_flags.add(f"{prefix}{flag}")

    for v in node.values():
        if isinstance(v, (dict, list)):
            _collect_flags_from_node(v, read_flags, write_flags)


def _summarize_condition(cond: Any) -> str:
    """Render a compact, readable summary of an event/story condition dict."""
    if not cond:
        return ""
    if isinstance(cond, list):
        parts = [_summarize_condition(c) for c in cond]
        return "; ".join(p for p in parts if p)
    if not isinstance(cond, dict):
        return clean_inline(cond)

    ctype = cond.get("type", "")
    if ctype in ("all", "any"):
        sub_list = cond.get("conditions") or cond.get("items") or []
        joiner = " AND " if ctype == "all" else " OR "
        parts = [_summarize_condition(c) for c in sub_list]
        return "(" + joiner.join(p for p in parts if p) + ")"
    if ctype == "not":
        inner = cond.get("condition") or cond.get("item")
        return f"NOT ({_summarize_condition(inner)})"
    if ctype == "has_flag":
        scope = cond.get("scope", "")
        return f"flag({scope}:{cond.get('flag')})" if scope else f"flag({cond.get('flag')})"
    if ctype == "var_cmp":
        return f"{cond.get('var')} {cond.get('op', '==')} {cond.get('value')}"
    if ctype == "chronicle_hidden":
        return f"chronicle_hidden({cond.get('chronicle_id')})"
    if ctype == "has_event_hook":
        return f"hook({cond.get('hook')})"
    if ctype == "realm_min":
        val = cond.get("value") if cond.get("value") is not None else cond.get("realm")
        return f"realm>={val}"
    if ctype == "stage_min":
        val = cond.get("value") if cond.get("value") is not None else cond.get("stage")
        return f"stage>={val}"
    if ctype == "year_min":
        val = cond.get("value") if cond.get("value") is not None else cond.get("year")
        return f"year>={val}"
    if ctype == "year_max":
        val = cond.get("value") if cond.get("value") is not None else cond.get("year")
        return f"year<={val}"
    if ctype:
        extras = [
            f"{k}={v}"
            for k, v in sorted(cond.items())
            if k not in ("type", "scope") and not isinstance(v, (dict, list))
        ]
        return f"{ctype}({', '.join(extras)})" if extras else str(ctype)
    return clean_inline(json.dumps(cond, ensure_ascii=False, sort_keys=True))


def render_glossary(repo_root: Path) -> tuple[str, dict[str, int]]:
    """Compile ``01_glossary_han_viet.md`` from ``glossary.json`` and ``design/glossary.md``."""
    glossary_json = load_json(repo_root / "assets/data/glossary.json", {}) or {}
    tiers = glossary_json.get("tiers") or {}
    collision_rules = glossary_json.get("collision_rules") or {}
    exemptions = glossary_json.get("exemptions") or {}
    terms = glossary_json.get("terms") or []

    lines: list[str] = [
        "# Hán-Việt Terminology & Localization Glossary",
        "",
        "Authoritative canon glossary compiled from `assets/data/glossary.json` (5-tier Hán-Việt SSOT)",
        "and `design/glossary.md` (broader English ↔ Hán-Việt design reference).",
        "",
    ]

    if tiers:
        lines.extend([
            "## 1. Terminology Tiers",
            "",
            "| Tier | Name | VI Rule | EN Tight Rule | EN Rich Rule | ZH Rule |",
            "|---|---|---|---|---|---|",
        ])
        for tier_id in sorted(tiers.keys()):
            t = tiers[tier_id] or {}
            lines.append(
                f"| `{tier_id}` | {md_escape_cell(t.get('name'))} | "
                f"{md_escape_cell(t.get('vi_rule'))} | {md_escape_cell(t.get('en_tight_rule'))} | "
                f"{md_escape_cell(t.get('en_rich_rule'))} | {md_escape_cell(t.get('zh_rule'))} |"
            )
        lines.append("")

    if collision_rules:
        lines.extend(["## 2. Collision Guards (C1–C10)", ""])
        for rule_id in sorted(collision_rules.keys(), key=lambda r: (re.sub(r"\d+", "", r), int(re.sub(r"\D+", "", r) or 0))):
            rule_text = clean_inline(collision_rules[rule_id])
            ex_list = exemptions.get(rule_id) or []
            ex_note = f" *(Exemptions: {', '.join(str(x) for x in ex_list)})*" if ex_list else ""
            lines.append(f"- **{rule_id}:** {rule_text}{ex_note}")
        lines.append("")

    if terms:
        lines.extend([
            f"## 3. Canonical SSOT Terms ({len(terms)} Entries)",
            "",
            "| ID | Tier | Hán-Việt (VI) | Hán Tự | English (EN) | EN Rich Format | ZH (CN / TW) | Forbidden Aliases |",
            "|---|---|---|---|---|---|---|---|",
        ])
        sorted_terms = sorted(terms, key=lambda t: (str(t.get("tier", "")), str(t.get("id", ""))))
        for term in sorted_terms:
            zh_cn = clean_inline(term.get("zh_cn"))
            zh_tw = clean_inline(term.get("zh_tw"))
            zh_cell = f"{zh_cn} / {zh_tw}" if zh_cn != zh_tw else zh_cn
            forbidden = ", ".join(clean_inline(a) for a in (term.get("forbidden_aliases") or []))
            lines.append(
                f"| `{clean_inline(term.get('id'))}` | `{clean_inline(term.get('tier'))}` | "
                f"{md_escape_cell(term.get('vi'))} | {md_escape_cell(term.get('han_tu'))} | "
                f"{md_escape_cell(term.get('en'))} | {md_escape_cell(term.get('en_rich_format'))} | "
                f"{md_escape_cell(zh_cell)} | {md_escape_cell(forbidden)} |"
            )
        lines.append("")

        lines.extend(["## 4. Term Context Notes & In-Game Wiki Entries", ""])
        for term in sorted_terms:
            tid = clean_inline(term.get("id"))
            vi = clean_inline(term.get("vi"))
            han = clean_inline(term.get("han_tu"))
            en = clean_inline(term.get("en"))
            notes = clean_inline(term.get("context_notes"))
            sum_en = clean_inline(term.get("wiki_summary_en"))
            sum_vi = clean_inline(term.get("wiki_summary_vi"))
            body_en = clean_block(term.get("wiki_body_en"))
            body_vi = clean_block(term.get("wiki_body_vi"))
            if not any((notes, sum_en, sum_vi, body_en, body_vi)):
                continue
            header = f"### {vi}"
            if han:
                header += f" ({han})"
            if en and en != vi:
                header += f" — {en}"
            lines.append(f"{header} [`{tid}`]")
            if notes:
                lines.append(f"- **Usage Notes:** {notes}")
            if sum_en or sum_vi:
                lines.append(f"- **Summary:** {_format_bi_text(sum_vi, sum_en)}")
            if body_en:
                lines.append(f"- **Wiki (EN):** {clean_inline(body_en)}")
            if body_vi:
                lines.append(f"- **Wiki (VI):** {clean_inline(body_vi)}")
            lines.append("")

    design_glossary_path = repo_root / "design/glossary.md"
    if design_glossary_path.is_file():
        raw_md = clean_block(design_glossary_path.read_text(encoding="utf-8"))
        # Demote heading levels by 1 so it nests cleanly inside section 5.
        demoted = re.sub(r"(?m)^(#{1,5}) ", r"#\1 ", raw_md)
        lines.extend([
            "## 5. Extended Design Glossary (`design/glossary.md`)",
            "",
            demoted,
            "",
        ])

    return "\n".join(lines), {"glossary_terms": len(terms), "collision_rules": len(collision_rules)}


def render_sects_and_factions(
    world_history: dict[str, Any],
    world_continent: dict[str, Any],
    place_lore_map: dict[str, dict[str, Any]],
    realms_map: dict[str, dict[str, Any]],
) -> tuple[str, dict[str, int]]:
    """Compile ``02_sects_and_factions.md`` from live world data."""
    sects = world_history.get("sects") or []
    fallen_sects = world_history.get("fallen_sects") or []
    people = world_history.get("people") or []
    ties = world_history.get("ties") or []
    legendary_items = world_history.get("legendary_items") or []
    territory = world_history.get("territory") or {}

    regions_by_id = {r["id"]: r for r in (world_continent.get("regions") or []) if "id" in r}
    places_by_id = {p["id"]: p for p in (world_continent.get("places") or []) if "id" in p}
    people_by_key = {p["key"]: p for p in people if "key" in p}
    sects_by_key = {s["key"]: s for s in sects if "key" in s}

    # Index living members, vassals, items, wars, grudges, and cross-sect ties per sect.
    living_by_sect: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for person in people:
        if person.get("alive", True) and person.get("sect"):
            living_by_sect[str(person["sect"])].append(person)

    vassals_by_lord: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for sect in sects:
        lord = sect.get("lord")
        if lord:
            vassals_by_lord[str(lord)].append(sect)

    items_by_sect: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for item in legendary_items:
        holder = people_by_key.get(str(item.get("holder", "")))
        holder_sect = holder.get("sect") if holder else None
        made_by = item.get("made_by")
        for sk in sorted({x for x in (holder_sect, made_by) if x}):
            items_by_sect[str(sk)].append(item)

    wars_by_sect: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for war in territory.get("wars") or []:
        involved: set[str] = set()
        for side in war.get("sides") or []:
            if isinstance(side, list):
                involved.update(str(x) for x in side)
            elif isinstance(side, str):
                involved.add(side)
        for sk in involved:
            wars_by_sect[sk].append(war)

    grudges_by_sect: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for grudge in territory.get("grudges") or []:
        for sk in grudge.get("pair") or []:
            grudges_by_sect[str(sk)].append(grudge)

    cross_ties: dict[str, dict[str, Counter[str]]] = defaultdict(lambda: defaultdict(Counter))
    for tie in ties:
        pa = people_by_key.get(str(tie.get("a", "")))
        pb = people_by_key.get(str(tie.get("b", "")))
        if not pa or not pb:
            continue
        sa, sb = pa.get("sect"), pb.get("sect")
        if sa and sb and sa != sb:
            kind = str(tie.get("kind") or "tie")
            cross_ties[str(sa)][str(sb)][kind] += 1
            cross_ties[str(sb)][str(sa)][kind] += 1

    great_sects = sorted(
        [s for s in sects if s.get("kind") == "great"],
        key=lambda s: (int(s.get("tier", 1)), str(s.get("key", ""))),
    )
    minor_sects = sorted(
        [s for s in sects if s.get("kind") != "great"],
        key=lambda s: (str(s.get("lord") or "~"), int(s.get("region") or 999), str(s.get("key", ""))),
    )

    def region_label(rid: Any) -> str:
        rec = regions_by_id.get(rid)
        if not rec:
            return f"Region {rid}"
        return f"R{rid} {rec.get('name', '')} ({rec.get('gloss', '')})"

    def sect_label(skey: str | None) -> str:
        if not skey:
            return "Independent"
        rec = sects_by_key.get(skey)
        if not rec:
            return skey
        return f"{rec.get('name', skey)} (`{skey}`)"

    def render_sect_block(sect: dict[str, Any]) -> list[str]:
        skey = str(sect.get("key", ""))
        name = clean_inline(sect.get("name") or skey)
        han = clean_inline(sect.get("name_han"))
        gloss = clean_inline(sect.get("gloss"))
        kind = clean_inline(sect.get("kind") or "minor")
        tier = sect.get("tier", 1 if kind == "great" else 2)
        alignment = clean_inline(sect.get("alignment"))
        founded = sect.get("founded")
        specialty = clean_inline(sect.get("specialty"))
        doctrine = clean_inline(sect.get("doctrine"))
        craft = clean_inline(sect.get("craft"))
        lord = sect.get("lord")
        loyalty = sect.get("loyalty")

        seat_id = sect.get("seat")
        seat_place = places_by_id.get(seat_id, {}) if seat_id is not None else {}
        seat_name = clean_inline(seat_place.get("name") or (f"Place #{seat_id}" if seat_id else "Unknown"))
        seat_lore_rec = place_lore_map.get(str(seat_id), {}) if seat_id is not None else {}

        reg_ids = sect.get("regions") if isinstance(sect.get("regions"), list) else (
            [sect["region"]] if sect.get("region") is not None else []
        )
        reg_text = ", ".join(region_label(r) for r in reg_ids) or "Unknown"

        leader_key = sect.get("leader")
        leader = people_by_key.get(str(leader_key or ""))
        if leader:
            leader_text = (
                f"{clean_inline(leader.get('name'))} (`{leader_key}`, "
                f"{_format_realm_info(leader.get('realm'), leader.get('stage'), realms_map)})"
            )
        elif leader_key:
            leader_text = f"`{leader_key}`"
        else:
            leader_text = "None recorded"

        elements = [_format_element(e) for e in (sect.get("lineage_elements") or sect.get("leans") or [])]
        variants = [_format_element(e) for e in (sect.get("accepted_variants") or [])]

        members = living_by_sect.get(skey, [])
        realm_counts = Counter(str(m.get("realm") or "unknown") for m in members)
        realm_breakdown = ", ".join(
            f"{REALM_EN_NAMES.get(r, r)}: {realm_counts[r]}"
            for r in sorted(realm_counts.keys(), key=lambda x: -REALM_ORDER.get(x, -1))
        )

        levels = sect.get("levels") or {}
        levels_str = ", ".join(f"{k}={levels[k]}" for k in sorted(levels.keys())) if levels else ""

        header = f"### {name}"
        if han:
            header += f" ({han})"
        if gloss:
            header += f" — {gloss}"
        block = [
            f"{header} [`{skey}`]",
            f"- **Tier / Kind:** Tier {tier} ({kind}) | **Alignment:** {alignment or '—'} | **Founded:** Year {founded if founded is not None else '?'}",
            f"- **Region(s):** {reg_text} | **Seat:** {seat_name} (Place #{seat_id})",
            f"- **Leader:** {leader_text} | **Living Authored Cast:** {len(members)}"
            + (f" ({realm_breakdown})" if realm_breakdown else ""),
        ]
        meta_parts: list[str] = []
        if specialty:
            meta_parts.append(f"**Specialty:** {specialty}")
        if doctrine:
            meta_parts.append(f"**Doctrine:** {doctrine}")
        if craft:
            meta_parts.append(f"**Craft:** {craft}")
        if elements:
            meta_parts.append(f"**Elements:** {', '.join(elements)}")
        if variants:
            meta_parts.append(f"**Accepted Variants:** {', '.join(variants)}")
        if meta_parts:
            block.append("- " + " | ".join(meta_parts))

        econ_parts: list[str] = []
        if levels_str:
            econ_parts.append(f"**Levels:** {levels_str}")
        if sect.get("treasury") is not None:
            econ_parts.append(f"**Treasury:** {sect['treasury']:,} spirit stones")
        if lord:
            loy = f" (loyalty {loyalty})" if loyalty is not None else ""
            econ_parts.append(f"**Overlord:** {sect_label(str(lord))}{loy}")
        if econ_parts:
            block.append("- " + " | ".join(econ_parts))

        vassals = sorted(vassals_by_lord.get(skey, []), key=lambda v: str(v.get("key", "")))
        if vassals:
            v_list = ", ".join(f"{clean_inline(v.get('name'))} (`{v.get('key')}`)" for v in vassals)
            block.append(f"- **Vassal Sects ({len(vassals)}):** {v_list}")

        s_items = sorted(items_by_sect.get(skey, []), key=lambda it: str(it.get("key", "")))
        if s_items:
            it_str = "; ".join(
                f"{clean_inline(it.get('name'))} ({clean_inline(it.get('gloss'))}, `{it.get('key')}`)"
                for it in s_items
            )
            block.append(f"- **Legendary Treasures:** {it_str}")

        if seat_lore_rec.get("look"):
            block.append(f"- **Seat Appearance:** {clean_inline(seat_lore_rec['look'])}")
        if seat_lore_rec.get("lore"):
            block.append(f"- **Seat & Sect Lore:** {clean_inline(seat_lore_rec['lore'])}")
        if seat_lore_rec.get("history"):
            block.append(f"- **Seat History:** {clean_inline(seat_lore_rec['history'])}")

        # Relations: grudges, wars, top cross-sect personal ties
        rel_notes: list[str] = []
        for g in grudges_by_sect.get(skey, []):
            others = [x for x in (g.get("pair") or []) if x != skey]
            other_str = ", ".join(sect_label(o) for o in others)
            causes = ", ".join(str(c) for c in (g.get("from") or []))
            rel_notes.append(f"Grudge vs {other_str} (score {g.get('g')}; causes: {causes})")
        for w in wars_by_sect.get(skey, []):
            yrs = w.get("years") or []
            yr_str = f"Y{yrs[0]}–{yrs[1]}" if len(yrs) == 2 else str(yrs)
            rel_notes.append(f"War: {clean_inline(w.get('name'))} ({yr_str})")
        if rel_notes:
            block.append("- **Historical Wars & Grudges:** " + "; ".join(rel_notes))

        ct = cross_ties.get(skey, {})
        if ct:
            ranked = sorted(ct.items(), key=lambda kv: (-sum(kv[1].values()), kv[0]))[:8]
            ct_parts = []
            for other_sk, kinds_counter in ranked:
                total_t = sum(kinds_counter.values())
                top_kinds = ", ".join(
                    f"{k}:{v}" for k, v in sorted(kinds_counter.items(), key=lambda x: (-x[1], x[0]))[:3]
                )
                ct_parts.append(f"{sect_label(other_sk)} ({total_t}: {top_kinds})")
            block.append("- **Key Cross-Sect Character Ties:** " + "; ".join(ct_parts))

        block.append("")
        return block

    lines: list[str] = [
        "# Sects & Factions of the Continent (Year 1200)",
        "",
        f"Compiled from live `world_history.json`, `world_continent.json`, and `world_place_lore.json`.",
        f"Covers **{len(great_sects)} Great Sects**, **{len(minor_sects)} Minor Sects**, and **{len(fallen_sects)} Fallen Sects**.",
        "",
        "## Quick Reference Table — Active Sects",
        "",
        "| Key | Name | Hán Tự | Tier | Alignment | Overlord | Region(s) | Leader | Living Cast |",
        "|---|---|---|---:|---|---|---|---|---:|",
    ]
    for sect in great_sects + minor_sects:
        skey = str(sect.get("key", ""))
        tier = sect.get("tier", 1 if sect.get("kind") == "great" else 2)
        reg_ids = sect.get("regions") if isinstance(sect.get("regions"), list) else (
            [sect["region"]] if sect.get("region") is not None else []
        )
        reg_short = ", ".join(f"R{r}" for r in reg_ids)
        leader = people_by_key.get(str(sect.get("leader") or ""))
        leader_name = clean_inline(leader.get("name")) if leader else clean_inline(sect.get("leader") or "—")
        lines.append(
            f"| `{skey}` | {md_escape_cell(sect.get('name'))} | {md_escape_cell(sect.get('name_han'))} | "
            f"{tier} | {md_escape_cell(sect.get('alignment'))} | "
            f"{md_escape_cell(sect.get('lord') or '—')} | {reg_short} | "
            f"{md_escape_cell(leader_name)} | {len(living_by_sect.get(skey, []))} |"
        )
    lines.append("")

    lines.extend([f"## Great Sects ({len(great_sects)})", ""])
    for sect in great_sects:
        lines.extend(render_sect_block(sect))

    lines.extend([f"## Minor Sects ({len(minor_sects)})", ""])
    for sect in minor_sects:
        lines.extend(render_sect_block(sect))

    if fallen_sects:
        lines.extend([f"## Fallen & Extinct Sects ({len(fallen_sects)})", ""])
        for fs in sorted(fallen_sects, key=lambda x: (int(x.get("fell") or 9999), str(x.get("key", "")))):
            name = clean_inline(fs.get("name"))
            han = clean_inline(fs.get("name_han"))
            gloss = clean_inline(fs.get("gloss"))
            lands = ", ".join(region_label(r) for r in (fs.get("land") or [])) or "—"
            lines.append(f"### {name} ({han}) — {gloss} [`{fs.get('key')}`]")
            lines.append(
                f"- **Founded:** Year {fs.get('founded', '?')} | **Fell:** Year {fs.get('fell', '?')} | "
                f"**Former Regions:** {lands}"
            )
            if fs.get("cause"):
                lines.append(f"- **Cause of Fall:** {clean_inline(fs['cause'])}")
            if fs.get("ruin") is not None:
                ruin_pl = places_by_id.get(fs["ruin"], {})
                lines.append(f"- **Ruin Site:** {clean_inline(ruin_pl.get('name') or fs['ruin'])} (Place #{fs['ruin']})")
            lines.append("")

    # Diplomatic relations summary
    lines.extend(["## Continental Relations, Grudges & Wars Summary", ""])
    grudges = territory.get("grudges") or []
    if grudges:
        lines.append("### Formal Sect Grudges")
        lines.append("")
        for g in sorted(grudges, key=lambda x: tuple(x.get("pair") or [])):
            pair = g.get("pair") or []
            pair_str = " ↔ ".join(sect_label(p) for p in pair)
            causes = ", ".join(str(c) for c in (g.get("from") or []))
            lines.append(f"- {pair_str}: **score {g.get('g')}** (from: {causes})")
        lines.append("")

    vassal_changes = territory.get("vassal_lord_changes") or []
    if vassal_changes:
        lines.append("### Historical Vassalage Shifts")
        lines.append("")
        for vc in sorted(vassal_changes, key=lambda x: (int(x.get("year") or 0), str(x.get("sect", "")))):
            lines.append(
                f"- **Year {vc.get('year')}:** {sect_label(vc.get('sect'))} shifted from "
                f"{sect_label(vc.get('from'))} to {sect_label(vc.get('to'))} ({clean_inline(vc.get('how'))})."
            )
        lines.append("")

    wars = territory.get("wars") or []
    if wars:
        lines.extend([
            "### Historical Sect Wars",
            "",
            "| Years | War | Hán-Việt | Sides | Outcome |",
            "|---|---|---|---|---|",
        ])
        for w in sorted(wars, key=lambda x: ((x.get("years") or [0])[0], str(x.get("key", "")))):
            yrs = w.get("years") or []
            yr_str = f"Y{yrs[0]}–{yrs[1]}" if len(yrs) == 2 else str(yrs)
            sides_str = " vs ".join(
                ", ".join(s) if isinstance(s, list) else str(s)
                for s in (w.get("sides") or [])
            )
            lines.append(
                f"| {yr_str} | {md_escape_cell(w.get('name'))} | {md_escape_cell(w.get('name_hv'))} | "
                f"{md_escape_cell(sides_str)} | {md_escape_cell(w.get('outcome'))} |"
            )
        lines.append("")

    return "\n".join(lines), {
        "great_sects": len(great_sects),
        "minor_sects": len(minor_sects),
        "fallen_sects": len(fallen_sects),
    }


def render_places_by_region(
    world_continent: dict[str, Any],
    place_lore_map: dict[str, dict[str, Any]],
    world_provinces: dict[str, Any],
    world_history: dict[str, Any],
) -> tuple[str, dict[str, int]]:
    """Compile ``03_places_by_region.md`` grouped by the 20 continental regions."""
    regions = sorted(world_continent.get("regions") or [], key=lambda r: int(r.get("id", 0)))
    regions_by_id = {r["id"]: r for r in regions if "id" in r}
    places = world_continent.get("places") or []
    provinces = world_provinces.get("provinces") or []
    famous_sites = world_history.get("famous_sites") or []
    features = world_history.get("features") or []
    sects_by_key = {s["key"]: s for s in (world_history.get("sects") or []) if "key" in s}

    places_by_region: dict[int, list[dict[str, Any]]] = defaultdict(list)
    for pl in places:
        places_by_region[int(pl.get("region", 0))].append(pl)

    provs_by_region: dict[int, list[dict[str, Any]]] = defaultdict(list)
    for prov in provinces:
        provs_by_region[int(prov.get("region", 0))].append(prov)

    famous_by_region: dict[int, list[dict[str, Any]]] = defaultdict(list)
    for site in famous_sites:
        famous_by_region[int(site.get("region", 0))].append(site)

    def sect_name(skey: Any) -> str:
        if not skey:
            return "Unclaimed"
        rec = sects_by_key.get(str(skey))
        return f"{clean_inline(rec.get('name'))} (`{skey}`)" if rec else str(skey)

    lines: list[str] = [
        "# Places, Provinces & Landmarks by Region",
        "",
        f"Continental gazetteer covering **{len(regions)} regions**, **{len(provinces)} provinces**, "
        f"**{len(places)} named places**, **{len(famous_sites)} famous sites**, and **{len(features)} major geographic features**.",
        "",
    ]

    if features:
        lines.extend([
            "## Major Continental Features & Landmarks",
            "",
            "| Name | Kind | Tile |",
            "|---|---|---|",
        ])
        for feat in sorted(features, key=lambda f: (str(f.get("kind", "")), str(f.get("name", "")))):
            lines.append(
                f"| {md_escape_cell(feat.get('name'))} | `{clean_inline(feat.get('kind'))}` | "
                f"{clean_inline(feat.get('tile'))} |"
            )
        lines.append("")

    for reg in regions:
        rid = int(reg.get("id", 0))
        rname = clean_inline(reg.get("name"))
        rhan = clean_inline(reg.get("name_han"))
        rgloss = clean_inline(reg.get("gloss"))
        biomes = reg.get("biomes") or []
        if isinstance(biomes, dict):
            top_biomes = ", ".join(
                f"{b} ({v})"
                for b, v in sorted(biomes.items(), key=lambda kv: (-float(kv[1]), str(kv[0])))[:5]
            )
        elif isinstance(biomes, list):
            biome_pairs = [
                (clean_inline(item.get("biome")), item.get("share"))
                for item in biomes
                if isinstance(item, dict) and item.get("biome")
            ]
            top_biomes = ", ".join(
                f"{b} ({s}%)" if s is not None else b
                for b, s in sorted(
                    biome_pairs,
                    key=lambda kv: (-(float(kv[1]) if isinstance(kv[1], (int, float)) else 0.0), kv[0]),
                )[:5]
            )
        else:
            top_biomes = ""
        neighbours = [
            f"R{nb['region']} {clean_inline(regions_by_id.get(nb['region'], {}).get('name', ''))}"
            for nb in sorted(reg.get("neighbours") or [], key=lambda x: int(x.get("region", 0)))
            if isinstance(nb, dict) and "region" in nb
        ]

        reg_places = sorted(
            places_by_region.get(rid, []),
            key=lambda p: (
                0 if place_lore_map.get(str(p.get("id", "")), {}).get("special") else 1,
                PLACE_KIND_PRIORITY.get(str(p.get("kind", "")), 99),
                str(p.get("name", "")),
                int(p.get("id", 0)),
            ),
        )
        reg_provs = sorted(provs_by_region.get(rid, []), key=lambda p: (str(p.get("name", "")), int(p.get("id", 0))))
        reg_famous = sorted(famous_by_region.get(rid, []), key=lambda s: str(s.get("name", "")))

        lines.extend([
            f"## Region {rid}: {rname} ({rhan}) — {rgloss}",
            "",
            f"- **Controlling Sect:** {sect_name(reg.get('holder'))} | **Landmass:** {clean_inline(reg.get('landmass'))} | "
            f"**Tiles:** {reg.get('tiles', '?')}",
            f"- **Climate:** mean temp {reg.get('mean_temp_c', '?')} °C, mean rainfall {reg.get('mean_rain_mm', '?')} mm",
        ])
        if top_biomes:
            lines.append(f"- **Dominant Biomes:** {top_biomes}")
        if neighbours:
            lines.append(f"- **Bordering Regions:** {', '.join(neighbours)}")
        lines.append(f"- **Contents:** {len(reg_provs)} provinces, {len(reg_places)} named places, {len(reg_famous)} famous sites")
        lines.append("")

        if reg_famous:
            lines.append("### Famous Sites & Secret Realms")
            lines.append("")
            for site in reg_famous:
                sname = clean_inline(site.get("name"))
                shan = clean_inline(site.get("name_han"))
                sgloss = clean_inline(site.get("gloss"))
                lines.append(
                    f"- **{sname}** ({shan} — {sgloss}) [`{clean_inline(site.get('kind'))}`, "
                    f"holder: {sect_name(site.get('holder'))}, tile: {site.get('tile')}]: "
                    f"{clean_inline(site.get('note'))}"
                )
            lines.append("")

        if reg_provs:
            lines.append(f"### Provinces ({len(reg_provs)})")
            lines.append("")
            for prov in reg_provs:
                pname = clean_inline(prov.get("name"))
                phan = clean_inline(prov.get("name_han"))
                pgloss = clean_inline(prov.get("gloss"))
                pkind = clean_inline(prov.get("kind"))
                plore = clean_inline(prov.get("lore"))
                head = f"- **{pname}**"
                if phan:
                    head += f" ({phan})"
                if pgloss:
                    head += f" — {pgloss}"
                head += f" [`{clean_inline(prov.get('key'))}`, {pkind}, seat #{prov.get('seat_place')}]"
                if plore:
                    head += f": {plore}"
                lines.append(head)
            lines.append("")

        if reg_places:
            lines.append(f"### Named Places ({len(reg_places)})")
            lines.append("")
            for pl in reg_places:
                pid = pl.get("id")
                lore_rec = place_lore_map.get(str(pid), {})
                pname = clean_inline(pl.get("name") or lore_rec.get("name") or f"Place #{pid}")
                phan = clean_inline(pl.get("name_han"))
                pgloss = clean_inline(pl.get("gloss"))
                pkind = clean_inline(pl.get("kind"))
                biome = clean_inline(pl.get("biome"))
                elev = pl.get("elevation_km")
                flags: list[str] = []
                if lore_rec.get("special"):
                    flags.append("DEEPENED/SPECIAL")
                if pl.get("port"):
                    flags.append("port")
                if pl.get("coast"):
                    flags.append("coast")
                if pl.get("river"):
                    flags.append("river")
                if pl.get("on_road"):
                    flags.append("road")
                if pl.get("array"):
                    flags.append("array")

                title_line = f"#### #{pid} {pname}"
                if phan:
                    title_line += f" ({phan})"
                if pgloss:
                    title_line += f" — {pgloss}"
                lines.append(title_line)

                meta = [f"Kind: `{pkind}`", f"Biome: {biome or '?'}"]
                if elev is not None:
                    meta.append(f"Elev: {elev} km")
                if pl.get("holder"):
                    meta.append(f"Holder: `{pl['holder']}`")
                elif pl.get("territory"):
                    meta.append(f"Territory: `{pl['territory']}`")
                if pl.get("resource"):
                    meta.append(f"Resource: {clean_inline(pl['resource'])}")
                if pl.get("site_kind"):
                    meta.append(f"Site: {clean_inline(pl['site_kind'])} (grade {pl.get('site_grade', '?')})")
                if pl.get("danger") is not None:
                    meta.append(f"Danger: {pl['danger']}")
                if flags:
                    meta.append(f"Tags: {', '.join(flags)}")
                lines.append("- " + " | ".join(meta))

                if lore_rec.get("projects"):
                    projs = ", ".join(clean_inline(x) for x in lore_rec["projects"])
                    lines.append(f"- **Great Projects:** {projs}")
                if lore_rec.get("look"):
                    lines.append(f"- **Look:** {clean_inline(lore_rec['look'])}")
                if lore_rec.get("lore"):
                    lines.append(f"- **Lore:** {clean_inline(lore_rec['lore'])}")
                if lore_rec.get("history"):
                    lines.append(f"- **History:** {clean_inline(lore_rec['history'])}")
                if pl.get("note"):
                    lines.append(f"- **Note:** {clean_inline(pl['note'])}")
                lines.append("")

    return "\n".join(lines), {
        "regions": len(regions),
        "provinces": len(provinces),
        "places": len(places),
        "famous_sites": len(famous_sites),
        "features": len(features),
    }


def _format_traits_summary(traits_obj: Any) -> str:
    """Format a person's ``traits`` dictionary cleanly."""
    if not isinstance(traits_obj, dict) or not traits_obj:
        return ""
    parts: list[str] = []
    if traits_obj.get("personality"):
        parts.append("Personality: " + ", ".join(clean_inline(x) for x in traits_obj["personality"]))
    if traits_obj.get("calling"):
        parts.append(f"Calling: {clean_inline(traits_obj['calling'])}")
    if traits_obj.get("upbringing"):
        parts.append(f"Upbringing: {clean_inline(traits_obj['upbringing'])}")
    if traits_obj.get("talent"):
        t_items: list[str] = []
        for t in traits_obj["talent"]:
            if isinstance(t, dict):
                t_items.append(f"{t.get('id', '?')}(T{t.get('tier', '?')})")
            else:
                t_items.append(clean_inline(t))
        parts.append("Talent Traits: " + ", ".join(t_items))
    if traits_obj.get("path"):
        parts.append("Path: " + ", ".join(clean_inline(x) for x in traits_obj["path"]))
    if traits_obj.get("fate_given"):
        parts.append("Fate: " + ", ".join(clean_inline(x) for x in traits_obj["fate_given"]))
    if traits_obj.get("gained"):
        parts.append("Gained: " + ", ".join(clean_inline(x) for x in traits_obj["gained"]))
    if traits_obj.get("lifestyle"):
        parts.append(f"Lifestyle: {clean_inline(traits_obj['lifestyle'])}")
    if traits_obj.get("health"):
        parts.append("Health: " + ", ".join(clean_inline(x) for x in traits_obj["health"]))
    if traits_obj.get("coping"):
        parts.append(f"Coping: {clean_inline(traits_obj['coping'])}")
    return " | ".join(parts)


def _format_build_summary(build: Any) -> str:
    """Format a cast member's ``cast_builds`` entry (root, talent stats, Dao, techniques)."""
    if not isinstance(build, dict) or not build:
        return ""
    parts: list[str] = []
    if build.get("archetype"):
        parts.append(f"Archetype: {clean_inline(build['archetype'])}")

    root = build.get("root")
    if isinstance(root, dict):
        elems = root.get("elements") or {}
        vars_ = root.get("variants") or {}
        e_str = ", ".join(f"{k}:{v}" for k, v in sorted(elems.items(), key=lambda kv: (-float(kv[1]), kv[0])))
        v_str = ", ".join(f"{k}:{v}" for k, v in sorted(vars_.items(), key=lambda kv: (-float(kv[1]), kv[0])))
        r_str = e_str + (f" + variants({v_str})" if v_str else "")
        if r_str:
            parts.append(f"Root: {r_str}")

    tp = build.get("thien_phu")
    if isinstance(tp, dict) and tp:
        tp_str = ", ".join(f"{k}={tp[k]}" for k in sorted(tp.keys()))
        parts.append(f"Thiên Phú: {tp_str}")

    dao_bits: list[str] = []
    if build.get("canonical_dao"):
        dao_bits.append(str(build["canonical_dao"]))
    if build.get("dao_facet"):
        dao_bits.append(clean_inline(build["dao_facet"]))
    elif build.get("scripted_dao"):
        dao_bits.append(clean_inline(build["scripted_dao"]))
    if dao_bits:
        parts.append("Dao: " + " — ".join(dao_bits))

    main_t = build.get("main")
    if isinstance(main_t, dict) and main_t.get("tech"):
        parts.append(f"Main Tech: `{main_t['tech']}` (L{main_t.get('layer', '?')})")
    elif isinstance(main_t, str) and main_t:
        parts.append(f"Main Tech: `{main_t}`")

    aux_list = build.get("aux") or []
    if aux_list:
        aux_s = ", ".join(
            f"`{a['tech']}`(L{a.get('layer', '?')})" if isinstance(a, dict) else f"`{a}`"
            for a in aux_list
        )
        parts.append(f"Aux: {aux_s}")

    named_gear = [
        g["named"]
        for g in (build.get("gear") or [])
        if isinstance(g, dict) and g.get("named")
    ]
    if named_gear:
        parts.append("Named Gear: " + ", ".join(f"`{g}`" for g in sorted(named_gear)))

    return " | ".join(parts)


def render_cast_by_sect(
    world_history: dict[str, Any],
    world_continent: dict[str, Any],
    realms_map: dict[str, dict[str, Any]],
    cast_life_events: dict[str, Any],
    portraits_data: dict[str, Any],
) -> tuple[str, dict[str, int]]:
    """Compile ``04_cast_by_sect.md`` covering living, timed-arrival, historical cast, and beasts."""
    start_year = int(world_history.get("start_year", 1200))
    people = world_history.get("people") or []
    sects = world_history.get("sects") or []
    cast_builds = world_history.get("cast_builds") or {}
    ties = world_history.get("ties") or []
    beasts = world_history.get("beasts") or []
    featured_set = set(cast_life_events.get("featured_cast") or [])
    timed_arrivals = cast_life_events.get("timed_arrivals") or []
    portrait_cast_set = set(portraits_data.get("cast") or [])

    places_by_id = {p["id"]: p for p in (world_continent.get("places") or []) if "id" in p}
    sects_by_key = {s["key"]: s for s in sects if "key" in s}
    people_by_key = {p["key"]: p for p in people if "key" in p}

    # Build bidirectional tie index
    ties_by_person: dict[str, list[tuple[str, str, Any]]] = defaultdict(list)
    for t in ties:
        a, b = str(t.get("a", "")), str(t.get("b", ""))
        kind = str(t.get("kind", "tie"))
        strength = t.get("s")
        if a and b:
            ties_by_person[a].append((b, kind, strength))
            ties_by_person[b].append((a, kind, strength))

    def place_label(pid: Any) -> str:
        if pid is None or pid == "":
            return "Unknown"
        rec = places_by_id.get(pid)
        if not rec:
            return f"Place #{pid}"
        return f"{clean_inline(rec.get('name'))} (#{pid})"

    def person_ref(pkey: str) -> str:
        rec = people_by_key.get(pkey)
        if not rec:
            return f"`{pkey}`"
        s_tag = f", {rec['sect']}" if rec.get("sect") else ""
        return f"{clean_inline(rec.get('name'))} (`{pkey}`{s_tag})"

    def render_person_entry(person: dict[str, Any]) -> list[str]:
        pkey = str(person.get("key", ""))
        name = clean_inline(person.get("name") or pkey)
        han = clean_inline(person.get("name_han"))
        gloss = clean_inline(person.get("gloss"))
        alive = bool(person.get("alive", True))
        realm = person.get("realm") if alive else (person.get("peak_realm") or person.get("realm"))
        stage = person.get("stage")
        realm_str = _format_realm_info(realm, stage, realms_map)
        age_str, phase_str = _compute_aging_phase(
            person.get("born"), person.get("died"), alive, realm, start_year, realms_map
        )

        # Check multi-phase portrait variants installed
        p_variants: list[str] = []
        if f"{pkey}__p1" in portrait_cast_set:
            p_variants.append("p1")
        if f"{pkey}__p2" in portrait_cast_set:
            p_variants.append("p2")
        portrait_note = f" | Multi-phase portraits: {', '.join(p_variants)}" if p_variants else ""

        tags: list[str] = []
        if pkey in featured_set:
            tags.append("FEATURED")
        if person.get("tier"):
            tags.append(f"Tier {person['tier']}")
        if person.get("rank"):
            tags.append(f"Rank: {clean_inline(person['rank'])}")

        title = f"#### {name}"
        if han:
            title += f" ({han})"
        title += f" [`{pkey}`]"
        if tags:
            title += " — " + ", ".join(tags)

        block = [title]
        meta_bits = [
            f"**Realm:** {realm_str}",
            f"**Gender:** {clean_inline(person.get('sex') or '?')}",
            f"**Age:** {age_str}",
            f"**Aging Phase:** {phase_str}{portrait_note}",
        ]
        block.append("- " + " | ".join(meta_bits))

        loc_bits: list[str] = []
        if person.get("home") is not None:
            loc_bits.append(f"**Home:** {place_label(person['home'])}")
        if person.get("birthplace") is not None:
            loc_bits.append(f"**Birthplace:** {place_label(person['birthplace'])}")
        if gloss:
            loc_bits.append(f"**Name Gloss:** {gloss}")
        if loc_bits:
            block.append("- " + " | ".join(loc_bits))

        if person.get("role"):
            block.append(f"- **Role:** {clean_inline(person['role'])}")
        if not alive and person.get("cause"):
            block.append(f"- **Cause of Death:** {clean_inline(person['cause'])}")

        build_str = _format_build_summary(cast_builds.get(pkey))
        if build_str:
            block.append(f"- **Talent & Build:** {build_str}")

        traits_str = _format_traits_summary(person.get("traits"))
        if traits_str:
            block.append(f"- **Traits:** {traits_str}")

        if person.get("appearance"):
            block.append(f"- **Appearance:** {clean_inline(person['appearance'])}")
        if person.get("wants"):
            block.append(f"- **Wants / Ambition:** {clean_inline(person['wants'])}")
        if person.get("secret"):
            block.append(f"- **Secret:** {clean_inline(person['secret'])}")

        tie_bits: list[str] = []
        if person.get("master"):
            tie_bits.append(f"Master: {person_ref(str(person['master']))}")
        if person.get("vassal_of"):
            tie_bits.append(f"Vassal of: {person_ref(str(person['vassal_of']))}")
        if person.get("served_under"):
            tie_bits.append(f"Served under: {person_ref(str(person['served_under']))}")
        if person.get("beasts"):
            tie_bits.append("Beasts: " + ", ".join(f"`{b}`" for b in person["beasts"]))
        person_ties = sorted(
            ties_by_person.get(pkey, []),
            key=lambda x: (-(x[2] if isinstance(x[2], (int, float)) else 0), x[1], x[0]),
        )
        for other_key, t_kind, t_strength in person_ties:
            s_str = f"({t_strength})" if t_strength is not None else ""
            tie_bits.append(f"{t_kind}{s_str}: {person_ref(other_key)}")
        if tie_bits:
            block.append("- **Key Ties:** " + "; ".join(tie_bits))

        block.append("")
        return block

    living = [p for p in people if p.get("alive", True)]
    historical = [p for p in people if not p.get("alive", True)]

    living_by_sect: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for p in living:
        living_by_sect[str(p.get("sect") or "__unaffiliated__")].append(p)

    # Order sects: Great Sects first, Minor Sects next, Unaffiliated last
    sect_order = (
        sorted([s["key"] for s in sects if s.get("kind") == "great"])
        + sorted([s["key"] for s in sects if s.get("kind") != "great"])
    )
    extra_sect_keys = sorted(
        k for k in living_by_sect.keys() if k not in set(sect_order) and k != "__unaffiliated__"
    )
    ordered_sect_keys = sect_order + extra_sect_keys + (
        ["__unaffiliated__"] if "__unaffiliated__" in living_by_sect else []
    )

    def living_sort_key(p: dict[str, Any]) -> tuple[int, int, int, str]:
        return (
            -REALM_ORDER.get(str(p.get("realm") or ""), -1),
            -(int(p["stage"]) if isinstance(p.get("stage"), int) else -1),
            TIER_SORT_ORDER.get(str(p.get("tier") or ""), 99),
            str(p.get("key") or ""),
        )

    lines: list[str] = [
        f"# Authored Cast Roster by Sect & Realm (Start Year {start_year})",
        "",
        f"Complete character canon from `world_history.json` and `cast_life_events.json`: "
        f"**{len(living)} living authored cultivators** (Year {start_year}), "
        f"**{len(timed_arrivals)} mid-campaign generational arrivals** (Years 1214–1295), "
        f"**{len(historical)} historical/deceased figures**, and **{len(beasts)} authored spirit beasts**.",
        "",
        "## Part 1: Living Cast by Sect (Year 1200)",
        "",
    ]

    for skey in ordered_sect_keys:
        roster = sorted(living_by_sect.get(skey, []), key=living_sort_key)
        if not roster:
            continue
        if skey == "__unaffiliated__":
            sect_title = "Unaffiliated / Rogue Cultivators"
        else:
            srec = sects_by_key.get(skey, {})
            sname = clean_inline(srec.get("name") or skey)
            shan = clean_inline(srec.get("name_han"))
            skind = clean_inline(srec.get("kind") or "sect")
            sect_title = f"{sname} ({shan}) [`{skey}`, {skind}]" if shan else f"{sname} [`{skey}`]"

        realm_counts = Counter(str(p.get("realm") or "unknown") for p in roster)
        rc_str = ", ".join(
            f"{REALM_EN_NAMES.get(r, r)}: {realm_counts[r]}"
            for r in sorted(realm_counts.keys(), key=lambda x: -REALM_ORDER.get(x, -1))
        )
        lines.extend([
            f"### {sect_title} — {len(roster)} Living",
            "",
            f"> Realm breakdown: {rc_str}",
            "",
        ])
        for person in roster:
            lines.extend(render_person_entry(person))

    if timed_arrivals:
        lines.extend([
            f"## Part 2: Mid-Campaign Generational Arrivals ({len(timed_arrivals)})",
            "",
            "New-generation cultivators spawned dynamically during play by `CastLifeEngine` (`cast_life_events.json`).",
            "",
        ])
        for arr in sorted(
            timed_arrivals,
            key=lambda a: (
                int((a.get("trigger") or {}).get("year") or (a.get("trigger") or {}).get("min_year") or 9999),
                str(a.get("cast_key", "")),
            ),
        ):
            ckey = str(arr.get("cast_key", ""))
            name = clean_inline(arr.get("name") or ckey)
            sect_k = clean_inline(arr.get("sect") or "unaffiliated")
            realm_s = _format_realm_info(arr.get("realm"), arr.get("stage"), realms_map)
            trig = arr.get("trigger") or {}
            trig_str = ", ".join(f"{k}={trig[k]}" for k in sorted(trig.keys()))
            tp = arr.get("thien_phu") or {}
            tp_str = ", ".join(f"{k}={tp[k]}" for k in sorted(tp.keys()))
            pers = ", ".join(clean_inline(x) for x in (arr.get("personality") or []))
            lines.append(f"### {name} [`{ckey}`] — {sect_k}")
            lines.append(
                f"- **Realm:** {realm_s} | **Gender:** {clean_inline(arr.get('gender'))} | "
                f"**Romanceable:** {bool(arr.get('romanceable'))} | **Rank:** {clean_inline(arr.get('rank'))} | "
                f"**Home:** {place_label(arr.get('home'))}"
            )
            lines.append(f"- **Arrival Trigger:** {trig_str or '—'}")
            lines.append(
                f"- **Talent & Dao:** Thiên Phú({tp_str}) | Personality: {pers or '—'} | "
                f"Dao: `{clean_inline(arr.get('canonical_dao'))}` — {clean_inline(arr.get('dao_facet'))}"
            )
            lines.append(f"- **Bio:** {_format_bi_text(arr.get('bio_vi', ''), arr.get('bio_en', ''))}")
            lines.append(
                f"- **Arrival Headline:** {_format_bi_text(arr.get('headline_vi', ''), arr.get('headline_en', ''))}"
            )
            if arr.get("text_vi") or arr.get("text_en"):
                lines.append(
                    f"- **Arrival Chronicle:** {_format_bi_text(arr.get('text_vi', ''), arr.get('text_en', ''))}"
                )
            if arr.get("ties_add"):
                t_str = "; ".join(
                    f"{t.get('kind')}({t.get('delta', t.get('s', ''))}) with `{t.get('b') or t.get('target') or t.get('a')}`"
                    for t in arr["ties_add"]
                    if isinstance(t, dict)
                )
                lines.append(f"- **Initial Ties:** {t_str}")
            if arr.get("set_world_flags"):
                lines.append("- **Sets World Flags:** " + ", ".join(f"`{f}`" for f in arr["set_world_flags"]))
            lines.append("")

    if historical:
        lines.extend([
            f"## Part 3: Historical & Deceased Figures ({len(historical)})",
            "",
        ])
        hist_by_sect: dict[str, list[dict[str, Any]]] = defaultdict(list)
        for p in historical:
            hist_by_sect[str(p.get("sect") or "__unaffiliated__")].append(p)
        for skey in sorted(hist_by_sect.keys(), key=lambda k: (k == "__unaffiliated__", k)):
            if skey == "__unaffiliated__":
                stitle = "Unaffiliated / Historical Wanderers"
            else:
                srec = sects_by_key.get(skey, {})
                stitle = f"{clean_inline(srec.get('name') or skey)} (`{skey}`)"
            group = sorted(
                hist_by_sect[skey],
                key=lambda p: (int(p.get("born") or 0), int(p.get("died") or 0), str(p.get("key") or "")),
            )
            lines.extend([f"### {stitle} — {len(group)} Historical", ""])
            for person in group:
                lines.extend(render_person_entry(person))

    if beasts:
        lines.extend([f"## Part 4: Authored Spirit Beasts ({len(beasts)})", ""])
        for b in sorted(beasts, key=lambda x: str(x.get("key", ""))):
            bkey = str(b.get("key", ""))
            bname = clean_inline(b.get("name_hv") or b.get("name") or bkey)
            bhan = clean_inline(b.get("name_han"))
            bgloss = clean_inline(b.get("gloss"))
            realm_s = _format_realm_info(b.get("realm"), b.get("stage"), realms_map)
            owner = person_ref(str(b["owner_id"])) if b.get("owner_id") else "Wild / Unbonded"
            lines.append(f"### {bname} ({bhan}) — {bgloss} [`{bkey}`]")
            lines.append(
                f"- **Species:** {clean_inline(b.get('species'))} | **Realm:** {realm_s} | "
                f"**Gender:** {clean_inline(b.get('sex'))} | **Born:** Y{b.get('born', '?')} | "
                f"**Alive:** {bool(b.get('alive', True))}"
            )
            lines.append(
                f"- **Owner:** {owner} (loyalty: {b.get('loyalty', '?')}) | "
                f"**Home:** {place_label(b.get('home'))} | **Tags:** {', '.join(b.get('tags') or [])}"
            )
            if b.get("appearance"):
                lines.append(f"- **Appearance:** {clean_inline(b['appearance'])}")
            if b.get("lore") or b.get("bio"):
                lines.append(f"- **Lore:** {clean_inline(b.get('lore') or b.get('bio'))}")
            lines.append("")

    return "\n".join(lines), {
        "living_cast": len(living),
        "timed_arrivals": len(timed_arrivals),
        "historical_cast": len(historical),
        "spirit_beasts": len(beasts),
        "ties": len(ties),
    }


def _summarize_mutations(mut: Any) -> str:
    """Format a scripted event branch's ``mutations`` dict into a concise summary."""
    if not isinstance(mut, dict) or not mut:
        return ""
    parts: list[str] = []
    if mut.get("realm"):
        st = f" stage {mut['stage']}" if mut.get("stage") is not None else ""
        parts.append(f"realm->{mut['realm']}{st}")
    if mut.get("rank"):
        parts.append(f"rank->{mut['rank']}")
    if mut.get("sect"):
        parts.append(f"sect->{mut['sect']}")
    if mut.get("home") is not None:
        parts.append(f"home->#{mut['home']}")
    if mut.get("alive") is False:
        parts.append("DIES")
    if mut.get("add_tech"):
        at = mut["add_tech"]
        if isinstance(at, dict):
            parts.append(f"+tech `{at.get('tech')}`(L{at.get('layer', '?')})")
        else:
            parts.append(f"+tech {clean_inline(at)}")
    if mut.get("grant_traits"):
        parts.append("+traits[" + ", ".join(str(x) for x in mut["grant_traits"]) + "]")
    if mut.get("remove_traits"):
        parts.append("-traits[" + ", ".join(str(x) for x in mut["remove_traits"]) + "]")
    if mut.get("grant_gear"):
        gg = mut["grant_gear"]
        if isinstance(gg, dict):
            gname = clean_inline(gg.get("name_en") or gg.get("name_vi") or gg.get("base"))
            parts.append(f"+gear {gname}")
        elif isinstance(gg, list):
            parts.append(f"+gear({len(gg)})")
    if mut.get("ties_add"):
        parts.append(f"+ties({len(mut['ties_add'])})")
    if mut.get("set_world_flags"):
        parts.append("set_flags[" + ", ".join(f"`{f}`" for f in mut["set_world_flags"]) + "]")
    if mut.get("clear_world_flags"):
        parts.append("clear_flags[" + ", ".join(f"`{f}`" for f in mut["clear_world_flags"]) + "]")
    return "; ".join(parts)


def render_chronicles_and_world_events(
    world_history: dict[str, Any],
    world_continent: dict[str, Any],
    world_scripted_events: dict[str, Any],
    cast_life_events: dict[str, Any],
) -> tuple[str, dict[str, int]]:
    """Compile ``05_chronicles_and_world_events.md`` from history, scripted events, and cast life events."""
    territory = world_history.get("territory") or {}
    eras = territory.get("eras") or []
    other_events = territory.get("other_events") or []
    chronicles = sorted(
        world_history.get("events") or [],
        key=lambda e: (int(e.get("year") or 0), str(e.get("id") or "")),
    )
    scripted = sorted(
        world_scripted_events.get("events") or [],
        key=lambda e: (int(e.get("year") or 0), int(e.get("season") or 0), str(e.get("id") or "")),
    )
    courtships = sorted(
        cast_life_events.get("courtship_arcs") or [],
        key=lambda c: str(c.get("id") or ""),
    )
    scenarios = sorted(
        cast_life_events.get("scenarios") or [],
        key=lambda s: (str(s.get("category") or ""), int(s.get("year_min") or 0), str(s.get("id") or "")),
    )
    timed_arrivals = cast_life_events.get("timed_arrivals") or []

    places_by_id = {p["id"]: p for p in (world_continent.get("places") or []) if "id" in p}
    people_by_key = {p["key"]: p for p in (world_history.get("people") or []) if "key" in p}

    def p_name(key: str) -> str:
        rec = people_by_key.get(key)
        return f"{clean_inline(rec.get('name'))} (`{key}`)" if rec else f"`{key}`"

    def place_name(pid: Any) -> str:
        if pid is None:
            return ""
        rec = places_by_id.get(pid)
        return f"{clean_inline(rec.get('name'))} (#{pid})" if rec else f"#{pid}"

    lines: list[str] = [
        "# Chronicles, Living-World Scripted Events & Cast Life Arcs",
        "",
        f"Covers **{len(chronicles)} pre-1200 chronicles**, **{len(scripted)} post-1200 scripted world events**, "
        f"**{len(courtships)} courtship arcs**, **{len(scenarios)} cast-life dynamic scenarios**, "
        f"and **{len(timed_arrivals)} generational arrivals**.",
        "",
    ]

    # Section 1: Eras & Pre-1200 Chronicles
    lines.extend(["## Part 1: Historical Eras & Pre-1200 Chronicles (Years 0–1200)", ""])
    if eras:
        lines.append("### The Six Historical Eras")
        lines.append("")
        for era in eras:
            lines.append(
                f"- **Years {era.get('from')}–{era.get('to')} — {clean_inline(era.get('name'))} "
                f"({clean_inline(era.get('name_hv'))} / {clean_inline(era.get('name_han'))}):** "
                f"{clean_inline(era.get('gist'))}"
            )
        lines.append("")

    if other_events:
        lines.append("### Major Natural & Continental Turning Points")
        lines.append("")
        for oe in sorted(other_events, key=lambda x: (int(x.get("year") or 0), str(x.get("key") or ""))):
            lines.append(f"- **Year {oe.get('year')}** [`{clean_inline(oe.get('key'))}`]: {clean_inline(oe.get('text'))}")
        lines.append("")

    # Group chronicles by era for clean navigation and auto-splitting
    def era_for_year(yr: int) -> str:
        for era in eras:
            if int(era.get("from", -9999)) <= yr <= int(era.get("to", 9999)):
                return f"Years {era['from']}–{era['to']}: {clean_inline(era.get('name'))} ({clean_inline(era.get('name_hv'))})"
        return "Year 1200 & Undated"

    chron_by_era: dict[str, list[dict[str, Any]]] = defaultdict(list)
    era_order: list[str] = []
    for ev in chronicles:
        label = era_for_year(int(ev.get("year") or 0))
        if label not in chron_by_era:
            era_order.append(label)
        chron_by_era[label].append(ev)

    for era_label in era_order:
        ev_list = chron_by_era[era_label]
        lines.extend([f"### Chronicles — {era_label} ({len(ev_list)} entries)", ""])
        for ev in ev_list:
            eid = clean_inline(ev.get("id"))
            yr = ev.get("year", "?")
            tier = clean_inline(ev.get("tier") or "annal")
            kind = clean_inline(ev.get("kind") or "event")
            meta_bits = [f"`{eid}`", f"Y{yr}", f"{tier}/{kind}"]
            if ev.get("sects"):
                meta_bits.append("sects: " + ", ".join(f"`{s}`" for s in ev["sects"]))
            if ev.get("people"):
                meta_bits.append("people: " + ", ".join(f"`{p}`" for p in ev["people"]))
            if ev.get("place") is not None:
                meta_bits.append("place: " + place_name(ev["place"]))
            if ev.get("famous"):
                meta_bits.append("site: " + clean_inline(ev["famous"]))
            text_bi = _format_bi_text(ev.get("text_vi", ""), ev.get("text_en", ""))
            lines.append(f"- **[{' | '.join(meta_bits)}]** {text_bi}")
        lines.append("")

    # Section 2: Post-1200 Scripted World Events
    lines.extend([
        f"## Part 2: Living-World Scripted Events ({len(scripted)} Events, Post-1200)",
        "",
        "Deterministic multi-branch world milestones from `world_scripted_events.json`.",
        "",
    ])
    for ev in scripted:
        eid = clean_inline(ev.get("id"))
        yr = ev.get("year", "?")
        season = SEASON_LABELS.get(int(ev.get("season", 0)), str(ev.get("season", "?")))
        ckey = clean_inline(ev.get("cast_key"))
        req_alive = ", ".join(f"`{k}`" for k in (ev.get("requires_alive") or []))
        lines.append(f"### Y{yr} {season} — `{eid}` (Focus: {p_name(ckey) if ckey else 'World'})")
        if req_alive:
            lines.append(f"- **Requires Alive:** {req_alive}")
        for br in ev.get("branches") or []:
            bid = clean_inline(br.get("branch_id") or "default")
            req_f = [f"`{f}`" for f in (br.get("requires_flags") or [])]
            forb_f = [f"!`{f}`" for f in (br.get("forbidden_flags") or [])]
            flag_str = ", ".join(req_f + forb_f) or "unconditional/default"
            hl = _format_bi_text(br.get("headline_vi", ""), br.get("headline_en", ""))
            mut_str = _summarize_mutations(br.get("mutations"))
            lines.append(f"- **Branch `{bid}`** *(flags: {flag_str})* — {hl}")
            if mut_str:
                lines.append(f"  - *Mutations:* {mut_str}")
            chron = br.get("chronicle")
            if isinstance(chron, dict):
                c_text = _format_bi_text(chron.get("text_vi", ""), chron.get("text_en", ""))
                if c_text:
                    lines.append(f"  - *Chronicle (`{clean_inline(chron.get('id'))}`):* {c_text}")
        lines.append("")

    # Section 3: Cast Life Events (Courtship Arcs, Scenarios, Arrivals summary)
    lines.extend([
        "## Part 3: Cast Life Events (`cast_life_events.json`)",
        "",
        f"Max scenarios/season: {cast_life_events.get('max_scenarios_per_season', '?')} | "
        f"Max courtships/season: {cast_life_events.get('max_courtships_per_season', '?')} | "
        f"Featured cast count: {len(cast_life_events.get('featured_cast') or [])}",
        "",
    ])

    if courtships:
        lines.extend([f"### Courtship Arcs ({len(courtships)})", ""])
        for arc in courtships:
            aid = clean_inline(arc.get("id"))
            title_bi = _format_bi_text(arc.get("title_vi", ""), arc.get("title_en", ""))
            lines.append(f"#### `{aid}` — {title_bi}")
            lines.append(
                f"- **Pair:** {p_name(str(arc.get('actor_a', '')))} (`{arc.get('sect_a', '')}`) ↔ "
                f"{p_name(str(arc.get('actor_b', '')))} (`{arc.get('sect_b', '')}`) | "
                f"**Type:** {clean_inline(arc.get('pairing_type'))}"
            )
            if arc.get("protected_romance_flags"):
                lines.append(
                    "- **Player-Claimed Protection Flags:** "
                    + ", ".join(f"`{f}`" for f in arc["protected_romance_flags"])
                )
            for st in arc.get("stages") or []:
                s_title = _format_bi_text(st.get("name_vi", ""), st.get("name_en", ""))
                req = ", ".join(f"`{f}`" for f in (st.get("requires_flags") or [])) or "none"
                lines.append(
                    f"- **Stage {st.get('stage')}** (min Y{st.get('min_year', '?')}, req: {req}): {s_title}"
                )
                for br in st.get("branches") or []:
                    b_hl = _format_bi_text(br.get("headline_vi", ""), br.get("headline_en", ""))
                    b_txt = _format_bi_text(br.get("text_vi", ""), br.get("text_en", ""))
                    set_f = ", ".join(f"`{f}`" for f in (br.get("set_world_flags") or []))
                    f_note = f" [sets: {set_f}]" if set_f else ""
                    lines.append(f"  - Branch `{clean_inline(br.get('branch_id'))}`{f_note}: {b_hl} — {b_txt}")
            lines.append("")

    if scenarios:
        lines.extend([f"### Dynamic Cast-Life Scenarios ({len(scenarios)})", ""])
        by_cat: dict[str, list[dict[str, Any]]] = defaultdict(list)
        for sc in scenarios:
            by_cat[str(sc.get("category") or "other")].append(sc)
        for cat in sorted(by_cat.keys()):
            lines.extend([f"#### Category: `{cat}` ({len(by_cat[cat])})", ""])
            for sc in by_cat[cat]:
                sid = clean_inline(sc.get("id"))
                yr_range = f"Y{sc.get('year_min', '?')}–{sc.get('year_max', '?')}"
                regs = ", ".join(f"R{r}" for r in (sc.get("regions") or [])) or "any"
                req_f = [f"`{f}`" for f in (sc.get("requires_flags") or [])]
                forb_f = [f"!`{f}`" for f in (sc.get("forbidden_flags") or [])]
                cond_bits = [yr_range, f"regions: {regs}", f"max_fires={sc.get('max_fires', '?')}"]
                if sc.get("requires_sect_war"):
                    cond_bits.append("requires_sect_war")
                if sc.get("requires_market_shock"):
                    cond_bits.append("requires_market_shock")
                if req_f or forb_f:
                    cond_bits.append("flags: " + ", ".join(req_f + forb_f))
                actor_slots = "; ".join(
                    f"slot `{a.get('slot')}`: {', '.join(a.get('cast_keys') or [])}"
                    for a in (sc.get("actors") or [])
                    if isinstance(a, dict)
                )
                lines.append(f"- **`{sid}`** ({' | '.join(cond_bits)})")
                if actor_slots:
                    lines.append(f"  - *Actor Pools:* {actor_slots}")
                for out in sc.get("outcomes") or []:
                    oid = clean_inline(out.get("id"))
                    w = out.get("weight", "?")
                    hl = _format_bi_text(out.get("headline_vi", ""), out.get("headline_en", ""))
                    txt = _format_bi_text(out.get("text_vi", ""), out.get("text_en", ""))
                    sf = ", ".join(f"`{f}`" for f in (out.get("set_world_flags") or []))
                    sf_note = f" [sets: {sf}]" if sf else ""
                    lines.append(f"  - Outcome `{oid}` (w={w}){sf_note}: {hl} — {txt}")
            lines.append("")

    if timed_arrivals:
        lines.extend([
            f"### Timed Generational Arrivals Index ({len(timed_arrivals)})",
            "",
            "Full character bios and talent tables are in `04_cast_by_sect.md` (Part 2).",
            "",
        ])
        for arr in sorted(
            timed_arrivals,
            key=lambda a: (
                int((a.get("trigger") or {}).get("year") or (a.get("trigger") or {}).get("min_year") or 9999),
                str(a.get("cast_key", "")),
            ),
        ):
            trig = arr.get("trigger") or {}
            trig_s = ", ".join(f"{k}={trig[k]}" for k in sorted(trig.keys()))
            hl = _format_bi_text(arr.get("headline_vi", ""), arr.get("headline_en", ""))
            lines.append(
                f"- **`{arr.get('cast_key')}`** ({clean_inline(arr.get('name'))}, sect `{arr.get('sect')}`, "
                f"trigger: {trig_s}): {hl}"
            )
        lines.append("")

    return "\n".join(lines), {
        "chronicles_pre1200": len(chronicles),
        "scripted_world_events": len(scripted),
        "courtship_arcs": len(courtships),
        "cast_life_scenarios": len(scenarios),
    }


def _summarize_choice(choice: dict[str, Any], l10n_choice: dict[str, Any] | None) -> str:
    """Format a single event choice with VI/EN label, badge, check, and flags."""
    vi_lbl = clean_inline(choice.get("label"))
    en_lbl = clean_inline((l10n_choice or {}).get("label"))
    lbl = _format_bi_text(vi_lbl, en_lbl)
    bits: list[str] = []
    if choice.get("trait_badge"):
        bits.append(f"badge:`{choice['trait_badge']}`")
    check = choice.get("check")
    if isinstance(check, dict) and check.get("type") and check.get("type") != "none":
        stat = check.get("stat") or check.get("skill") or check.get("kind") or ""
        diff = check.get("difficulty")
        bits.append(f"check:{check['type']}({stat}{f'/{diff}' if diff is not None else ''})")
    r_flags: set[str] = set()
    w_flags: set[str] = set()
    _collect_flags_from_node(choice.get("show_conditions"), r_flags, w_flags)
    for branch_k in ("always", "success", "failure", "effects"):
        _collect_flags_from_node(choice.get(branch_k), r_flags, w_flags)
    if r_flags:
        bits.append("req:" + ",".join(sorted(r_flags)))
    if w_flags:
        bits.append("sets:" + ",".join(sorted(w_flags)))
    meta = f" *[{'; '.join(bits)}]*" if bits else ""
    return f"{lbl}{meta}"


def render_stories_hooks_and_quests(
    repo_root: Path,
    events_stories: dict[str, Any],
    events_hooks: dict[str, Any],
    quest_templates: dict[str, Any],
) -> tuple[str, dict[str, int]]:
    """Compile ``06_stories_hooks_and_quests.md`` with VI/EN titles, stages, flags, and summaries."""
    es_en = load_l10n_records(repo_root, "en", "events_stories.json")
    es_vi = load_l10n_records(repo_root, "vi", "events_stories.json")
    eh_en = load_l10n_records(repo_root, "en", "events_hooks.json")
    eh_vi = load_l10n_records(repo_root, "vi", "events_hooks.json")
    qt_en = load_l10n_records(repo_root, "en", "quest_templates.json")
    qt_vi = load_l10n_records(repo_root, "vi", "quest_templates.json")

    stories = sorted(events_stories.get("stories") or [], key=lambda s: str(s.get("id") or ""))
    story_events = events_stories.get("events") or []
    events_by_id = {e["id"]: e for e in story_events if "id" in e}

    hook_defs = events_hooks.get("hooks") or {}
    hook_templates = events_hooks.get("templates") or []
    quests = quest_templates.get("templates") or []

    lines: list[str] = [
        "# Story Arcs, Event Hooks & Quest Templates",
        "",
        f"Authored narrative engine library covering **{len(stories)} multi-stage story arcs** "
        f"(backed by **{len(story_events)} story events**), **{len(hook_templates)} hook/pulse event templates** "
        f"across **{len(hook_defs)} hook triggers**, and **{len(quests)} quest templates**.",
        "",
        f"## Part 1: Story Arcs ({len(stories)} Stories)",
        "",
    ]

    referenced_event_ids: set[str] = set()
    for st in stories:
        sid = str(st.get("id", ""))
        rec_en = es_en.get(sid, {})
        rec_vi = es_vi.get(sid, {})
        title_bi = _format_bi_text(rec_vi.get("name") or st.get("name", ""), rec_en.get("name", ""))

        r_flags: set[str] = set()
        w_flags: set[str] = set()
        _collect_flags_from_node(st, r_flags, w_flags)
        for stage in st.get("stages") or []:
            ev = events_by_id.get(str(stage.get("event_id", "")))
            if ev:
                _collect_flags_from_node(ev, r_flags, w_flags)

        start = st.get("start") or {}
        start_desc = f"mode={start.get('mode', '?')}"
        if start.get("hook"):
            start_desc += f", hook={start['hook']}"
        start_cond = _summarize_condition(start.get("conditions"))
        if start_cond:
            start_desc += f", cond={start_cond}"

        scopes = st.get("scopes") or {}
        scope_parts = []
        for k, v in sorted(scopes.items()):
            if isinstance(v, dict):
                s_val = v.get("key") or v.get("cast_key") or v.get("sect") or ""
                s_mode = v.get("mode") or ""
                scope_parts.append(f"{k}={s_mode}:{s_val}" if s_val else f"{k}={s_mode}")
            else:
                scope_parts.append(f"{k}={v}")

        lines.append(f"### `{sid}` — {title_bi}")
        lines.append(
            f"- **Start:** {start_desc} | **Once/World:** {bool(st.get('once_per_world'))} | "
            f"**Priority:** {bool(st.get('priority'))} | **Timeout:** {st.get('timeout_seasons', '—')} seasons"
        )
        if scope_parts:
            lines.append("- **Scopes:** " + ", ".join(scope_parts))
        if st.get("variables"):
            var_str = ", ".join(f"`{k}`(init={v.get('init')})" if isinstance(v, dict) else f"`{k}`" for k, v in sorted(st["variables"].items()))
            lines.append(f"- **Variables:** {var_str}")
        if r_flags or w_flags:
            flag_bits: list[str] = []
            if r_flags:
                flag_bits.append("Reads: " + ", ".join(f"`{f}`" for f in sorted(r_flags)))
            if w_flags:
                flag_bits.append("Writes: " + ", ".join(f"`{f}`" for f in sorted(w_flags)))
            lines.append("- **Flags:** " + " | ".join(flag_bits))

        log_done = _format_bi_text(rec_vi.get("log_done") or st.get("log_done", ""), rec_en.get("log_done", ""))
        if log_done:
            lines.append(f"- **Completion Log:** {log_done}")
        log_fail = _format_bi_text(rec_vi.get("log_failed") or st.get("log_failed", ""), rec_en.get("log_failed", ""))
        if log_fail:
            lines.append(f"- **Failure Log:** {log_fail}")

        stages = st.get("stages") or []
        if stages:
            lines.append(f"- **Stages ({len(stages)}):**")
            for idx, stage in enumerate(stages, start=1):
                st_id = clean_inline(stage.get("id"))
                ev_id = str(stage.get("event_id") or "")
                referenced_event_ids.add(ev_id)
                st_cond = _summarize_condition(stage.get("conditions"))
                end_tag = f" -> END:{stage['end']}" if stage.get("end") else ""
                ev = events_by_id.get(ev_id)
                if ev:
                    ev_en = es_en.get(ev_id, {})
                    ev_vi = es_vi.get(ev_id, {})
                    ev_title = _format_bi_text(ev_vi.get("title") or ev.get("title", ""), ev_en.get("title", ""))
                    ev_text = _format_bi_text(ev_vi.get("text") or ev.get("text", ""), ev_en.get("text", ""))
                    cond_note = f" *(if {st_cond})*" if st_cond else ""
                    lines.append(f"  {idx}. **`{st_id}`** (`{ev_id}`{end_tag}){cond_note}: {ev_title}")
                    if ev_text:
                        lines.append(f"     - {ev_text}")
                    en_choices = ev_en.get("choices") if isinstance(ev_en.get("choices"), list) else []
                    for c_idx, ch in enumerate(ev.get("choices") or []):
                        l10n_ch = en_choices[c_idx] if c_idx < len(en_choices) and isinstance(en_choices[c_idx], dict) else None
                        lines.append(f"     - Choice {c_idx + 1}: {_summarize_choice(ch, l10n_ch)}")
                else:
                    lines.append(f"  {idx}. **`{st_id}`** (`{ev_id}`{end_tag})")
        lines.append("")

    unreferenced = sorted(
        [e for e in story_events if str(e.get("id", "")) not in referenced_event_ids],
        key=lambda e: str(e.get("id", "")),
    )
    if unreferenced:
        lines.extend([f"### Standalone / Branch Story Events ({len(unreferenced)})", ""])
        for ev in unreferenced:
            ev_id = str(ev.get("id", ""))
            ev_en = es_en.get(ev_id, {})
            ev_vi = es_vi.get(ev_id, {})
            ev_title = _format_bi_text(ev_vi.get("title") or ev.get("title", ""), ev_en.get("title", ""))
            ev_text = _format_bi_text(ev_vi.get("text") or ev.get("text", ""), ev_en.get("text", ""))
            lines.append(f"- **`{ev_id}`** (story: `{clean_inline(ev.get('story_id'))}`) — {ev_title}: {ev_text}")
        lines.append("")

    # Part 2: Event Hooks & Pulse Templates
    lines.extend([
        f"## Part 2: Event Hooks & Pulse Templates ({len(hook_templates)} Templates)",
        "",
    ])
    if hook_defs:
        lines.extend([
            "### Hook Trigger Probabilities",
            "",
            "| Hook | Config |",
            "|---|---|",
        ])
        for hk in sorted(hook_defs.keys()):
            cfg = hook_defs[hk]
            cfg_s = ", ".join(f"{k}={cfg[k]}" for k in sorted(cfg.keys())) if isinstance(cfg, dict) else str(cfg)
            lines.append(f"| `{hk}` | {md_escape_cell(cfg_s)} |")
        lines.append("")

    hooks_by_group: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for tpl in hook_templates:
        grp = str(tpl.get("hook") or tpl.get("kind") or "other")
        hooks_by_group[grp].append(tpl)

    for grp in sorted(hooks_by_group.keys()):
        group_list = sorted(hooks_by_group[grp], key=lambda t: str(t.get("id") or ""))
        lines.extend([f"### Hook Group: `{grp}` ({len(group_list)} Templates)", ""])
        for tpl in group_list:
            tid = str(tpl.get("id", ""))
            rec_en = eh_en.get(tid, {})
            rec_vi = eh_vi.get(tid, {})
            title_bi = _format_bi_text(rec_vi.get("title") or tpl.get("title", ""), rec_en.get("title", ""))
            text_bi = _format_bi_text(rec_vi.get("text") or tpl.get("text", ""), rec_en.get("text", ""))
            cond_s = _summarize_condition(tpl.get("conditions"))
            r_flags: set[str] = set()
            w_flags: set[str] = set()
            _collect_flags_from_node(tpl, r_flags, w_flags)

            meta: list[str] = [f"kind=`{tpl.get('kind', '')}`", f"w={tpl.get('weight', '?')}"]
            if tpl.get("place_kinds"):
                meta.append("places=" + ",".join(str(x) for x in tpl["place_kinds"]))
            if tpl.get("once_per_life"):
                meta.append("once_per_life")
            if tpl.get("newsworthy"):
                meta.append("newsworthy")
            if tpl.get("secret_realm_name"):
                meta.append(f"secret_realm={clean_inline(tpl['secret_realm_name'])}")
            lines.append(f"- **`{tid}`** ({' | '.join(meta)}) — {title_bi}")
            if cond_s:
                lines.append(f"  - *Condition:* {cond_s}")
            if r_flags or w_flags:
                fb = []
                if r_flags:
                    fb.append("reads: " + ", ".join(f"`{f}`" for f in sorted(r_flags)))
                if w_flags:
                    fb.append("writes: " + ", ".join(f"`{f}`" for f in sorted(w_flags)))
                lines.append("  - *Flags:* " + " | ".join(fb))
            if text_bi:
                lines.append(f"  - *Text:* {text_bi}")
            en_choices = rec_en.get("choices") if isinstance(rec_en.get("choices"), list) else []
            for c_idx, ch in enumerate(tpl.get("choices") or []):
                l10n_ch = en_choices[c_idx] if c_idx < len(en_choices) and isinstance(en_choices[c_idx], dict) else None
                lines.append(f"  - Choice {c_idx + 1}: {_summarize_choice(ch, l10n_ch)}")
        lines.append("")

    # Part 3: Quest Templates
    lines.extend([
        f"## Part 3: Quest Templates ({len(quests)} Templates)",
        "",
    ])
    quests_by_tier: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for q in quests:
        quests_by_tier[str(q.get("tier") or "other")].append(q)

    for tier in sorted(quests_by_tier.keys(), key=lambda t: (QUEST_TIER_ORDER.get(t, 99), t)):
        q_list = sorted(quests_by_tier[tier], key=lambda q: str(q.get("id") or ""))
        lines.extend([f"### Tier: `{tier}` ({len(q_list)} Quests)", ""])
        for q in q_list:
            qid = str(q.get("id", ""))
            rec_en = qt_en.get(qid, {})
            rec_vi = qt_vi.get(qid, {})
            name_bi = _format_bi_text(rec_vi.get("name") or q.get("name", ""), rec_en.get("name", ""))
            stake_bi = _format_bi_text(rec_vi.get("stake_text") or q.get("stake_text", ""), rec_en.get("stake_text", ""))

            offer_vi_list = rec_vi.get("offer_text") or q.get("offer_text") or []
            offer_en_list = rec_en.get("offer_text") or []
            offer_vi = offer_vi_list[0] if isinstance(offer_vi_list, list) and offer_vi_list else str(offer_vi_list or "")
            offer_en = offer_en_list[0] if isinstance(offer_en_list, list) and offer_en_list else str(offer_en_list or "")
            offer_bi = _format_bi_text(offer_vi, offer_en)

            lines.append(f"#### `{qid}` — {name_bi}")
            lines.append(
                f"- **Offer Kinds:** {', '.join(q.get('offer_kinds') or [])} | "
                f"**Fact Kinds:** {', '.join(q.get('fact_kinds') or [])} | "
                f"**Place Kinds:** {', '.join(q.get('place_kinds') or [])} | "
                f"**Realms:** {q.get('realm_min', 0)}–{q.get('realm_max', 4)} | **Weight:** {q.get('weight', '?')}"
            )
            if stake_bi:
                lines.append(f"- **Stakes:** {stake_bi}")
            if offer_bi:
                lines.append(f"- **Offer Hook:** {offer_bi}")
            if q.get("rare_reward"):
                lines.append(f"- **Rare Reward:** `{clean_inline(json.dumps(q['rare_reward'], ensure_ascii=False, sort_keys=True))}`")

            en_stages = rec_en.get("stages") if isinstance(rec_en.get("stages"), list) else []
            vi_stages = rec_vi.get("stages") if isinstance(rec_vi.get("stages"), list) else []
            if q.get("stages"):
                stage_lines: list[str] = []
                for idx, st in enumerate(q["stages"], start=1):
                    st_vi = vi_stages[idx - 1] if idx - 1 < len(vi_stages) and isinstance(vi_stages[idx - 1], dict) else {}
                    st_en = en_stages[idx - 1] if idx - 1 < len(en_stages) and isinstance(en_stages[idx - 1], dict) else {}
                    st_title = _format_bi_text(st_vi.get("title") or st.get("title", ""), st_en.get("title", ""))
                    stage_lines.append(
                        f"  {idx}. `{clean_inline(st.get('kind'))}` (window={st.get('window', '?')}): {st_title}"
                    )
                lines.append("- **Stages:**")
                lines.extend(stage_lines)
            if q.get("outcomes"):
                out_s = "; ".join(
                    f"on `{o.get('on')}` -> {o.get('role')}.{o.get('effect')}({o.get('amount_share', o.get('amount', ''))})"
                    for o in q["outcomes"]
                    if isinstance(o, dict)
                )
                lines.append(f"- **Outcomes:** {out_s}")
            lines.append("")

    return "\n".join(lines), {
        "stories": len(stories),
        "story_events": len(story_events),
        "hook_templates": len(hook_templates),
        "quest_templates": len(quests),
    }


def build_lore_bundle(
    repo_root: Path,
    out_root: Path,
    max_words: int,
) -> list[ExportedFile]:
    """Compile live canon data into ``02-world-lore-canon/``."""
    bundle_dir = out_root / "02-world-lore-canon"
    prepare_bundle_dir(bundle_dir)

    data_dir = repo_root / "assets/data"
    world_history = load_json(data_dir / "world_history.json", {}) or {}
    world_continent = load_json(data_dir / "world_continent.json", {}) or {}
    place_lore_raw = load_json(data_dir / "world_place_lore.json", {}) or {}
    place_lore_map = place_lore_raw.get("places") if isinstance(place_lore_raw, dict) else {}
    world_provinces = load_json(data_dir / "world_provinces.json", {}) or {}
    world_scripted_events = load_json(data_dir / "world_scripted_events.json", {}) or {}
    cast_life_events = load_json(data_dir / "cast_life_events.json", {}) or {}
    events_stories = load_json(data_dir / "events_stories.json", {}) or {}
    events_hooks = load_json(data_dir / "events_hooks.json", {}) or {}
    quest_templates = load_json(data_dir / "quest_templates.json", {}) or {}
    realms_raw = load_json(data_dir / "cultivation_realms.json", {}) or {}
    realms_map = {r["id"]: r for r in (realms_raw.get("realms") or []) if isinstance(r, dict) and "id" in r}
    portraits_data = load_json(repo_root / "assets/portraits/portraits.json", {}) or {}

    exported: list[ExportedFile] = []
    counts: dict[str, int] = {}

    builders = [
        (
            "01_glossary_han_viet",
            "Glossary",
            "assets/data/glossary.json + design/glossary.md",
            lambda: render_glossary(repo_root),
        ),
        (
            "02_sects_and_factions",
            "Sects & Factions",
            "world_history.json + world_continent.json + world_place_lore.json",
            lambda: render_sects_and_factions(world_history, world_continent, place_lore_map or {}, realms_map),
        ),
        (
            "03_places_by_region",
            "Geography & Places",
            "world_continent.json + world_place_lore.json + world_provinces.json",
            lambda: render_places_by_region(world_continent, place_lore_map or {}, world_provinces, world_history),
        ),
        (
            "04_cast_by_sect",
            "Cast Roster",
            "world_history.json + cast_life_events.json + cultivation_realms.json",
            lambda: render_cast_by_sect(world_history, world_continent, realms_map, cast_life_events, portraits_data),
        ),
        (
            "05_chronicles_and_world_events",
            "Chronicles & World Events",
            "world_history.json + world_scripted_events.json + cast_life_events.json",
            lambda: render_chronicles_and_world_events(
                world_history, world_continent, world_scripted_events, cast_life_events
            ),
        ),
        (
            "06_stories_hooks_and_quests",
            "Stories, Hooks & Quests",
            "events_stories.json + events_hooks.json + quest_templates.json (+ l10n en/vi)",
            lambda: render_stories_hooks_and_quests(repo_root, events_stories, events_hooks, quest_templates),
        ),
    ]

    for stem, category, src_desc, builder_fn in builders:
        content, sub_counts = builder_fn()
        counts.update(sub_counts)
        exported.extend(
            write_markdown_with_split(
                out_dir=bundle_dir,
                stem=stem,
                content=content,
                max_words=max_words,
                category=category,
                source_desc=src_desc,
            )
        )

    total_words = sum(f.words for f in exported)
    total_bytes = sum(f.size_bytes for f in exported)

    idx_lines = [
        "# Ten Thousand Daos — World Lore & Canon Bundle Index",
        "",
        "Compiled canon source bundle built deterministically from the live game data under `assets/data/`.",
        "",
        "## Bundle Summary",
        "",
        f"- **Source files exported:** {len(exported)} (excluding this index)",
        f"- **Total words:** {total_words:,}",
        f"- **Total size:** {total_bytes:,} bytes",
        f"- **Per-file word cap:** {max_words:,}",
        "",
        "## Canon Entity Counts",
        "",
        "| Domain | Metric | Count |",
        "|---|---|---:|",
        f"| Terminology | Glossary SSOT terms | {counts.get('glossary_terms', 0):,} |",
        f"| Terminology | Collision rules (C1–C10) | {counts.get('collision_rules', 0):,} |",
        f"| Factions | Great Sects (Tier 1) | {counts.get('great_sects', 0):,} |",
        f"| Factions | Minor Sects (Tier 2) | {counts.get('minor_sects', 0):,} |",
        f"| Factions | Fallen Sects | {counts.get('fallen_sects', 0):,} |",
        f"| Geography | Continental Regions | {counts.get('regions', 0):,} |",
        f"| Geography | Provinces | {counts.get('provinces', 0):,} |",
        f"| Geography | Named Places | {counts.get('places', 0):,} |",
        f"| Geography | Famous Sites / Features | {counts.get('famous_sites', 0):,} / {counts.get('features', 0):,} |",
        f"| Cast | Living Authored Cast (Y1200) | {counts.get('living_cast', 0):,} |",
        f"| Cast | Mid-Campaign Arrivals (Y1214–1295) | {counts.get('timed_arrivals', 0):,} |",
        f"| Cast | Historical / Deceased Cast | {counts.get('historical_cast', 0):,} |",
        f"| Cast | Authored Spirit Beasts | {counts.get('spirit_beasts', 0):,} |",
        f"| Cast | Starting Character Ties | {counts.get('ties', 0):,} |",
        f"| History | Pre-1200 Chronicles | {counts.get('chronicles_pre1200', 0):,} |",
        f"| Living World | Scripted World Events | {counts.get('scripted_world_events', 0):,} |",
        f"| Living World | Courtship Arcs | {counts.get('courtship_arcs', 0):,} |",
        f"| Living World | Dynamic Cast-Life Scenarios | {counts.get('cast_life_scenarios', 0):,} |",
        f"| Narrative | Story Arcs / Story Events | {counts.get('stories', 0):,} / {counts.get('story_events', 0):,} |",
        f"| Narrative | Event Hook Templates | {counts.get('hook_templates', 0):,} |",
        f"| Narrative | Quest Templates | {counts.get('quest_templates', 0):,} |",
        "",
        "## File Manifest",
        "",
        "| File | Category | Sources | Words | Bytes |",
        "|---|---|---|---:|---:|",
    ]
    for item in sorted(exported, key=lambda f: f.rel_name):
        idx_lines.append(
            f"| `{item.rel_name}` | {md_escape_cell(item.category)} | "
            f"{md_escape_cell(item.source_desc)} | {item.words:,} | {item.size_bytes:,} |"
        )

    index_files = write_markdown_with_split(
        out_dir=bundle_dir,
        stem="00_INDEX",
        content="\n".join(idx_lines),
        max_words=max_words,
        category="Index",
        source_desc="Generated manifest",
    )
    return index_files + exported


# ---------------------------------------------------------------------------
# README_NOTEBOOKLM.md
# ---------------------------------------------------------------------------


def write_readme(
    out_root: Path,
    systems_files: list[ExportedFile],
    lore_files: list[ExportedFile],
    max_words: int,
) -> ExportedFile:
    """Write ``<out>/README_NOTEBOOKLM.md`` with a 4-step NotebookLM setup & refresh guide."""
    sys_count = len(systems_files)
    lore_count = len(lore_files)
    sys_words = sum(f.words for f in systems_files)
    lore_words = sum(f.words for f in lore_files)

    content = f"""# Ten Thousand Daos — NotebookLM Source Bundles

Two clean, deterministic Markdown source bundles ready for [NotebookLM](https://notebooklm.google.com/).
Every file is UTF-8 Markdown capped below **{max_words:,} words/file** (safely under NotebookLM's
500,000-word per-source limit), with zero timestamps so unchanged sources keep identical bytes.

## Quick 4-Step Guide

1. **Export (local or straight to Google Drive):**
   ```bash
   python -I tools/design/export_notebooklm_bundle.py
   # Or point straight at a synced Google Drive folder:
   python -I tools/design/export_notebooklm_bundle.py --out "G:/My Drive/TenThousandDaos-NotebookLM"
   ```
   Optional flags: `--bundle systems|lore|all` (default: `all`), `--max-words-per-file <N>` (default: `250000`).

2. **Create Notebook 1 — *Ten Thousand Daos: Systems & Architecture*:**
   Upload (or import from Google Drive) all `.md` files in `01-systems-gdd/`
   ({sys_count} files, {sys_words:,} words — includes all GDDs, `architecture.md`, `control-manifest.md`,
   and the Markdown-wrapped `entities-registry.md`).
   *(Note: if using NotebookLM Free's 50-source cap, omit minor/index files or upload only the subsystems you are querying; NotebookLM Plus supports up to 300 sources per notebook.)*

3. **Create Notebook 2 — *Ten Thousand Daos: World Lore & Canon*:**
   Upload (or import from Google Drive) all `.md` files in `02-world-lore-canon/`
   ({lore_count} files, {lore_words:,} words — glossary, 50 active + 11 fallen sects, 20 regions & 1,494 places,
   full living/historical cast roster, pre-1200 chronicles, post-1200 scripted & cast-life events,
   and all stories, hooks, and quest templates in VI + EN).

4. **How to Refresh:**
   Re-run the export command after editing GDDs or `assets/data/*.json`. Because output is byte-for-byte
   deterministic, Google Drive only uploads files whose content actually changed; in NotebookLM, click
   **Sync with Google Drive** on updated Drive sources (or replace manually uploaded `.md` files).
"""
    target = out_root / "README_NOTEBOOKLM.md"
    normalized = content.replace("\r\n", "\n").rstrip() + "\n"
    target.write_text(normalized, encoding="utf-8", newline="\n")
    return ExportedFile(
        path=target,
        rel_name=target.name,
        category="Guide",
        source_desc="Generated guide",
        words=count_words(normalized),
        size_bytes=target.stat().st_size,
    )


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    """Parse CLI arguments."""
    parser = argparse.ArgumentParser(
        description="Export deterministic NotebookLM-ready Markdown bundles for Ten Thousand Daos.",
    )
    parser.add_argument(
        "--out",
        default=str(DEFAULT_OUT_REL),
        help=f"Output directory (default: {DEFAULT_OUT_REL.as_posix()}).",
    )
    parser.add_argument(
        "--bundle",
        choices=("systems", "lore", "all"),
        default="all",
        help="Which bundle(s) to generate (default: all).",
    )
    parser.add_argument(
        "--max-words-per-file",
        type=int,
        default=DEFAULT_MAX_WORDS,
        help=f"Maximum words per output .md file before auto-splitting (default: {DEFAULT_MAX_WORDS}).",
    )
    args = parser.parse_args(argv)
    if args.max_words_per_file < 500:
        parser.error("--max-words-per-file must be at least 500.")
    return args


def main(argv: list[str] | None = None) -> int:
    """Entrypoint for exporting NotebookLM Markdown bundles."""
    args = parse_args(argv)
    repo_root = Path(__file__).resolve().parents[2]
    out_arg = Path(args.out)
    out_root = out_arg if out_arg.is_absolute() else (repo_root / out_arg)
    out_root.mkdir(parents=True, exist_ok=True)

    systems_files: list[ExportedFile] = []
    lore_files: list[ExportedFile] = []

    if args.bundle in ("systems", "all"):
        systems_files = build_systems_bundle(repo_root, out_root, args.max_words_per_file)
    if args.bundle in ("lore", "all"):
        lore_files = build_lore_bundle(repo_root, out_root, args.max_words_per_file)

    readme_file = write_readme(out_root, systems_files, lore_files, args.max_words_per_file)

    all_files = systems_files + lore_files + [readme_file]
    total_words = sum(f.words for f in all_files)
    total_bytes = sum(f.size_bytes for f in all_files)

    print(f"Exported NotebookLM bundle(s) to: {out_root}")
    if systems_files:
        print(
            f"  01-systems-gdd:      {len(systems_files):3d} files, "
            f"{sum(f.words for f in systems_files):9,d} words, "
            f"{sum(f.size_bytes for f in systems_files):10,d} bytes"
        )
    if lore_files:
        print(
            f"  02-world-lore-canon: {len(lore_files):3d} files, "
            f"{sum(f.words for f in lore_files):9,d} words, "
            f"{sum(f.size_bytes for f in lore_files):10,d} bytes"
        )
    print(f"  README_NOTEBOOKLM.md:  1 file,  {readme_file.words:9,d} words, {readme_file.size_bytes:10,d} bytes")
    print(f"  TOTAL:               {len(all_files):3d} files, {total_words:9,d} words, {total_bytes:10,d} bytes")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
