"""Tier B3 targeted regeneration of the weakest low-marked Dao Do icons (art bible §7.9, Palette v2).

Strictly uses gpt-image-2 at quality="low" ONLY, with clean ROUND_STYLE medallion prompts
(dark interior ground for metal/light so silver-white/pale-gold emblems pop without white-on-white
washout, crisp silhouettes for dark/statc icons, pure near-black outside the circular medallion).

Logs to tools/asset-pipeline/icons/ai/openai/dd_b3_log.jsonl (picked up by picks_dao_do.py).
Run: python -I tools/asset-pipeline/icons/redo_dao_do_b3.py [--dry-run] [--tag b3] [--ids kind/id,...]
"""
import argparse
import base64
import concurrent.futures
import json
import os
import sys
import threading
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, HERE)
import gen_ai as G  # noqa: E402

AI_OPENAI = os.path.join(HERE, "ai", "openai")
LOG_PATH = os.path.join(AI_OPENAI, "dd_b3_log.jsonl")
MODEL = "gpt-image-2"
QUALITY = "low"  # STRICT: low ONLY, never medium or high
PRICE_EST = 0.006

# 95 visually-verified weakest low=true Dao Do icons from quantitative triage + full visual inspection:
# 23 high-visibility specials + 16 collapsed-dark high-reuse statc + 56 worst notables
TARGETS = [
    # --- 2 Starts (metal/light white-on-white washout) ---
    ("dd_start", "kim"),
    ("dd_start", "quang"),
    # --- 12 Keystones (metal/light washout + dark/muddy + baked rim) ---
    ("dd_keystone", "called_blow"),
    ("dd_keystone", "sun_that_never_sets"),
    ("dd_keystone", "hundred_refinements"),
    ("dd_keystone", "keen_edge"),
    ("dd_keystone", "ten_thousand_swords_return"),
    ("dd_keystone", "autumn_harvest"),
    ("dd_keystone", "metal_begets_water"),
    ("dd_keystone", "unyielding_breath"),
    ("dd_keystone", "heavens_eye"),
    ("dd_keystone", "hidden_moon"),
    ("dd_keystone", "bare_rack"),
    ("dd_keystone", "layered_earth"),
    # --- 6 Capabilities (metal washout + cap_19 literal "2" text artifact + cap_20 fuzzy dark blob) ---
    ("dd_cap", "cap_1"),
    ("dd_cap", "cap_2"),
    ("dd_cap", "cap_3"),
    ("dd_cap", "cap_4"),
    ("dd_cap", "cap_19"),
    ("dd_cap", "cap_20"),
    # --- 3 Effect Notables (daybreak glare + dark_of_the_moon collapsed + grinding_weight baked rim) ---
    ("dd_effect", "daybreak"),
    ("dd_effect", "dark_of_the_moon"),
    ("dd_effect", "grinding_weight"),
    # --- 16 Weakest High-Reuse Style-2 Stat Icons (collapsed near-black / illegible at 40px) ---
    ("dd_statc", "stealth"),
    ("dd_statc", "crit_chance_pct__moc"),
    ("dd_statc", "lifespan_pct"),
    ("dd_statc", "block_rating"),
    ("dd_statc", "healing_taken_pct"),
    ("dd_statc", "stack_duration_pct__hoa_debuff"),
    ("dd_statc", "alchemy_success"),
    ("dd_statc", "art_cost_pct__thuy"),
    ("dd_statc", "art_cost_pct__curse"),
    ("dd_statc", "status_duration_pct__curse"),
    ("dd_statc", "art_speed_pct__curse"),
    ("dd_statc", "art_cost_pct__moc"),
    ("dd_statc", "timer_resist_pct"),
    ("dd_statc", "attack_pct__poison"),
    ("dd_statc", "companion_health_pct"),
    ("dd_statc", "status_resist_pct__poison"),
    # --- 12 Severe Non-Metal Chromatic / Style / Flat / Empty Notables ---
    ("dd_note", "autumn_maple"),
    ("dd_note", "fire_sprite"),
    ("dd_note", "the_limitless"),
    ("dd_note", "clear_sky"),
    ("dd_note", "li_trigram"),
    ("dd_note", "sun_tongue"),
    ("dd_note", "pure_yang_ward"),
    ("dd_note", "zenith"),
    ("dd_note", "morning_ray"),
    ("dd_note", "sun_essence"),
    ("dd_note", "eclipse_edge"),
    ("dd_note", "penumbra"),
    # --- 44 Worst Blown-Out Pure-White Metal Notables (all 18 nc=2 + top 26 highest white_frac) ---
    ("dd_note", "small_sword"),
    ("dd_note", "willow_leaf_sabre"),
    ("dd_note", "ring_sabre"),
    ("dd_note", "autumn_wind"),
    ("dd_note", "bleak_autumn"),
    ("dd_note", "serpent_spear"),
    ("dd_note", "chasing_the_moon"),
    ("dd_note", "three_pointed_blade"),
    ("dd_note", "sword_rack"),
    ("dd_note", "autumn_scythe"),
    ("dd_note", "autumn_water_sword"),
    ("dd_note", "eagle_claw"),
    ("dd_note", "sinew_splitting"),
    ("dd_note", "out_of_the_scabbard"),
    ("dd_note", "quick_blade"),
    ("dd_note", "sword_array"),
    ("dd_note", "drawn_bow"),
    ("dd_note", "sweeping_sabre"),
    ("dd_note", "throwing_knives"),
    ("dd_note", "fan_edge"),
    ("dd_note", "blood_drinking_blade"),
    ("dd_note", "short_sword"),
    ("dd_note", "arrowhead_array"),
    ("dd_note", "piercing_the_willow"),
    ("dd_note", "cold_gleam"),
    ("dd_note", "sword_heart"),
    ("dd_note", "hundred_swords"),
    ("dd_note", "crane_wing"),
    ("dd_note", "point_of_the_blade"),
    ("dd_note", "great_blade"),
    ("dd_note", "first_cut"),
    ("dd_note", "frost_descent"),
    ("dd_note", "blade_breath"),
    ("dd_note", "vanguard"),
    ("dd_note", "autumn_execution"),
    ("dd_note", "sword_shine"),
    ("dd_note", "purple_steel"),
    ("dd_note", "scythe_wind"),
    ("dd_note", "swift_draw"),
    ("dd_note", "twin_knives"),
    ("dd_note", "sword_hum"),
    ("dd_note", "chaos_blade"),
    ("dd_note", "sword_rainbow"),
    ("dd_note", "harvest_sickle"),
]

