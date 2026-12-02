"""Synchronize canonical Cast Dao assignments into assets/data/world_history.json.

Reads:
- design/world/cast_dao.json (202 living Ket Dan+ canonical Dao assignments)
- assets/data/dao.json (live Way catalog — currently 24 Wave 2 Ways)
- assets/data/world_history.json (only cast_builds[key] for the 202 keys is updated)

Never alters events, people, sects, ties, beasts, L10n text, or any other cast_builds entry.

Usage:
  python -I tools/design/world/sync_cast_dao.py
  python -I tools/design/world/sync_cast_dao.py --check
"""
import argparse
import copy
import json
import os
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
CAST_DAO_PATH = os.path.join(ROOT, "design", "world", "cast_dao.json")
DAO_PATH = os.path.join(ROOT, "assets", "data", "dao.json")
WORLD_HISTORY_PATH = os.path.join(ROOT, "assets", "data", "world_history.json")


def _load_json(path):
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def _serialize_world_history(wh):
    return json.dumps(wh, ensure_ascii=False, indent=1) + "\n"


def sync_cast_dao(cast_dao, dao_catalog, world_history):
    """Apply cast_dao['daos'] onto a deep copy of world_history['cast_builds'].

    Returns (updated_world_history, stats, errors).
    """
    errors = []
    live_ways = {str(w["id"]) for w in dao_catalog.get("ways", []) if isinstance(w, dict) and w.get("id")}
    daos = cast_dao.get("daos", {})
    if not isinstance(daos, dict) or not daos:
        return world_history, {}, ["cast_dao.json missing non-empty 'daos' object"]

    cast_builds = world_history.get("cast_builds")
    if not isinstance(cast_builds, dict):
        return world_history, {}, ["world_history.json missing 'cast_builds' object"]

    updated = copy.deepcopy(world_history)
    updated_cb = updated["cast_builds"]

    stats = {
        "live_ways": len(live_ways),
        "total": 0,
        "held_total": 0,
        "held_canonical": 0,
        "held_alpha_fallback": 0,
        "scripted_total": 0,
        "scripted_canonical": 0,
        "scripted_alpha_fallback": 0,
    }

    for key, entry in daos.items():
        stats["total"] += 1
        if key not in updated_cb:
            errors.append(f"{key}: missing from world_history.cast_builds")
            continue

        start_state = entry.get("start_state")
        way_id = entry.get("way_id")
        alpha_way_id = entry.get("alpha_way_id")
        facet = entry.get("facet")

        if not isinstance(way_id, str) or not way_id.strip():
            errors.append(f"{key}: missing or empty way_id")
            continue
        if not isinstance(alpha_way_id, str) or not alpha_way_id.strip():
            errors.append(f"{key}: missing or empty alpha_way_id")
            continue
        if not isinstance(facet, str) or not facet.strip():
            errors.append(f"{key}: missing or empty facet")
            continue

        on_canonical = way_id in live_ways
        live_way_id = way_id if on_canonical else alpha_way_id
        if live_way_id not in live_ways:
            errors.append(
                f"{key}: resolved live_way_id '{live_way_id}' "
                f"(way_id='{way_id}', alpha_way_id='{alpha_way_id}') not in live dao.json Ways"
            )
            continue

        build = updated_cb[key]
        if start_state == "held":
            stats["held_total"] += 1
            if on_canonical:
                stats["held_canonical"] += 1
            else:
                stats["held_alpha_fallback"] += 1
            build["canonical_dao"] = way_id
            build["dao_facet"] = facet
            build["ways_unlocked"] = [live_way_id]
            build["roll_dao_way"] = False
            build.pop("scripted_dao", None)
        elif start_state == "scripted":
            trigger = entry.get("scripted_trigger")
            if not isinstance(trigger, str) or not trigger.strip():
                errors.append(f"{key}: scripted entry missing non-empty scripted_trigger")
                continue
            stats["scripted_total"] += 1
            if on_canonical:
                stats["scripted_canonical"] += 1
            else:
                stats["scripted_alpha_fallback"] += 1
            build["canonical_dao"] = way_id
            build["dao_facet"] = facet
            build["ways_unlocked"] = []
            build["roll_dao_way"] = False
            build["scripted_dao"] = {
                "way_id": way_id,
                "alpha_way_id": alpha_way_id,
                "facet": facet,
                "trigger": trigger,
                "event_id": f"st_dao_awaken_{key}",
                "story_id": f"story_dao_awaken_{key}",
            }
        else:
            errors.append(f"{key}: invalid start_state '{start_state}' (expected 'held' or 'scripted')")

    return updated, stats, errors


def _print_summary(stats, mode_label):
    canon_total = stats["held_canonical"] + stats["scripted_canonical"]
    alpha_total = stats["held_alpha_fallback"] + stats["scripted_alpha_fallback"]
    print(
        f"[{mode_label}] live_ways={stats['live_ways']} | total={stats['total']} | "
        f"held={stats['held_total']} (canonical={stats['held_canonical']}, alpha_fallback={stats['held_alpha_fallback']}) | "
        f"scripted={stats['scripted_total']} (canonical={stats['scripted_canonical']}, alpha_fallback={stats['scripted_alpha_fallback']}) | "
        f"overall_canonical={canon_total}/{stats['total']} (alpha_fallback={alpha_total})"
    )


def main():
    parser = argparse.ArgumentParser(description="Sync design/world/cast_dao.json into assets/data/world_history.json")
    parser.add_argument(
        "--check",
        action="store_true",
        help="Verify world_history.json matches deterministically without writing",
    )
    args = parser.parse_args()

    cast_dao = _load_json(CAST_DAO_PATH)
    dao_catalog = _load_json(DAO_PATH)
    with open(WORLD_HISTORY_PATH, encoding="utf-8") as fh:
        current_text = fh.read()
    current_wh = json.loads(current_text)

    updated_wh, stats, errors = sync_cast_dao(cast_dao, dao_catalog, current_wh)
    if errors:
        for err in errors:
            print(f"[ERROR] {err}", file=sys.stderr)
        print(f"[FAIL] {len(errors)} validation error(s); nothing written", file=sys.stderr)
        return 1

    expected_text = _serialize_world_history(updated_wh)

    if args.check:
        mismatches = []
        for key in cast_dao["daos"]:
            if current_wh["cast_builds"].get(key) != updated_wh["cast_builds"].get(key):
                mismatches.append(key)
        if mismatches:
            print(
                f"[FAIL] world_history.json cast_builds out of sync for {len(mismatches)} key(s): "
                f"{', '.join(mismatches[:15])}" + (" ..." if len(mismatches) > 15 else ""),
                file=sys.stderr,
            )
            return 1
        if current_text != expected_text:
            print("[FAIL] world_history.json formatting differs from deterministic serialization", file=sys.stderr)
            return 1
        _print_summary(stats, "OK --check")
        return 0

    if current_text != expected_text:
        with open(WORLD_HISTORY_PATH, "w", encoding="utf-8") as fh:
            fh.write(expected_text)
        _print_summary(stats, "WROTE")
    else:
        _print_summary(stats, "UNCHANGED")
    return 0


if __name__ == "__main__":
    sys.exit(main())
