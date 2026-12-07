#!/usr/bin/env python3
"""Generate the 3 new 4x4 Xianxia Heal Flipbook Sprite Sheets via Gemini Image.

Generates 3 1024x1024 RGB WebP sprite sheets (4x4 grid = 16 sequential 256x256 frames)
under `assets/vfx/flipbooks/` matching the Song-Ming painterly craft of `heal_lotus_bloom.webp`:

  1. heal_spirit_spring.webp   — Moonlit Jade Spirit-Spring Fountain (Water/Ice/Dew/Rain/Lake)
  2. heal_golden_furnace.webp  — Warm Golden Elixir Condensation (Fire/Earth/Furnace/Qi/Phys)
  3. heal_soul_lantern.webp    — Celestial Moon-Lantern Renewal (Soul/Metal/Wind/Star/Acoustic)

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/gen_heal_flipbooks.py
  python -I tools/asset-pipeline/vfx/gen_heal_flipbooks.py --only heal_spirit_spring
"""

from __future__ import annotations

import argparse
import concurrent.futures
import sys
from pathlib import Path
from typing import Any

# Reuse the exact verified 4x4 Gemini generation + post-processing pipeline.
sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_test_flipbooks import (  # noqa: E402
    FALLBACK_MODEL,
    PRIMARY_MODEL,
    FlipbookSpec,
    process_one,
    read_gemini_api_key,
)