# Targeted subject clarifications ONLY where original wording caused hue/text/cartoon/flat defects
SUBJECT_OVERRIDES = {
    ("dd_cap", "cap_19"): (
        "Child of Fortune (Khi Van Chi Tu): a graceful young cultivator silhouette standing centered inside a "
        "tall glowing pillar of radiant auspicious light and drifting golden-white clouds, ethereal xianxia painting"
    ),
    ("dd_note", "autumn_maple"): (
        "Autumn Maple (Dan Diep): a single gnarled ancient maple tree with a dense rounded crown of luminous "
        "qing blue-green jade leaves (#22B07A) glowing with Wood qi over a dark twisted trunk and glowing teal-jade "
        "fallen leaves beneath (strictly Wood blue-green hue, no red or orange)"
    ),
    ("dd_note", "fire_sprite"): (
        "Fire Sprite (Hoa Linh): an ethereal xianxia flame spirit shaped like a graceful swirling ember wisp with "
        "delicate flickering ribbons of fire floating in mid-air, painterly dark-fantasy concept art (no cartoon face, no eyes)"
    ),
    ("dd_note", "li_trigram"): (
        "Li Trigram (Ly Quai): a blazing flame core rising from a dark bronze brazier with three luminous fiery "
        "energy arcs (solid, parted, solid) woven organically into the swirling firelight, painterly concept art"
    ),
    ("dd_note", "the_limitless"): (
        "The Limitless (Vo Cuc): an intricate swirling ring of luminous sky-cyan mist and celestial qi currents "
        "encircling a deep dark starry void core, layered cloud wisps and delicate inner ripples for crisp depth"
    ),
    ("dd_note", "clear_sky"): (
        "Clear Sky (Tinh Khong): golden sunlit clouds parting in a dramatic ring around a serene radiant sun-orb "
        "over a dark mountain peak silhouette below, rich warm contrast and painterly atmosphere"
    ),
    ("dd_note", "penumbra"): (
        "Penumbra (Ban Anh): a perfectly centred ornate dark celestial orb filling three fifths of the circle, "
        "cleanly divided down the middle between deep eclipse shadow and a blazing magenta-violet lit hemisphere "
        "with luminous chaotic wisps"
    ),
    ("dd_statc", "art_speed_pct__curse"): (
        "a cultivator's hand flicking three sharp glowing dark-violet hooked curse talisman ribbons forward in "
        "swift curved motion arcs, sleek calligraphic energy trails (no oval or paddle shape)"
    ),
    ("dd_note", "sinew_splitting"): (
        "Sinew-Splitting (Phan Can Thac Cot): a sharp silver-white blade-edge finger strike cleanly severing a "
        "taut bundle of glowing metallic sinew cords in half, crisp sparks bursting at the snapped cut"
    ),
    ("dd_note", "first_cut"): (
        "First Cut (So Tram): a gleaming silver-white xianxia sword mid-stroke carving one blazing crisp diagonal "
        "crescent slash arc across dark slate air, dramatic luminous blade silhouette and razor light trail"
    ),
    ("dd_note", "scythe_wind"): (
        "Scythe Wind (Liem Phong): a gleaming curved silver-white war scythe blade sweeping in a luminous crescent "
        "gale across bending dark stalks, bold unmistakable crescent scythe silhouette and silver wind ribbons"
    ),
    ("dd_note", "eclipse_edge"): (
        "Eclipse Edge (Thuc Bien): a dramatic dark moon crossing a blazing magenta-violet chaos sun, casting a "
        "razor-bright diamond-ring crescent flare and crackling violet-magenta corona wisps"
    ),
}

# Clean ROUND_STYLE medallion templates (Art Bible §7.9 + Palette v2)
ROUND_METAL = (
    "Circular medallion icon for a passive skill tree node, semi-realistic painted concept art, Chinese xianxia "
    "cultivation theme. The subject is centred and composed to fit inside a circle, filling about four fifths of it, "
    "with a bold iconic silhouette readable at 48 pixels. Forged in gleaming luminous silver-white metallic light (#FFFFFF) "
    "and pale moonlit steel highlights against a deep dark charcoal-slate atmospheric interior ground (#151A22), high "
    "chiaroscuro contrast so the bright silver-white subject pops dramatically (never a white background). The area "
    "outside the circle is pure flat near-black (#08090C). Calm, iconic, emblem-like; crisp rim glow, painterly texture. "
    "No text, no letters, no numbers, no digits, no border, no frame, no ring drawn around it, no UI, no watermark."
)

ROUND_LIGHT = (
    "Circular medallion icon for a passive skill tree node, semi-realistic painted concept art, Chinese xianxia "
    "cultivation theme. The subject is centred and composed to fit inside a circle, filling about four fifths of it, "
    "with a bold crisp silhouette readable at 48 pixels. Lit by radiant pale sunlight white-gold light (#FFFBE0) and "
    "warm ivory highlights set against a deep dark warm-umber atmospheric interior ground (#1E180E), strong chiaroscuro "
    "contrast so the glowing subject stands out cleanly without blowing out to solid white. The area outside the circle "
    "is pure flat near-black (#08090C). Iconic, emblem-like; soft controlled bloom, painterly texture. "
    "No text, no letters, no numbers, no digits, no border, no frame, no ring drawn around it, no UI, no watermark."
)