HEAL_FLIPBOOK_SPECS: tuple[FlipbookSpec, ...] = (
    FlipbookSpec(
        sheet_id="heal_spirit_spring",
        title="Moonlit Jade Spirit-Spring Fountain",
        art_description=(
            "A serene, luminous moonlit jade-cerulean and pearlescent-silver spirit-spring fountain "
            "welling gently upward from bottom-center on a pure pitch-black void: delicate glowing water "
            "ripples form at the lower base, erupting softly upward into curving luminous spring-water mist "
            "tendrils and rising pearlescent healing water droplets, then dissolving gracefully into floating "
            "watery dewlight sparks on pitch-black."
        ),
        row1_frames=(
            "Frame 1: tiny faint glowing cerulean-silver water-dew pinpoint spark near lower center on pure solid black; "
            "Frame 2: small luminous concentric moonlit-azure water ripple ring forming horizontally near lower center; "
            "Frame 3: twin glowing cerulean and jade-silver water ripples expanding gently as a soft silver-blue water crest wells upward at bottom center; "
            "Frame 4: luminous curved spring-water mist tendrils and pearlescent healing droplets beginning to arch gracefully upward from the glowing ripple pool."
        ),
        row2_frames=(
            "Frame 5: graceful arching cerulean-jade water ribbons rising symmetrically upward from the glowing base ripple with floating silver dew droplets; "
            "Frame 6: fuller luminous moonlit spirit-spring fountain unfurling curving translucent azure-jade water plumes and sparkling mist tendrils upward; "
            "Frame 7: radiant arching spring-water fountain rising high within the cell with shimmering silver-cyan mist curls and bright pearlescent healing droplets; "
            "Frame 8: PEAK CLIMAX — lush glowing moonlit jade-cerulean spirit-spring fountain at full bloom, graceful curving water-mist plumes, luminous horizontal base ripple, and abundant rising pearlescent healing water droplets."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — full luminous cerulean-silver spirit-spring pulsing with serene pearlescent mist radiance and rising shimmering dew droplets; "
            "Frame 10: radiant spring-water fountain cresting softly as the upper curving mist tendrils begin separating into floating luminous droplets and wispy jade-blue vapor; "
            "Frame 11: glowing spring-water ribbons loosening and lifting upward into swirling pearlescent water droplets and soft moonlit cerulean mist wisps; "
            "Frame 12: central fountain dissolving upward into scattered glowing silver-blue dew droplets, delicate curling water-mist wisps, and fading base shimmer."
        ),
        row4_frames=(
            "Frame 13: scattered glowing cerulean-silver dewlight droplets and soft fading watery mist wisps drifting upward on pure solid black; "
            "Frame 14: fewer dimmer floating pearlescent dew sparks and tiny moonlit azure water motes dispersing on pure solid black; "
            "Frame 15: sparse faint silver-cerulean dewlight pinpoints nearly vanished on pure solid black; "
            "Frame 16: almost completely pure solid pitch-black with only two tiny fading pale-silver dewlight pinpoints."
        ),
        palette_and_style=(
            "Song-Ming Chinese painterly xianxia VFX style matching a luminous sacred jade lotus aesthetic: "
            "translucent moonlit cerulean-azure, pale celadon-jade water highlights, pearlescent silver-ivory "
            "droplets, and soft luminous spring-mist brushwork. High contrast against pure pitch-black (#000000)."
        ),
        extra_rules=(
            "Every single one of the 16 cells MUST have a 100% pure solid pitch-black (#000000) background — "
            "ZERO grid lines, ZERO gray panels, ZERO boxes, ZERO text, ZERO numbers, ZERO watermarks. "
            "Keep generous pitch-black margin around the fountain inside every cell so no ripple or droplet touches any cell edge."
        ),
    ),
    FlipbookSpec(
        sheet_id="heal_golden_furnace",
        title="Warm Golden Elixir Condensation (Alchemical Qi)",
        art_description=(
            "A serene, luminous warm amber-gold and honey-ivory alchemical elixir condensation (Golden Core / "
            "furnace vitality qi) rising gently from bottom-center on a pure pitch-black void: a small warm "
            "amber-gold spirit-elixir orb ignites near the lower center, radiating swirling warm amber-gold "
            "and honey-ivory vitality flame-ribbons rising upward smoothly like a gentle hearth furnace blessing, "
            "then drifting upward into soft golden embers on pitch-black."
        ),
        row1_frames=(
            "Frame 1: tiny faint glowing warm amber-gold spirit spark near lower center on pure solid black; "
            "Frame 2: small luminous golden-amber elixir pearl condensing warmly near lower center with a soft honey glow; "
            "Frame 3: radiant warm amber-gold elixir orb glowing brighter at bottom center as two delicate honey-gold qi wisps curl upward from its sides; "
            "Frame 4: luminous golden elixir orb expanding smoothly with swirling warm amber and honey-ivory vitality flame-ribbons curling gracefully upward."
        ),
        row2_frames=(
            "Frame 5: warm amber-gold vitality flame-ribbons coiling smoothly upward around the glowing honey-ivory elixir core with soft rising golden embers; "
            "Frame 6: lush layered hearth-gold and apricot-amber qi ribbons unfurling upward in graceful lotus-like flame curves around the radiant golden elixir heart; "
            "Frame 7: nearly full warm golden alchemical furnace blessing radiating silky honey-ivory light ribbons and floating warm golden embers upward; "
            "Frame 8: PEAK CLIMAX — radiant glowing warm amber-gold spirit-elixir orb framed by lush swirling honey-ivory and antique-gold vitality flame-ribbons rising softly with bright golden embers."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — full luminous golden elixir condensation pulsing warmly with swirling honey-gold qi ribbons and abundant gentle rising golden embers; "
            "Frame 10: warm furnace vitality aura cresting softly as the swirling amber-gold flame-ribbons lift higher and begin separating into delicate curling golden wisps; "
            "Frame 11: glowing elixir core softening and rising into gentle spiraling amber-gold flame wisps and drifting warm honey-ivory embers; "
            "Frame 12: vitality ribbons dissolving upward into floating warm antique-gold embers, delicate curling amber-ivory wisps, and soft golden dust."
        ),
        row4_frames=(
            "Frame 13: scattered glowing warm amber-gold embers and thin fading honey-gold wisps drifting gently upward on pure solid black; "
            "Frame 14: fewer dimmer floating antique-gold embers and tiny warm ivory sparkles dispersing on pure solid black; "
            "Frame 15: sparse faint warm golden ember pinpoints nearly gone on pure solid black; "
            "Frame 16: almost completely pure solid pitch-black with only two tiny fading golden ember pinpoints."
        ),
        palette_and_style=(
            "Song-Ming Chinese painterly xianxia VFX style matching a luminous sacred jade lotus aesthetic: "
            "warm antique amber-gold, luminous honey-ivory highlights, soft apricot-ochre warmth, silky painted "
            "vitality flame-ribbon brushwork (serene healing hearth warmth, NOT violent destructive fire). "
            "High contrast against pure pitch-black (#000000)."
        ),
        extra_rules=(
            "Every single one of the 16 cells MUST have a 100% pure solid pitch-black (#000000) background — "
            "ZERO grid lines, ZERO gray panels, ZERO boxes, ZERO text, ZERO Chinese characters, ZERO numbers. "
            "Keep generous pitch-black margin around the elixir aura inside every cell so no ribbon or ember touches any cell edge."
        ),
    ),
    FlipbookSpec(
        sheet_id="heal_soul_lantern",
        title="Celestial Moon-Lantern Renewal",
        art_description=(
            "A serene, ethereal luminous pale-silver and warm-gold celestial paper-silk palace lantern and lunar "
            "starlight aura rising gently from bottom-center on a pure pitch-black void: delicate pale-silver "
            "and antique-gold spirit wisps swirl gracefully upward around a glowing octagonal Chinese silk "
            "spirit-lantern surrounded by a slender silver crescent-moon halo and drifting four-point starlight "
            "motes, then disperse gracefully into pale golden-silver stardust on pitch-black. NOT a lotus flower."
        ),
        row1_frames=(
            "Frame 1: tiny faint glowing pale-silver and warm-gold starlight spark near lower center on pure solid black; "
            "Frame 2: two delicate luminous pale-silver and antique-gold spirit wisps spiraling upward together from lower center; "
            "Frame 3: swirling silver-gold spirit wisps forming a small softly glowing translucent silk lantern silhouette with warm golden candlelight glow inside; "
            "Frame 4: luminous glowing Chinese celestial silk spirit-lantern clarifying with delicate gilded lattice rim, soft hanging silk tassel wisps, and tiny drifting four-point starlight sparks."
        ),
        row2_frames=(
            "Frame 5: ornate glowing pale-silver and warm-gold celestial silk lantern rising slightly higher as a slender luminous silver crescent-moon arc forms gently beneath it with swirling starlight wisps; "
            "Frame 6: radiant floating celestial spirit-lantern glowing with warm antique-gold inner light, twin translucent pale-silver celestial ribbons curving gracefully around it, and twinkling starlight motes; "
            "Frame 7: nearly full luminous moon-lantern renewal aura — glowing silk palace lantern framed by delicate pale-silver lunar mist ribbons, gilded filigree shimmer, and rising four-point stars; "
            "Frame 8: PEAK CLIMAX — lush radiant celestial moon-lantern glowing serenely at full luminescence, ornate warm-gold & silver silk spirit-lantern haloed by swirling pale-silver starlight ribbons and abundant drifting golden-silver starlight motes."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — full ethereal pale-silver and warm-gold celestial moon-lantern pulsing softly with serene lunar halo rings, glowing starlight ribbons, and twinkling stardust; "
            "Frame 10: radiant spirit-lantern shimmer cresting gently as its translucent silver-gold aura and luminous ribbons begin lifting upward into swirling stardust; "
            "Frame 11: glowing lantern silhouette softening and dissolving smoothly upward into spiraling pale-silver celestial ribbons, warm-gold lantern sparks, and shimmering starlight motes; "
            "Frame 12: celestial lantern dissolved into graceful swirling translucent silver-gold stardust clouds and delicate drifting four-point starlight sparkles."
        ),
        row4_frames=(
            "Frame 13: scattered glowing pale-silver and warm-gold four-point stardust motes and thin fading lunar wisps drifting upward on pure solid black; "
            "Frame 14: fewer dimmer floating lunar-silver starlight sparkles and tiny warm gold specks dispersing on pure solid black; "
            "Frame 15: sparse faint pale golden-silver stardust pinpoints nearly vanished on pure solid black; "
            "Frame 16: almost completely pure solid pitch-black with only two tiny fading pale-gold starlight pinpoints."
        ),
        palette_and_style=(
            "Song-Ming Chinese painterly xianxia VFX style matching a luminous sacred jade aesthetic: "
            "ethereal moonlit pale-silver, warm antique-gold lantern candlelight heart, soft pearl-lavender lunar "
            "rim sheen, and delicate painted celestial starlight brushwork. STRICTLY a glowing celestial silk "
            "spirit-lantern & lunar starlight wisps — NEVER draw a lotus flower and NEVER draw a heart shape. "
            "High contrast against pure pitch-black (#000000)."
        ),
        extra_rules=(
            "Every single one of the 16 cells MUST have a 100% pure solid pitch-black (#000000) background — "
            "ZERO grid lines, ZERO gray panels, ZERO boxes, ZERO text, ZERO Chinese characters, ZERO numbers. "
            "Keep generous pitch-black margin inside every cell so no lantern glow or starlight mote touches any cell edge."
        ),
    ),
)


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Generate the 3 new 4x4 Xianxia Heal Flipbooks via Gemini Image."
    )
    parser.add_argument(
        "--only",
        nargs="+",
        default=None,
        help="Optional subset of sheet_ids to generate (default: all 3).",
    )
    parser.add_argument(
        "--model",
        default=PRIMARY_MODEL,
        help=f"Primary Gemini image model (default: {PRIMARY_MODEL}).",
    )
    parser.add_argument(
        "--fallback-model",
        default=FALLBACK_MODEL,
        help=f"Fallback Gemini image model on HTTP error (default: {FALLBACK_MODEL}).",
    )
    parser.add_argument(
        "--workers",
        type=int,
        default=3,
        help="Parallel generation workers (default: 3).",
    )
    args = parser.parse_args()

    specs = list(HEAL_FLIPBOOK_SPECS)
    if args.only:
        wanted = set(args.only)
        known = {s.sheet_id for s in HEAL_FLIPBOOK_SPECS}
        unknown = sorted(wanted - known)
        if unknown:
            print(
                f"Unknown sheet_id(s): {', '.join(unknown)}. Valid: {', '.join(sorted(known))}",
                file=sys.stderr,
            )
            return 2
        specs = [s for s in HEAL_FLIPBOOK_SPECS if s.sheet_id in wanted]

    api_key = read_gemini_api_key()
    print(
        f"Generating {len(specs)} 4x4 heal flipbook(s) with primary={args.model}, "
        f"fallback={args.fallback_model}, workers={args.workers}...",
        flush=True,
    )

    results: list[dict[str, Any]] = []
    failures: list[tuple[str, str]] = []

    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.workers)) as pool:
        future_map = {
            pool.submit(process_one, spec, api_key, args.model, args.fallback_model): spec
            for spec in specs
        }
        for fut in concurrent.futures.as_completed(future_map):
            spec = future_map[fut]
            try:
                res = fut.result()
                results.append(res)
                cov = res["cell_coverages"]
                print(
                    f"[OK] {res['sheet_id']}.webp | model={res['model_used']} | "
                    f"raw={res['raw_size'][0]}x{res['raw_size'][1]} -> 1024x1024 | "
                    f"{res['size_kb']} KB | {res['elapsed_sec']}s | "
                    f"border_max_before={res['max_border_luma_before']} | "
                    f"cov=[{min(cov):.2f}..{max(cov):.2f}]",
                    flush=True,
                )
            except Exception as exc:
                failures.append((spec.sheet_id, str(exc)))
                print(f"[FAIL] {spec.sheet_id}: {exc}", file=sys.stderr, flush=True)

    if failures:
        print(f"\n{len(failures)} sheet(s) failed.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