ROUND_STATC = (
    "Circular medallion icon for a passive skill tree small node, semi-realistic painted concept art in a moody dark-fantasy "
    "style, Chinese xianxia cultivation theme. One bold, crisp, well-lit subject centred and filling about three quarters of "
    "the circle so its silhouette reads unmistakably at 40 pixels — never buried in darkness. Lit strongly by luminous "
    "{hue_name} light ({hex}) as the dominant colour with bright rim highlights and a glowing focal core, set against a "
    "deep dark atmospheric interior ground; the area outside the circle is pure flat near-black (#08090C). High contrast, "
    "painterly texture. No text, no letters, no numbers, no digits, no border, no frame, no ring drawn around it, no UI, no watermark."
)

ROUND_STD = (
    "Circular medallion icon for a passive skill tree node, semi-realistic painted concept art, Chinese xianxia "
    "cultivation theme. The subject is centred and composed to fit inside a circle, filling about four fifths of it, "
    "with a crisp bold silhouette that reads clearly at 48 pixels. Lit by luminous {hue_name} light ({hex}) with bright "
    "rim highlights and a glowing focal core against deep dark tinted shadow inside the circle, strong chiaroscuro depth "
    "(never murky or blown out); the area outside the circle is pure flat near-black (#08090C). Calm, iconic, emblem-like "
    "rather than a busy scene; soft bloom, painterly texture. No text, no letters, no numbers, no digits, no border, "
    "no frame, no ring drawn around it, no UI, no watermark."
)


def build_prompt(kind, iid, hue, subject):
    subj = SUBJECT_OVERRIDES.get((kind, iid), subject)
    hn, hx = G.HUE[hue]
    if hue in ("metal", "sword"):
        style = ROUND_METAL
    elif hue == "light":
        style = ROUND_LIGHT
    elif kind == "dd_statc":
        style = ROUND_STATC.format(hue_name=hn, hex=hx)
    else:
        style = ROUND_STD.format(hue_name=hn, hex=hx)
    return f"{subj}. {style}"


def call_openai(prompt):
    body = {
        "model": MODEL,
        "prompt": prompt,
        "size": "1024x1024",
        "quality": QUALITY,
        "n": 1,
        "output_format": "png",
        "background": "opaque",
    }
    req = urllib.request.Request(
        "https://api.openai.com/v1/images/generations",
        data=json.dumps(body).encode("utf-8"),
        method="POST",
        headers={
            "Authorization": "Bearer " + os.environ["OPENAI_API_KEY"],
            "Content-Type": "application/json",
        },
    )
    with urllib.request.urlopen(req, timeout=180) as r:
        res = json.loads(r.read().decode("utf-8"))
    img_bytes = base64.b64decode(res["data"][0]["b64_json"])
    return img_bytes, res.get("usage", {})


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--tag", default="b3", choices=["b3", "b3r"], help="b3 for initial redo, b3r for repaint")
    ap.add_argument("--ids", default="", help="optional comma-separated kind/id subset (for repaints)")
    ap.add_argument("--workers", type=int, default=8)
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--overwrite", action="store_true")
    a = ap.parse_args()

    cat = {
        (e["kind"], e["id"]): e
        for e in json.load(open(os.path.join(ROOT, "assets", "icons", "dao_do", "CATALOGUE.json"), encoding="utf-8"))["icons"]
    }

    if a.ids:
        want = [tuple(x.strip().split("/", 1)) for x in a.ids.split(",") if x.strip()]
    else:
        want = list(TARGETS)

    # Deduplicate preserving order
    seen, jobs = set(), []
    for k, iid in want:
        assert (k, iid) in cat, f"Missing in CATALOGUE.json: {k}/{iid}"
        if (k, iid) in seen:
            continue
        seen.add((k, iid))
        e = cat[(k, iid)]
        jobs.append((k, iid, e["hue"], e["subject"]))

    assert len(jobs) <= 120, f"Safety cap exceeded: {len(jobs)} > 120"
    print(f"plan\t{len(jobs)} icons | model={MODEL} quality={QUALITY} tag={a.tag} | est=${len(jobs) * PRICE_EST:.2f}")
    if a.dry_run:
        for k, iid, hue, subj in jobs[:8]:
            print(f"sample\t{k}/{iid} ({hue}): {build_prompt(k, iid, hue, subj)[:180]}...")
        return 0

    if not os.environ.get("OPENAI_API_KEY"):
        print("ERROR: OPENAI_API_KEY not set")
        return 2

    lock = threading.Lock()
    stats = {
        "done": 0, "skipped": 0, "fails": 0, "stop": False,
        "in_tok": 0, "out_tok": 0, "tot_tok": 0,
        "in_text": 0, "in_img": 0, "out_img": 0,
    }
    log_f = open(LOG_PATH, "a", encoding="utf-8")

    def worker(job):
        k, iid, hue, subj = job
        if stats["stop"]:
            return
        d = os.path.join(AI_OPENAI, k)
        os.makedirs(d, exist_ok=True)
        out_p = os.path.join(d, f"{iid}_{a.tag}0.png")
        if os.path.exists(out_p) and not a.overwrite:
            with lock:
                stats["skipped"] += 1
            return
        prompt = build_prompt(k, iid, hue, subj)
        for attempt in range(6):
            try:
                img_bytes, usage = call_openai(prompt)
                break
            except urllib.error.HTTPError as e:
                body = e.read()[:300].decode("utf-8", "replace")
                if e.code == 429 and "quota" not in body and "billing" not in body and attempt < 5:
                    time.sleep(15 * (attempt + 1))
                    continue
                with lock:
                    print(f"FAIL\t{k}/{iid}\tHTTP {e.code} {body}", flush=True)
                    stats["fails"] += 1
                    if e.code in (401, 403) or "insufficient_quota" in body or "billing" in body:
                        stats["stop"] = True
                return
            except Exception as e:
                if attempt < 3:
                    time.sleep(8)
                    continue
                with lock:
                    print(f"FAIL\t{k}/{iid}\t{e}", flush=True)
                    stats["fails"] += 1
                return
        with lock:
            open(out_p, "wb").write(img_bytes)
            stats["done"] += 1
            stats["in_tok"] += int(usage.get("input_tokens", 0))
            stats["out_tok"] += int(usage.get("output_tokens", 0))
            stats["tot_tok"] += int(usage.get("total_tokens", 0))
            itd = usage.get("input_tokens_details") or {}
            otd = usage.get("output_tokens_details") or {}
            stats["in_text"] += int(itd.get("text_tokens", 0))
            stats["in_img"] += int(itd.get("image_tokens", 0))
            stats["out_img"] += int(otd.get("image_tokens", 0))
            rec = {
                "t": time.time(), "provider": "openai", "model": MODEL, "kind": k, "id": iid,
                "n": 1, "quality": QUALITY, "tag": a.tag, "prompt": prompt, "usage": usage,
            }
            log_f.write(json.dumps(rec, ensure_ascii=False) + "\n")
            log_f.flush()
            if stats["done"] % 10 == 0 or stats["done"] == len(jobs):
                print(f"progress\t{stats['done']}/{len(jobs)} done | fails={stats['fails']} | tok={stats['tot_tok']} (in={stats['in_tok']}, out={stats['out_tok']})", flush=True)

    t0 = time.time()
    with concurrent.futures.ThreadPoolExecutor(max_workers=a.workers) as ex:
        list(ex.map(worker, jobs))
    log_f.close()
    dt = time.time() - t0
    print(f"SUMMARY\tdone={stats['done']} skipped={stats['skipped']} fails={stats['fails']} time={dt:.1f}s")
    print(f"TOKENS\tin={stats['in_tok']} (text={stats['in_text']}, img={stats['in_img']}) out={stats['out_tok']} (img={stats['out_img']}) total={stats['tot_tok']}")
    return 1 if stats["fails"] else 0


if __name__ == "__main__":
    sys.exit(main())
