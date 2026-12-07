#!/usr/bin/env python3
"""Generate the remaining 28 Tier-3 Ultimate Bespoke 4x4 Flipbook Sprite Sheets (Lane 3B).

Generates 28 1024x1024 RGB WebP sprite sheets (4x4 grid = 16 sequential 256x256 frames)
on pure pitch-black (#000000) under `assets/vfx/flipbooks/t3_<art_id>.webp` via
`models/gemini-3-pro-image`, with strict automated raw + processed QC (up to 2 automatic
retries per failed sheet) and a Frame-8 peak climax contact sheet at
`build/vfx-sfx-staging/tierc_lane3_contact.png`.

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/gen_tierc_t3b_flipbooks.py --workers 3
  python -I tools/asset-pipeline/vfx/gen_tierc_t3b_flipbooks.py --only quarry-offering the-lake-shows-the-moon
  python -I tools/asset-pipeline/vfx/gen_tierc_t3b_flipbooks.py --force --workers 3
  python -I tools/asset-pipeline/vfx/gen_tierc_t3b_flipbooks.py --contact-only
"""

from __future__ import annotations

import argparse
import concurrent.futures
import io
import json
import random
import sys
import threading
import time
from dataclasses import dataclass, replace
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageFont

# Reuse verified 4x4 flipbook specs, prompt builder, post-processing, and key loader.
sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_test_flipbooks import (  # noqa: E402
    CELL_SIZE,
    GRID_COLS,
    GRID_ROWS,
    OUT_DIR,
    PRIMARY_MODEL,
    REPO_ROOT,
    SHEET_SIZE,
    WEBP_QUALITY,
    FlipbookSpec,
    _call_model_once,
    build_flipbook_prompt,
    postprocess_flipbook,
    process_one,  # noqa: F401 - re-exported for shared pipeline compatibility
    read_gemini_api_key,
)

STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging"
CONTACT_SHEET_PATH = STAGING_DIR / "tierc_lane3_contact.png"
QC_REPORT_PATH = STAGING_DIR / "tierc_lane3_qc_report.json"

# Strict Automated Flipbook QC Thresholds
QC_MAX_SEAM_LUMA = 28.0
QC_MAX_F16_MEAN = 10.0
QC_MAX_F16_P99 = 65.0
QC_MIN_CLIMAX_OVER_F1 = 1.8
QC_MIN_CLIMAX_OVER_F16 = 2.0
QC_MIN_CLIMAX_ABS = 5.0
QC_MIN_INTERFRAME_DIFF = 2.5
QC_MAX_BORDER_RING_LUMA = 18.0
QC_MAX_SINGLE_CELL_RING_LUMA = 38.0
QC_BORDER_RING_PX = 6

# Thread-safe request pacer to stay smoothly within Gemini 3 Pro Image RPM limits
_PACE_LOCK = threading.Lock()
_NEXT_REQUEST_TS = 0.0
MIN_REQUEST_INTERVAL_SEC = 6.5

MANDATORY_EXTRA_RULES = (
    "MANDATORY STRICT RULES: Float all 16 sequential VFX stages freely inside one continuous, seamless "
    "100% pure solid pitch-black (#000000) outer-space void — ZERO dividing lines, ZERO drawn panels, "
    "ZERO frames, ZERO borders, ZERO boxes, ZERO tiles, ZERO checkerboards, ZERO text, ZERO numbers, "
    "ZERO Chinese/Vietnamese/English characters, ZERO watermarks. "
    "Keep generous wide pure pitch-black margin around EVERY stage (draw each glowing effect compactly "
    "inside the inner 72% of its invisible square slot so no glow ever touches an adjacent slot). "
    "Smooth 16-frame progression: tiny faint ignition spark (Frame 1) -> gradual painterly buildup "
    "(Frames 2-6) -> explosive Song-Ming painterly climax (Frames 7-10) -> clean dissipation (Frames 11-15) -> "
    "near-total pure pitch-black (Frame 16)."
)


def _spec(
    art_id: str,
    title: str,
    art_description: str,
    row1: str,
    row2: str,
    row3: str,
    row4: str,
    palette_and_style: str,
    extra: str = "",
) -> FlipbookSpec:
    """Create a FlipbookSpec for `t3_<art_id>` with mandatory QC prompt rules attached."""
    combined_extra = f"{MANDATORY_EXTRA_RULES} {extra}".strip()
    return FlipbookSpec(
        sheet_id=f"t3_{art_id}",
        title=title,
        art_description=art_description,
        row1_frames=row1,
        row2_frames=row2,
        row3_frames=row3,
        row4_frames=row4,
        palette_and_style=palette_and_style,
        extra_rules=combined_extra,
    )


TIERC_T3B_SPECS: tuple[FlipbookSpec, ...] = (
    # 29. quarry-offering
    _spec(
        art_id="quarry-offering",
        title="Quarry Offering — Deep-Vein Ochre Monolith Sundering",
        art_description=(
            "An ancient deep-vein basalt quarry offering ritual painted on pure pitch-black: glowing burnished "
            "ochre-bronze (#B6702F) and warm sandstone-gold (#E4B374) earth veins surge upward into a fractured "
            "floating quarry monolith slab laced with crimson-amber sacrifice seams, erupting at climax into a "
            "sundering earth-gold shockwave of flying granite wedges and healing amber motes, then crumbling cleanly."
        ),
        row1=(
            "Frame 1: tiny faint glowing burnished-ochre earth spark at lower center on pure solid pitch-black; "
            "Frame 2: narrow jagged sandstone-gold fracture lines creeping upward from the center point; "
            "Frame 3: glowing ochre-bronze mineral veins coalescing into the jagged base of a rising quarry monolith; "
            "Frame 4: rough-hewn dark stone quarry pillar rim-lit in vivid amber-ochre emerging upright at center."
        ),
        row2=(
            "Frame 5: deep crimson-amber offering veins blazing intensely along the monolith's carved stone cracks; "
            "Frame 6: surging concentric rings of molten ochre-gold earth qi wrapping tightly around the cracking slab; "
            "Frame 7: quarry monolith splitting wide with blinding warm sandstone-gold light pouring from its core; "
            "Frame 8: PEAK CLIMAX — cataclysmic sundering burst of blazing ochre-gold earth shockwaves, glowing rock shards, and rising healing gold sparks."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — radiant golden-ochre seismic dome expanding smoothly with suspended glowing quarry wedges and warm amber fire-dust; "
            "Frame 10: sundering shockwave cresting as fractured luminous sandstone slabs tumble outward and begin dissolving; "
            "Frame 11: glowing ochre stone shards breaking apart into drifting warm sandstone-gold dust ribbons; "
            "Frame 12: softening rings of amber earth-motes and delicate glowing ochre mineral embers floating upward."
        ),
        row4=(
            "Frame 13: scattered dimming burnished-ochre rock embers and warm golden vitality sparks dispersing on pure black; "
            "Frame 14: sparse tiny amber-gold mineral specks fading gently on pure black; "
            "Frame 15: faint dying sandstone-gold dust pinpoints nearly vanished on pure black; "
            "Frame 16: almost completely pure solid pitch-black with only two tiny fading warm amber pinpoints."
        ),
        palette_and_style=(
            "Song-Ming Chinese painterly xianxia earth-combat VFX on pure pitch-black (#000000): burnished quarry "
            "ochre-bronze (#B6702F), luminous sandstone-gold (#E4B374), subtle deep crimson-amber offering veins, "
            "textured rock-brushwork edges glowing sharply against pitch-black."
        ),
    ),
    # 30. rain-on-the-withered-lotus
    _spec(
        art_id="rain-on-the-withered-lotus",
        title="Rain on the Withered Lotus — Autumn Raindrop Acoustic Foresight",
        art_description=(
            "A serene poetic Song-Ming painting on pure pitch-black of luminous twilight cobalt rain (#3476E4) and "
            "moonlit raindrop silver (#79AEEF) falling onto a curling luminous withered autumn lotus leaf, each drop "
            "blooming into crisp concentric acoustic water-ripple echoes and shimmering silver foresight rings before fading."
        ),
        row1=(
            "Frame 1: tiny faint glowing silver-azure raindrop glint hovering near upper center on pure solid pitch-black; "
            "Frame 2: single luminous moonlit-cerulean raindrop streaking gracefully down toward a faint curling lotus-leaf rim; "
            "Frame 3: raindrop touching the glowing cobalt-silver outline of a cupped autumn lotus leaf, sparking a tiny ripple; "
            "Frame 4: slender silver-blue autumn rain threads descending onto the luminous lotus leaf, raising delicate water beads."
        ),
        row2=(
            "Frame 5: crisp concentric moonlit-azure acoustic ripple rings blooming outward from raindrops striking the leaf; "
            "Frame 6: curling withered lotus leaf glowing brightly in translucent cobalt and pearl-silver as multiple ripples overlap; "
            "Frame 7: shimmering curtain of slanted silver-blue rain threads and radiant foresight echo-rings harmonizing around the leaf; "
            "Frame 8: PEAK CLIMAX — breathtaking poetic burst of glowing cobalt-silver concentric raindrop echo rings radiating from the luminous curled autumn lotus leaf amid pearlescent rain spray."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — resonant silver-azure water-echo rings pulsing softly with delicate flying raindrop pearls and misty cobalt trails; "
            "Frame 10: autumn rainfall slowing as the concentric acoustic rings widen gracefully and turn ethereal; "
            "Frame 11: luminous lotus-leaf contour dissolving gently into drifting silver-blue rain mist and floating droplets; "
            "Frame 12: softening arcs of moonlit cerulean ripple echoes and delicate falling raindrop sparkles."
        ),
        row4=(
            "Frame 13: scattered dimming silver-azure rain droplets and wispy twilight-blue mist fading on pure black; "
            "Frame 14: sparse tiny moonlit cerulean dew specks drifting downward on pure black; "
            "Frame 15: faint fading pale-silver water pinpoints nearly gone on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two barely visible tiny raindrop glints."
        ),
        palette_and_style=(
            "Song-Ming Chinese poetic xianxia water-foresight VFX on pure pitch-black (#000000): luminous deep rain "
            "cobalt (#3476E4), moonlit cerulean-silver (#79AEEF), pearlescent raindrop highlights, graceful fine-brush "
            "ink-and-glow autumn lotus leaf contours glowing crisply against pitch-black."
        ),
    ),
    # 31. returning-light
    _spec(
        art_id="returning-light",
        title="Returning Light — Emerald Mirror-Orb Vitality Reflection",
        art_description=(
            "A compact centered emerald-jade (#2DC48C) and spring-mint (#85E5BC) healing light-medallion floating "
            "inside a wide pure pitch-black margin: delicate jade wisps spiral inward into a small glowing emerald "
            "mirror-orb, then bloom outward into compact luminous emerald-mint lotus-rays and floating jade leaves "
            "contained cleanly inside the inner 65% of each cell before fading gently to pitch-black."
        ),
        row1=(
            "Frame 1: tiny faint glowing emerald-mint light pinpoint dead-center on pure solid pitch-black; "
            "Frame 2: three small delicate emerald-jade light wisps curling gently inward near center; "
            "Frame 3: compact swirling spring-mint vitality ribbons converging into a small glowing circular jade mirror core; "
            "Frame 4: luminous emerald orb brightening at center as gathered light-petals fold smoothly into its compact mirror ring."
        ),
        row2=(
            "Frame 5: stored jade radiance intensifying inside the centered mirror-orb with tight golden-mint halo ripples; "
            "Frame 6: emerald mirror-orb reversing its flow, pulsing outward with a compact luminous ring of spring-mint light; "
            "Frame 7: compact radiant sunburst of short translucent emerald-jade rays and pearl-mint petals blooming within the inner 65% of the cell; "
            "Frame 8: PEAK CLIMAX — compact radiant emerald-jade mirror-halo blossom with short luminous mint vitality rays and rising glowing jade leaves centered cleanly inside a wide pitch-black border."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — compact luminous emerald and spring-mint healing aura pulsing warmly with swirling jade leaf-silhouettes and bright dew motes well inside the cell center; "
            "Frame 10: jade rays shortening and parting into gentle upward-drifting emerald light ribbons; "
            "Frame 11: central mirror-orb dissolving into small swirling translucent jade petals and sparkling mint dust; "
            "Frame 12: delicate floating emerald-jade wisps and gentle healing light motes contracting and fading."
        ),
        row4=(
            "Frame 13: scattered dimming spring-mint sparkles and soft fading emerald wisps near center on pure black; "
            "Frame 14: sparse tiny translucent jade light specks fading on pure black; "
            "Frame 15: faint dying mint-emerald dust pinpoints nearly gone on pure black; "
            "Frame 16: 99% pure solid pitch-black with only two tiny barely visible pale-mint pinpoints."
        ),
        palette_and_style=(
            "Song-Ming Chinese painterly xianxia wood-healing VFX on pure pitch-black (#000000): radiant translucent "
            "emerald-jade (#2DC48C), luminous spring-mint highlights (#85E5BC), soft pearlescent ivory sunbeam cores, "
            "serene restorative brushwork floating compactly inside wide pitch-black margins."
        ),
        extra="Keep EVERY ray, petal, and aura strictly compact inside the inner 65% of each cell — NEVER let sunbeams or glow reach any cell edge.",
    ),
    # 32. shattering-mantle
    _spec(
        art_id="shattering-mantle",
        title="Shattering Mantle — Crystalline Glacial Armor Carapace Burst",
        art_description=(
            "Faceted hexagonal crystalline glacial-ice armor plates (#5EC5E4, #ADE8F0) locking together into a radiant "
            "dome-like frost mantle shield at center, overcharging along glowing fracture veins until it explodes "
            "outward in a razor-sharp avalanche of glittering ice-armor splinters and frost mist on pure pitch-black."
        ),
        row1=(
            "Frame 1: tiny glittering frost-diamond crystal spark at center on pure solid pitch-black; "
            "Frame 2: small cluster of three faceted glacial-cyan ice-armor scales crystallizing around center; "
            "Frame 3: overlapping translucent glacier-blue hexagonal ice plates interlocking outward into a curved mantle; "
            "Frame 4: full faceted glacial-cyan ice-armor shield dome gleaming with crisp white-aqua crystalline ridges."
        ),
        row2=(
            "Frame 5: luminous frost-armor mantle thickening with sharp crystalline shoulder-fins and swirling cold mist; "
            "Frame 6: blinding white-aqua pressure cracks spiderwebbing rapidly across every facet of the ice mantle; "
            "Frame 7: overcharged glacial-ice carapace flaring intensely from within right at the instant of rupture; "
            "Frame 8: PEAK CLIMAX — explosive radial shatter of the entire crystalline ice mantle into dozens of razor-sharp glittering cyan-white armor plates and a blazing frost shockwave ring."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — flying razor-edged glacier-cyan ice-armor shards hurtling outward amid billowing pearlescent frost mist and bright diamond sparkles; "
            "Frame 10: tumbling jagged frost-crystal splinters separating wider as the icy shockwave ring dims; "
            "Frame 11: smaller glittering cyan-aqua ice fragments dissolving into wispy cold snow-vapor streaks; "
            "Frame 12: delicate swirling frost mist and scattered luminous pale-cyan ice crystals dispersing."
        ),
        row4=(
            "Frame 13: sparse dimming glacial-blue crystal splinters and thin cold mist wisps fading on pure black; "
            "Frame 14: tiny glittering frost-white ice dust specks drifting outward on pure black; "
            "Frame 15: faint dying pale-aqua sparkle pinpoints nearly vanished on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading icy glints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia frost-ward VFX on pure pitch-black (#000000): vivid glacial cyan-ice "
            "(#5EC5E4), crystalline diamond-aqua highlights (#ADE8F0), sharp specular white-ice facet edges, "
            "crisp shattering geometry against pure pitch-black."
        ),
    ),
    # 33. sleet-volley
    _spec(
        art_id="sleet-volley",
        title="Sleet Volley — Five-Needle Crystalline Icicle Arrow Barrage",
        art_description=(
            "Five razor-sharp translucent crystalline icicle arrows (#5FBFE4, #B3E3EF) condensing in a sleek fanned "
            "crescent volley and shooting diagonally across the center with sparkling snow-wind wakes, bursting into "
            "a crisp sleet-crystal impact starburst and dissolving into swirling snow-needle glints on pure pitch-black."
        ),
        row1=(
            "Frame 1: tiny sparkling frost-cyan condensation glint near lower-left of center on pure solid pitch-black; "
            "Frame 2: five miniature glowing ice-azure needle tips materializing in a tight fanned arc; "
            "Frame 3: five sleek faceted crystalline icicle arrows elongating sharply with frosty trailing mist; "
            "Frame 4: five blazing ice-cyan icicle arrows accelerating diagonally upward-right in tight arrow formation."
        ),
        row2=(
            "Frame 5: five razor icicle arrows streaking swiftly through center leaving luminous swirling sleet-wind trails; "
            "Frame 6: tight volley converging on a brilliant white-cyan impact point with crackling frost arcs; "
            "Frame 7: explosive multi-point crystalline impact as all five icicles strike in unison with jagged frost flares; "
            "Frame 8: PEAK CLIMAX — dazzling radial sleet-arrow starburst of blazing glacier-cyan crystal needles, flying snow-petals, and crisp white-aqua velocity streaks."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — secondary burst of shimmering ice-crystal needle splinters and swirling sleet mist radiating brightly; "
            "Frame 10: frost starburst expanding and breaking into fluttering luminous ice slivers and icy vapor; "
            "Frame 11: dispersing streaks of pale-cyan snow needles and translucent frosty wind curls; "
            "Frame 12: gentle flurry of dimming glacier-blue sleet crystals and tiny sparkling frost motes."
        ),
        row4=(
            "Frame 13: scattered fading pale-aqua icicle flecks and wispy snow mist drifting on pure black; "
            "Frame 14: sparse tiny crystalline white-blue sleet specks dimming on pure black; "
            "Frame 15: faint dying frost-cyan sparkle pinpoints nearly gone on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading icy pinpoints."
        ),
        palette_and_style=(
            "Crisp Song-Ming painterly xianxia ice-projectile VFX on pure pitch-black (#000000): frost-sleet azure "
            "(#5FBFE4), luminous crystalline snow-needle white-cyan (#B3E3EF), razor-sharp ice streaks and delicate "
            "painted snow-mist trails popping vividly against pitch-black."
        ),
    ),
    # 34. soul-song-seal-ledger-stamp
    _spec(
        art_id="soul-song-seal-ledger-stamp",
        title="Ledger Stamp — Imperial Antique-Brass Soul-Jade Seal Impact",
        art_description=(
            "A majestic square ceremonial Daoist official seal frame (strictly abstract geometric cloud-fretwork and "
            "concentric square borders ONLY — ZERO readable text or characters!) forged in antique parchment-brass "
            "(#B6A179) and luminous bone-ivory (#E3D4B5), plunging heavily downward to stamp a blazing shockwave "
            "imprint with trailing ethereal spirit-scroll ribbons, then fading cleanly to pure pitch-black."
        ),
        row1=(
            "Frame 1: tiny faint glowing antique-ivory spirit pinpoint near upper center on pure solid pitch-black; "
            "Frame 2: glowing square corner-brackets of antique brass light outlining an emerging ceremonial seal above center; "
            "Frame 3: ornate abstract geometric square soul-seal frame materializing cleanly in warm parchment-gold and ivory; "
            "Frame 4: luminous antique-brass geometric seal growing heavy and descending swiftly with vertical spirit-wind streaks."
        ),
        row2=(
            "Frame 5: ceremonial square seal slamming down onto center, igniting a sharp ivory-gold impact flash; "
            "Frame 6: blazing square-within-circle geometric fretwork imprint stamping outward with radiant shockwave bars; "
            "Frame 7: intense bone-ivory and antique-brass seal-energy flaring brightly with swirling spectral scroll-ribbons; "
            "Frame 8: PEAK CLIMAX — colossal blazing antique-brass and bone-ivory geometric fate-seal imprint radiating sharp square shockwaves, luminous filigree rings, and rising spirit embers."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — resonant brass-ivory seal stamp pulsing at full ceremonial brilliance with floating gilded dust motes; "
            "Frame 10: stamped geometric seal edges fracturing gently into curling translucent parchment-gold light wisps; "
            "Frame 11: ornate abstract seal bars dissolving upward into drifting ivory spirit-smoke and brass sparkles; "
            "Frame 12: softening remnants of glowing geometric corners and rising antique-gold embers."
        ),
        row4=(
            "Frame 13: scattered dimming parchment-gold embers and faint bone-ivory smoke wisps floating on pure black; "
            "Frame 14: sparse tiny antique-brass light specks drifting upward on pure black; "
            "Frame 15: faint dying warm-ivory dust pinpoints nearly vanished on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two barely visible tiny ivory pinpoints."
        ),
        palette_and_style=(
            "Song-Ming Chinese xianxia ceremonial artifact-seal VFX on pure pitch-black (#000000): antique "
            "parchment-brass (#B6A179), luminous bone-ivory spirit-jade (#E3D4B5), subtle cinnabar-gold core glints. "
            "Use ONLY abstract geometric fretwork, concentric squares, and cloud-scroll borders — STRICTLY ZERO readable "
            "Chinese characters, ZERO letters, ZERO numbers."
        ),
    ),
    # 35. soul-song-seal-thousand-string-dirge
    _spec(
        art_id="soul-song-seal-thousand-string-dirge",
        title="Thousand-String Dirge — Spectral Guqin Strings & Acoustic Soul Shockwave",
        art_description=(
            "Shimmering spectral orchid-violet (#C28BE4) and ghostly silver-lavender (#E7C2F0) guqin zither strings "
            "stretching taut horizontally across center on pure pitch-black, plucked into violent harmonic oscillation "
            "before snapping at climax into haunting concentric acoustic soul-shockwave ripples and amethyst-silver "
            "sound ribbons, then dissipating into phantom sparks."
        ),
        row1=(
            "Frame 1: tiny faint glowing lavender-silver pinpoint spark dead-center on pure solid pitch-black; "
            "Frame 2: single razor-thin horizontal spectral violet-silver guqin string lighting cleanly across center; "
            "Frame 3: five parallel taut shimmering orchid-violet zither strings materializing smoothly across the cell; "
            "Frame 4: radiant phantom pluck spark striking the center of the luminous spectral strings, bowing them taut."
        ),
        row2=(
            "Frame 5: all spectral lavender-violet strings vibrating fiercely in glowing standing sine-wave harmonics; "
            "Frame 6: shimmering concentric violet-silver acoustic sound rings rippling outward from the vibrating strings; "
            "Frame 7: overstrained guqin strings flaring blinding silver-lavender right as the central chords snap; "
            "Frame 8: PEAK CLIMAX — explosive chorus of snapping spectral violet-silver guqin strings curling like luminous whips amid huge cascading concentric orchid-violet acoustic shockwave rings."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — haunting swirling amethyst-violet and pearlescent-lavender sound-ribbons and layered acoustic rings resonating at peak brilliance; "
            "Frame 10: snapped glowing string filaments uncurling softly into floating spectral silk-like sound wisps; "
            "Frame 11: concentric violet acoustic rings expanding gently and breaking into shimmering silver-purple motes; "
            "Frame 12: delicate fading lavender harmonic arcs and drifting phantom violet sparkles."
        ),
        row4=(
            "Frame 13: scattered dimming orchid-violet acoustic wisps and ghostly silver sparks floating on pure black; "
            "Frame 14: sparse tiny pale-lavender spirit dust specks dispersing on pure black; "
            "Frame 15: faint dying violet-silver pinpoints nearly gone on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading pale-lavender pinpoints."
        ),
        palette_and_style=(
            "Haunting Song-Ming painterly xianxia soul-music VFX on pure pitch-black (#000000): luminous spectral "
            "orchid-violet (#C28BE4), ghostly silver-lavender (#E7C2F0), crisp vibrating string-light filaments and "
            "translucent acoustic wave brushwork against pure pitch-black."
        ),
    ),
    # 36. stilled-instant
    _spec(
        art_id="stilled-instant",
        title="Stilled Instant — Crystalline Frozen-Time Sundial Seal",
        art_description=(
            "A luminous circular crystalline frost-azure (#64C3E4) and pale ice-cyan (#A8E4EE) temporal sundial-seal "
            "with twelve geometric radial crystal ticks and frozen time-hands locking abruptly into total stillness, "
            "flashing with blinding prismatic ice-refraction rings and suspended diamond frost droplets at climax, "
            "then sublimating into cold sparkling dust on pure pitch-black."
        ),
        row1=(
            "Frame 1: tiny crisp pale-cyan crystalline light glint at exact center on pure solid pitch-black; "
            "Frame 2: slender glowing ice-azure geometric circle and two fine needle-like crystal pointers forming; "
            "Frame 3: circular frost-crystal sundial ring expanding smoothly with twelve abstract radial ice-shard ticks; "
            "Frame 4: luminous crystalline clock-like temporal ring rotating rapidly with trailing pale-cyan frost arcs."
        ),
        row2=(
            "Frame 5: two sharp white-ice crystal hands sweeping swiftly toward vertical alignment inside the frost dial; "
            "Frame 6: crystal dial abruptly snapping to a dead stop as razor-sharp ice spikes lock onto the outer rim; "
            "Frame 7: frozen temporal seal pulsing with blinding icy-white light as suspended crystalline droplets freeze mid-air; "
            "Frame 8: PEAK CLIMAX — dazzling frozen-time burst of crisp geometric ice-azure refraction rings, radiating crystalline needle beams, and glittering suspended diamond-frost shards."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — pristine glowing glacier-cyan temporal seal radiating intense crystalline star-flares and shimmering cold mist; "
            "Frame 10: frozen sundial ring cracking cleanly along delicate white-cyan fracture lines as time resumes; "
            "Frame 11: geometric frost-ring segments sublimating softly into drifting pale-cyan ice crystals and vapor; "
            "Frame 12: dissolving icy ring arcs and floating luminous diamond-frost motes dispersing gently."
        ),
        row4=(
            "Frame 13: scattered dimming frost-azure crystal glints and thin cold vapor wisps on pure black; "
            "Frame 14: sparse tiny pale-cyan crystalline specks drifting slowly on pure black; "
            "Frame 15: faint dying icy-white pinpoint sparkles nearly gone on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading pale-cyan pinpoints."
        ),
        palette_and_style=(
            "Crisp Song-Ming painterly xianxia frost-time VFX on pure pitch-black (#000000): luminous ice-azure "
            "(#64C3E4), pale frost-cyan (#A8E4EE), sharp diamond-white refraction glints. Use ONLY abstract geometric "
            "radial ticks and crystalline needles — STRICTLY ZERO Roman numerals, ZERO Arabic digits, ZERO text."
        ),
    ),
    # 37. stone-warden-call
    _spec(
        art_id="stone-warden-call",
        title="Stone Warden Call — Rising Amber-Runed Granite Cairn Guardian",
        art_description=(
            "Glowing terracotta-amber (#BD7A34) and gilded limestone-ochre (#E9BB7E) summoning rings igniting beneath "
            "rough-hewn floating granite cairn boulders that surge upward and lock into a towering abstract guardian "
            "stone-totem blazing with molten earth-seams, slamming downward in a heavy golden-amber seismic burst, "
            "then crumbling into drifting sandstone sparks on pure pitch-black."
        ),
        row1=(
            "Frame 1: tiny faint glowing terracotta-amber spark near lower center on pure solid pitch-black; "
            "Frame 2: small luminous elliptical amber-ochre summoning ring opening smoothly at lower center; "
            "Frame 3: three dark rough-hewn floating granite stones rim-lit in warm ochre lifting upward from the ring; "
            "Frame 4: stacked jagged granite cairn blocks assembling rapidly upward with glowing gilded-ochre bindings."
        ),
        row2=(
            "Frame 5: towering abstract stone-warden cairn silhouette locking tightly together with blazing amber core fissures; "
            "Frame 6: ancient granite warden totem surging with swirling terracotta-gold earth qi rings and rising pebbles; "
            "Frame 7: stone-warden totem flaring molten gold along its seams as it heaves upward to deliver a heavy slam; "
            "Frame 8: PEAK CLIMAX — tremendous seismic ground-slam shockwave exploding radially in blazing amber-ochre earth rings, luminous granite boulders, and golden dust plumes."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — powerful gilded-ochre earth tremor rings expanding brightly around the glowing guardian cairn silhouette amid flying amber embers; "
            "Frame 10: stone-warden cairn unbinding softly into suspended glowing sandstone chunks and drifting gold dust; "
            "Frame 11: luminous granite stones crumbling smoothly into swirling terracotta-amber earth-smoke ribbons; "
            "Frame 12: softening amber dust clouds and scattered glowing warm-ochre mineral sparks dispersing."
        ),
        row4=(
            "Frame 13: scattered dimming terracotta-amber stone embers and faint ochre dust wisps on pure black; "
            "Frame 14: sparse tiny gilded-sandstone spark specks drifting gently on pure black; "
            "Frame 15: faint dying warm-ochre dust pinpoints nearly gone on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading amber pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia earth-summon VFX on pure pitch-black (#000000): rich terracotta-amber "
            "(#BD7A34), luminous gilded limestone-ochre (#E9BB7E), dark carved stone facets fiercely rim-lit in warm "
            "amber-gold against pure pitch-black."
        ),
    ),
    # 38. storm-bank
    _spec(
        art_id="storm-bank",
        title="Storm Bank — Triple-Charge Amethyst Thunderhead Discharge",
        art_description=(
            "A compact brooding Song-Ming spirit stormcloud bank rimmed in electric amethyst-violet (#9D60D3) and "
            "arc-lavender (#D8B0EB) charging internally with restless static flashes until three simultaneous jagged "
            "forked lightning bolts erupt in a dazzling triple discharge burst, then snapping apart into fading sparks."
        ),
        row1=(
            "Frame 1: tiny flickering electric-lavender static spark near upper center on pure solid pitch-black; "
            "Frame 2: small swirling dark storm-vapor wisp rim-lit in amethyst-violet gathering at upper center; "
            "Frame 3: compact stylized thundercloud bank swelling with internal flickering purple-white plasma glints; "
            "Frame 4: dense rolling storm-bank glowing intensely along its curled cloud edges as three bright charge nodes ignite."
        ),
        row2=(
            "Frame 5: first sharp forked lavender-white lightning bolt leaping down from the left edge of the storm-bank; "
            "Frame 6: second fierce amethyst-violet lightning bolt firing from the right while the storm-bank crackles wildly; "
            "Frame 7: all three charged lightning channels converging simultaneously with blinding white-violet plasma arcs; "
            "Frame 8: PEAK CLIMAX — thunderous triple-bolt lightning barrage blazing out of the electrified amethyst storm-bank with jagged branching forks and radiant lavender shockwaves."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — roaring amethyst-violet and white-lavender electric web pulsing at peak discharge with flying static sparks; "
            "Frame 10: triple thunderbolts fracturing into writhing disconnected purple-white lightning tendrils as the storm-bank thins; "
            "Frame 11: electrified cloud wisps unwinding into delicate violet vapor curls and flickering static filaments; "
            "Frame 12: dimming amethyst-lavender spark arcs and fading storm-vapor tendrils dispersing on pure black."
        ),
        row4=(
            "Frame 13: scattered fading purple-violet static crackles and tiny lavender sparks floating on pure black; "
            "Frame 14: sparse tiny glowing lilac-white electric dots dimming on pure black; "
            "Frame 15: faint dying violet static pinpoints nearly vanished on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading pale-lavender pinpoints."
        ),
        palette_and_style=(
            "High-contrast Song-Ming painterly xianxia thunder VFX on pure pitch-black (#000000): vivid storm-amethyst "
            "violet (#9D60D3), electric arc-lavender white (#D8B0EB), crisp jagged forked lightning bolts and rim-lit "
            "stylized auspicious storm-cloud brushwork popping sharply against pitch-black."
        ),
    ),
    # 39. stormcloud-familiar
    _spec(
        art_id="stormcloud-familiar",
        title="Stormcloud Familiar — Coiling Spirit-Cloud Lightning Wisp",
        art_description=(
            "Swirling Song-Ming ruyi-scroll thunderclouds coalescing into a lively luminous spirit-cloud familiar "
            "silhouette (stylized glowing swirling cloud-spirit tail and electric whisker-arcs in #AC63E4 and #D8A3EE), "
            "coiling dynamically around center while crackling with playful forked lightning ribbons at climax, "
            "then dissolving smoothly into lilac static motes on pure pitch-black."
        ),
        row1=(
            "Frame 1: tiny luminous lilac-violet spark curling slightly at center on pure solid pitch-black; "
            "Frame 2: graceful S-curved wisp of glowing thunder-purple cloud vapor swirling into motion; "
            "Frame 3: swirling Song-Ming ruyi cloud curls forming a spirited glowing orb-like cloud familiar with trailing tail; "
            "Frame 4: luminous purple-lilac stormcloud familiar coiling tightly with tiny crackling white-violet electric whiskers."
        ),
        row2=(
            "Frame 5: lively glowing stormcloud spirit swooping in a tight energetic spiral leaving bright violet lightning trails; "
            "Frame 6: spirit-cloud familiar flaring vividly with layered swirling ruyi-cloud plumes and dancing mini-thunderbolts; "
            "Frame 7: crackling electric purple-lilac vortex accelerating around the spirited glowing cloud-wisp core; "
            "Frame 8: PEAK CLIMAX — radiant swirling thunder-purple and electric-lilac stormcloud familiar bursting with playful forked lightning arcs, luminous cloud-scroll spirals, and bright static sparks."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — vibrant coiling cloud-spirit vortex pulsing with electric lilac-white lightning loops and glowing mist plumes; "
            "Frame 10: stormcloud familiar uncurling smoothly outward into graceful trailing purple vapor ribbons; "
            "Frame 11: glowing ruyi cloud curls thinning into airy violet mist rings and delicate flickering static sparks; "
            "Frame 12: wispy translucent thunder-purple cloud trails and drifting lilac sparks dispersing cleanly."
        ),
        row4=(
            "Frame 13: scattered dimming lilac-purple static motes and faint cloud-mist curls on pure black; "
            "Frame 14: sparse tiny pale-violet electric specks floating outward on pure black; "
            "Frame 15: faint dying lilac spark pinpoints nearly gone on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading pale-violet pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia spirit-summon VFX on pure pitch-black (#000000): luminous thunder-purple "
            "(#AC63E4), electric lilac-white (#D8A3EE), silky stylized Chinese ruyi cloud-scroll brushwork interlaced "
            "with crisp glowing lightning filaments against pitch-black."
        ),
    ),
    # 40. ten-thousand-pines-answer
    _spec(
        art_id="ten-thousand-pines-answer",
        title="Ten Thousand Pines Answer — Swirling Emerald Pine-Needle Vitality Waves",
        art_description=(
            "Swirling concentric wind-waves of luminous ancient emerald-pine needles (#2DA97A) and radiant jade-mint "
            "vitality ribbons (#88DDBA) surging outward like ten thousand mountain pines answering in chorus, "
            "cresting at climax in a lush spiraling emerald-jade vitality cyclone brimming with glowing pine-needle "
            "darts and warm jade dew motes, then settling softly into pitch-black."
        ),
        row1=(
            "Frame 1: tiny faint glowing pine-emerald spark at center on pure solid pitch-black; "
            "Frame 2: small graceful swirl of luminous jade-mint forest wind carrying a few glowing pine needles; "
            "Frame 3: twin curved emerald-jade wind ribbons spiraling outward with fanned clusters of glowing pine needles; "
            "Frame 4: expanding concentric wave of luminous ancient pine-emerald vitality currents and shimmering needle darts."
        ),
        row2=(
            "Frame 5: lush multi-layered emerald-jade wind waves spiraling faster with swirling tufts of glowing pine needles; "
            "Frame 6: radiant mountain-pine vitality vortex rising with silky jade-mint qi ribbons and bright healing dew sparks; "
            "Frame 7: resonant forest-emerald wind rings expanding vigorously with hundreds of crisp glowing pine-needle streaks; "
            "Frame 8: PEAK CLIMAX — magnificent swirling emerald-pine and jade-mint vitality cyclone bursting with luminous fanned pine-needle waves, radiant forest-qi rings, and shimmering jade dew."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — verdant glowing emerald-jade wind-song waves pulsing at full harmonic vitality with sparkling mint-gold highlights; "
            "Frame 10: swirling pine-needle cyclone widening softly as emerald wind ribbons loosen into graceful arcs; "
            "Frame 11: glowing pine-needle darts drifting outward and upward in gentle emerald mist currents; "
            "Frame 12: softening jade-mint wind wisps and scattered floating luminous pine needles dispersing."
        ),
        row4=(
            "Frame 13: scattered dimming emerald-pine needles and pale jade dew sparks floating on pure black; "
            "Frame 14: sparse tiny glowing jade-mint forest motes drifting gently on pure black; "
            "Frame 15: faint dying emerald-mint pinpoints nearly vanished on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading pale-jade pinpoints."
        ),
        palette_and_style=(
            "Song-Ming Chinese landscape-painterly xianxia wood-vitality VFX on pure pitch-black (#000000): rich "
            "ancient pine-emerald (#2DA97A), luminous jade-mint vitality highlights (#88DDBA), crisp painted clusters "
            "of pine needles sweeping inside silky glowing forest-wind brushwork against pitch-black."
        ),
    ),
    # 41. the-lake-shows-the-moon
    _spec(
        art_id="the-lake-shows-the-moon",
        title="The Lake Shows the Moon — Moonlit Silver-Jade Water Reflection & Crescent Rings",
        art_description=(
            "A serene poetic moonlit lake-mirror reflection on pure pitch-black: tranquil sapphire-cerulean (#357FE5) "
            "and luminous moon-silver (#80BEF0) water ripples bloom around a glowing pearlescent moon reflection at "
            "center, rising into luminous concentric crescent mirror-rings and a serene reflective ward halo at climax, "
            "then calming softly back into pitch-black."
        ),
        row1=(
            "Frame 1: tiny faint glowing moon-silver pinpoint shimmer at center on pure solid pitch-black; "
            "Frame 2: delicate slender luminous pearlescent crescent-moon reflection emerging on a tiny dark water ripple; "
            "Frame 3: serene concentric moonlit-sapphire water ripples expanding gently around the glowing reflected moon; "
            "Frame 4: luminous silver-azure moon reflection brightening into a full mirror-disk cradled by crisp water rings."
        ),
        row2=(
            "Frame 5: translucent sapphire-silver mirror-water ripples layering wider as pearlescent moonlight mist rises softly; "
            "Frame 6: twin luminous crescent-moon arcs arching upward symmetrically from the glowing lake-mirror surface; "
            "Frame 7: radiant still-water mirror stance dome crystallizing in moonlit azure ripples and pearlescent crescents; "
            "Frame 8: PEAK CLIMAX — breathtaking poetic bloom of luminous moonlit silver-azure concentric water-mirror rings, radiant pearlescent crescent halos, and shimmering lake-dew sparkles."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — serene glowing moon-on-water mirror rings pulsing softly with pearlescent silver-blue radiance and delicate floating droplets; "
            "Frame 10: outer sapphire water-ripple rings widening gracefully and turning silky translucent; "
            "Frame 11: luminous crescent moon reflections dissolving gently into shimmering moonlit mist and calm ripples; "
            "Frame 12: faint overlapping silver-azure water-ripple arcs and drifting moonlight motes fading smoothly."
        ),
        row4=(
            "Frame 13: scattered dimming moon-silver water glints and thin sapphire mist wisps on pure black; "
            "Frame 14: sparse tiny pearlescent azure moonlight specks drifting quietly on pure black; "
            "Frame 15: faint dying pale-silver water pinpoints nearly vanished on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two barely visible tiny moonlight glints."
        ),
        palette_and_style=(
            "Poetic Song-Ming painterly xianxia water-mirror VFX on pure pitch-black (#000000): tranquil moonlit "
            "lake sapphire (#357FE5), luminous moon-silver azure (#80BEF0), glowing pearlescent ivory-silver crescent "
            "highlights, silky water-ripple brushwork with serene clarity against pitch-black."
        ),
    ),
    # 42. the-night-is-long
    _spec(
        art_id="the-night-is-long",
        title="The Night Is Long — Endless Midnight-Indigo Rain Curtain Formation",
        art_description=(
            "A moody, lyrical Song-Ming nocturnal rain formation on pure pitch-black: slender slanted threads of "
            "luminous midnight-indigo (#2F59CE) and moonlit periwinkle-silver (#7594E7) night rain descend smoothly "
            "into a glowing circular mist-basin, raising ethereal shimmering rain-mist curtains and spiritual recovery "
            "motes at climax before fading quietly into night."
        ),
        row1=(
            "Frame 1: tiny faint glowing periwinkle-silver raindrop spark near upper center on pure solid pitch-black; "
            "Frame 2: three delicate slanted luminous indigo-silver rain threads falling softly through upper center; "
            "Frame 3: fine curtain of midnight-blue rain threads descending onto a small glowing elliptical ripple-ring below; "
            "Frame 4: expanding circular night-rain formation ring brimming with rising periwinkle mist and falling rain streaks."
        ),
        row2=(
            "Frame 5: rhythmic slanted sheets of luminous midnight-indigo and silver rain weaving a serene dome of mist; "
            "Frame 6: glowing concentric ripple rings multiplying on the rain-basin as cool periwinkle spirit-motes drift upward; "
            "Frame 7: rich nocturnal rain-curtain deepening with glowing indigo mist curtains and abundant shimmering raindrops; "
            "Frame 8: PEAK CLIMAX — atmospheric full nocturnal rain-formation field glowing with dense luminous periwinkle-silver rain threads, swirling midnight-indigo mist rings, and rising spiritual dewlight."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — enduring poetic night-rain curtain pulsing softly with luminous cobalt-indigo ripples and rising pearlescent spirit-motes; "
            "Frame 10: rainfall gently easing as the circular mist-basin widens and turns delicate translucent indigo; "
            "Frame 11: slanted silver-blue rain streaks thinning into drifting nocturnal mist ribbons and soft water beads; "
            "Frame 12: quiet lingering indigo mist-wisps and sparse falling periwinkle raindrops fading smoothly."
        ),
        row4=(
            "Frame 13: scattered dimming midnight-blue mist wisps and tiny silver-periwinkle droplets on pure black; "
            "Frame 14: sparse tiny moonlit indigo dew specks drifting softly on pure black; "
            "Frame 15: faint dying pale-periwinkle pinpoints nearly vanished on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading pale-blue pinpoints."
        ),
        palette_and_style=(
            "Atmospheric Song-Ming painterly xianxia nocturnal water VFX on pure pitch-black (#000000): luminous "
            "midnight-indigo rain blue (#2F59CE), moonlit periwinkle-silver (#7594E7), delicate slanted rain-thread "
            "brushstrokes and glowing misty halos clearly visible against pure pitch-black."
        ),
    ),
    # 43. the-pivot-does-not-turn
    _spec(
        art_id="the-pivot-does-not-turn",
        title="The Pivot Does Not Turn — Unmoving Golden Axis & Orbiting Blade-Rings",
        art_description=(
            "An immovable luminous octagonal antique-gold and burnished bronze-ochre (#C97E2E, #EEB96B) celestial "
            "pivot-axis fixed dead-center on pure pitch-black, while concentric geometric astrolabe rings and sharp "
            "orbiting golden blade-arcs revolve swiftly around the rock-steady motionless core at climax, then slow "
            "and dissolve cleanly into warm bronze sparks."
        ),
        row1=(
            "Frame 1: tiny crisp glowing antique-gold octagonal pinpoint fixed dead-center on pure solid pitch-black; "
            "Frame 2: solid luminous bronze-gold octagonal pivot-hub crystallizing motionless at the exact center; "
            "Frame 3: slender glowing antique-gold circular orbit track appearing cleanly around the still central pivot; "
            "Frame 4: four sleek curved gilded-bronze blade-arcs igniting along the orbit track and beginning to revolve."
        ),
        row2=(
            "Frame 5: outer concentric geometric astrolabe ring and sharp orbiting golden blade-arcs accelerating smoothly while the center pivot remains utterly still; "
            "Frame 6: double counter-rotating luminous bronze-ochre rings and bright orbiting blade-trails spinning swiftly around the fixed hub; "
            "Frame 7: radiant gilded-gold orbiting blades carving glowing concentric weight-rings around the blazing immovable center axis; "
            "Frame 8: PEAK CLIMAX — dazzling imperial bronze-ochre and antique-gold celestial pivot formation with blazing motionless center hub, razor-bright orbiting blade-arcs, and crisp concentric astrolabe geometry."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — high-speed orbiting golden blade-rings pulsing intensely around the unmoving luminous octagonal axis with trailing gilded sparks; "
            "Frame 10: orbiting blade-arcs decelerating gracefully as the outer bronze geometric rings begin breaking into arcs; "
            "Frame 11: concentric golden astrolabe rings dissolving into drifting gilded dust trails around the fading center hub; "
            "Frame 12: softening warm ochre-gold ring fragments and gentle embers swirling inward to rest."
        ),
        row4=(
            "Frame 13: scattered dimming burnished-bronze sparks and faint golden orbit-wisps on pure black; "
            "Frame 14: sparse tiny antique-gold dust specks fading calmly on pure black; "
            "Frame 15: faint dying warm-ochre pinpoint at center nearly gone on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading golden pinpoints."
        ),
        palette_and_style=(
            "Precision Song-Ming xianxia geometric formation VFX on pure pitch-black (#000000): burnished bronze-ochre "
            "(#C97E2E), imperial antique-gold (#EEB96B), luminous pale-gold blade edges. Strictly orthographic flat "
            "concentric astrolabe geometry — ZERO text, ZERO Chinese characters, ZERO numbers."
        ),
    ),
    # 44. the-sunset-clouds-fly-with-the-lone-duck
    _spec(
        art_id="the-sunset-clouds-fly-with-the-lone-duck",
        title="The Sunset Clouds Fly with the Lone Duck — Compact Sunset-Amber Cloud Medallion & Soaring Silhouette",
        art_description=(
            "A compact floating Song-Ming circular cloud-medallion of blazing sunset-amber (#C17A2C) and gilded "
            "dusk-gold (#EAB765) auspicious cloud curls parting around a luminous soaring silhouette of a lone wild "
            "duck gliding upward inside the inner 65% of each cell on pure pitch-black with wide black margins "
            "around every cloud swirl, then dissolving softly into warm twilight gold wisps."
        ),
        row1=(
            "Frame 1: tiny warm sunset-gold ember glow dead-center on pure solid pitch-black; "
            "Frame 2: small compact curling swirl of luminous sunset-amber auspicious cloud forming at center; "
            "Frame 3: compact floating cluster of warm ochre and gilded dusk-gold auspicious clouds cradling a bright golden core; "
            "Frame 4: luminous glowing silhouette of a lone wild duck with outstretched wings taking flight from the center of the compact sunset cloud-wreath."
        ),
        row2=(
            "Frame 5: soaring golden-rimmed waterbird gliding upward inside a tight swirling ring of parting sunset-amber auspicious clouds; "
            "Frame 6: compact circular Song-Ming cloud-scroll wreath glowing in burnished sunset-ochre and honey-peach framing the ascending bird silhouette; "
            "Frame 7: radiant compact dusk-gold aura blooming around the soaring lone bird and coiled sunset clouds well inside the cell center; "
            "Frame 8: PEAK CLIMAX — compact luminous floating crest of blazing sunset-amber and gilded dusk-gold auspicious clouds parting gracefully around the glowing soaring lone duck silhouette trailed by sparkling sunset feathers inside a wide pitch-black margin."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — compact warm ochre-gold sunset cloud-wreath pulsing with gilded twilight radiance around the ascending luminous bird; "
            "Frame 10: soaring silhouette fading into golden mist while the compact sunset cloud curls tighten and soften; "
            "Frame 11: gilded auspicious cloud curls unraveling into delicate warm amber-gold dusk wisps and small floating feathers near center; "
            "Frame 12: gentle small sunset-ochre cloud wisps and delicate golden twilight sparkles fading."
        ),
        row4=(
            "Frame 13: scattered dimming warm amber-gold feather motes and tiny dusk-cloud wisps near center on pure black; "
            "Frame 14: sparse tiny gilded ochre sunset sparkles fading gently on pure black; "
            "Frame 15: faint dying warm-gold twilight pinpoints nearly gone on pure black; "
            "Frame 16: 99% pure solid pitch-black with only two tiny fading warm-gold pinpoints."
        ),
        palette_and_style=(
            "Masterpiece Song-Ming Chinese painterly xianxia VFX on pure pitch-black (#000000): blazing sunset-amber "
            "ochre (#C17A2C), radiant gilded dusk-gold (#EAB765), warm honey-peach cloud rim-light, compact circular "
            "floating auspicious cloud-wreath and graceful glowing soaring waterbird silhouette floating in wide black space."
        ),
        extra="CRITICAL FRAMING: Keep all clouds and glow strictly inside a compact floating cluster within the inner 65% of every cell — NEVER stretch clouds edge-to-edge across the cell width!",
    ),
    # 45. the-wave-comes-back
    _spec(
        art_id="the-wave-comes-back",
        title="The Wave Comes Back — Returning Song-Ming Tidal Surge & Seafoam Vortex",
        art_description=(
            "A dramatic Song-Ming painterly curling tidal wave in luminous deep cobalt-azure (#3577E4) tipped with "
            "glowing seafoam-silver spray (#82B8F0) sweeping outward across pure pitch-black, reversing smoothly into "
            "a powerful returning circular wave-surge overflowing with restorative pearlescent foam curls at climax, "
            "then subsiding cleanly into shimmering droplets."
        ),
        row1=(
            "Frame 1: tiny faint glowing seafoam-azure water spark near left-center on pure solid pitch-black; "
            "Frame 2: sleek curved ribbon of translucent cobalt-blue water swelling and sweeping rightward; "
            "Frame 3: graceful Song-Ming stylized wave crest rising with glowing seafoam-silver curls along its ridge; "
            "Frame 4: luminous cobalt wave arcing wide to the right and beginning to hook back inward like a returning tide."
        ),
        row2=(
            "Frame 5: mighty curving water-wave sweeping sharply back toward center in a glowing crescent surge; "
            "Frame 6: returning tidal wave coiling inward into a lush circular cobalt-and-silver cresting seafoam vortex; "
            "Frame 7: swirling Song-Ming wave plumes surging upward at center with bright pearlescent sea-spray droplets; "
            "Frame 8: PEAK CLIMAX — majestic returning cobalt-azure tidal wave curling completely around center in a luminous seafoam-silver vortex bursting with glowing restorative water spray and spiral foam curls."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — radiant spiraling water-wave crest pulsing with pearlescent seafoam highlights and shimmering floating droplets; "
            "Frame 10: crashing wave vortex softening as its curved azure water-ribbons loosen into frothy mist curls; "
            "Frame 11: luminous cobalt wave plumes dissolving into floating seafoam-silver spray and delicate water-rings; "
            "Frame 12: dispersing rings of glowing sky-azure droplets and wispy watery foam trails."
        ),
        row4=(
            "Frame 13: scattered dimming seafoam-azure droplets and soft curling water-mist wisps on pure black; "
            "Frame 14: sparse tiny pale-silver blue water sparkles fading calmly on pure black; "
            "Frame 15: faint dying azure dewlight pinpoints nearly vanished on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading pale-blue pinpoints."
        ),
        palette_and_style=(
            "Classic Song-Ming painterly xianxia wave-art VFX on pure pitch-black (#000000): vivid deep-sea cobalt "
            "azure (#3577E4), luminous seafoam sky-silver (#82B8F0), crisp pearlescent white-foam brushwork and "
            "rhythmic curling wave lines glowing dynamically against pitch-black."
        ),
    ),
    # 46. through-the-mountain
    _spec(
        art_id="through-the-mountain",
        title="Through the Mountain — Piercing Platinum Sword-Qi Thrust & Shattered Ward Rings",
        art_description=(
            "A devastating heavy piercing sword-qi beam in tempered steel-silver (#A8AAB2) and blinding platinum-white "
            "(#E0DEDD) condensing on pure pitch-black and rocketing straight across center, punching cleanly through "
            "three concentric stone-metal barrier rings in a conical mach-shockwave burst at climax, then evaporating "
            "into crisp silver needle-sparks."
        ),
        row1=(
            "Frame 1: tiny intense platinum-white pinpoint glint near left-center on pure solid pitch-black; "
            "Frame 2: razor-sharp needle of gleaming steel-silver sword-qi drawing backward and charging bright white; "
            "Frame 3: compressed silver-platinum lance-tip igniting with crisp radial tension lines ready to pierce; "
            "Frame 4: blinding straight beam of tempered silver-white sword-qi lancing halfway across the center."
        ),
        row2=(
            "Frame 5: piercing platinum sword-qi spear punching clean through a glowing concentric barrier ring at center; "
            "Frame 6: supersonic conical steel-silver mach-shockwave flaring outward as three successive rings crack; "
            "Frame 7: full blazing horizontal lance of incandescent platinum-white sword-qi shearing completely through all rings; "
            "Frame 8: PEAK CLIMAX — cataclysmic mountain-piercing platinum-white sword beam blazing across center surrounded by three violently shattered glowing silver-slate shockwave rings and flying metallic sparks."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — roaring conical silver-white piercing wake flaring with crisp metallic shard streaks and dazzling platinum light; "
            "Frame 10: central sword-qi beam narrowing sharply into a thin incandescent silver filament as broken ring shards fly apart; "
            "Frame 11: shattered steel-silver ring fragments and bright white speed-lines dispersing outward cleanly; "
            "Frame 12: fading silver metallic sparks and delicate pale-platinum sword-wind wisps."
        ),
        row4=(
            "Frame 13: scattered dimming steel-silver sparks and tiny platinum needle glints on pure black; "
            "Frame 14: sparse tiny pale-silver metallic dust specks drifting apart on pure black; "
            "Frame 15: faint dying platinum-white spark pinpoints nearly gone on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading silver pinpoints."
        ),
        palette_and_style=(
            "High-impact Song-Ming painterly xianxia metal-sword VFX on pure pitch-black (#000000): tempered cold "
            "steel-silver (#A8AAB2), blinding sword-qi platinum-white (#E0DEDD), razor-clean directional thrust geometry "
            "and crisp shattering metallic sparks popping fiercely against pitch-black."
        ),
    ),
    # 47. thunder-ninth-verdict
    _spec(
        art_id="thunder-ninth-verdict",
        title="Ninth Verdict — Nine Converging Heavenly Violet-Gold Lightning Pillars",
        art_description=(
            "Nine distinct compact heavenly imperial-purple (#A752C7) and radiant violet-gold (#D799E2) lightning "
            "bolts converging from a floating upper ring down onto a centered lower judgment ring strictly inside the "
            "inner 68% of each cell on pure pitch-black, uniting at climax into a blazing nine-forked celestial "
            "verdict detonation with wide black margins above and below, then splintering into fading electric sparks."
        ),
        row1=(
            "Frame 1: tiny crackling violet-gold static pinpoint near center on pure solid pitch-black; "
            "Frame 2: nine tiny equidistant glowing purple-gold spark nodes lighting in a small floating arc slightly above center; "
            "Frame 3: nine short thin jagged heavenly violet-gold lightning bolts shooting inward toward center with wide black space above them; "
            "Frame 4: nine converging luminous imperial-purple and gold lightning spears meeting at a bright focal ring centered in the cell."
        ),
        row2=(
            "Frame 5: all nine short heavenly lightning bolts striking the centered ring simultaneously, igniting a bright judgment flash; "
            "Frame 6: nine converging thunder bolts thickening into a compact roaring crown of white-violet and antique-gold plasma inside the inner cell; "
            "Frame 7: merged ninefold heavenly lightning core flaring brightly with compact crackling gold-violet shockwave rings; "
            "Frame 8: PEAK CLIMAX — supreme nine-bolt heavenly violet-gold thunder verdict detonating compactly at center with blinding white-gold core, nine converging lightning arcs, and crisp glowing shockwave ring well inside wide pitch-black margins."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — blazing imperial-purple and antique-gold tribulation vortex surging with forked lightning ribbons and concentric electric rings well away from cell edges; "
            "Frame 10: ninefold thunder core splintering into writhing disconnected violet and gold electric arcs near center; "
            "Frame 11: jagged purple-white lightning filaments and golden sparks scattering softly on pure pitch-black; "
            "Frame 12: thinner flickering royal-violet and warm-gold electric zigzags fading cleanly."
        ),
        row4=(
            "Frame 13: scattered dimming violet lightning crackles and warm antique-gold static sparks on pure black; "
            "Frame 14: sparse tiny pale-lilac and gold electric specks fading on pure black; "
            "Frame 15: faint dying violet-gold static pinpoints nearly vanished on pure black; "
            "Frame 16: 99% pure solid pitch-black with only two tiny fading violet-gold pinpoints."
        ),
        palette_and_style=(
            "Supreme Song-Ming xianxia heavenly-tribulation VFX on pure pitch-black (#000000): imperial tribulation "
            "purple (#A752C7), radiant lilac-white plasma (#D799E2), incandescent antique-gold core accents, crisp "
            "converging multi-bolt lightning geometry floating cleanly inside wide black margins."
        ),
        extra="CRITICAL FRAMING: Keep all nine lightning bolts completely self-contained inside the inner 68% height and width of every cell — NEVER let lightning pillars touch the top or bottom border of any cell!",
    ),
    # 48. thunderclap-bind
    _spec(
        art_id="thunderclap-bind",
        title="Thunderclap Bind — Snaring Amethyst Lightning Shackles & Shockwave",
        art_description=(
            "Whipping luminous electric royal-amethyst (#A666E1) and lilac-white (#D7ACEC) lightning-whip tethers "
            "lashing inward from four diagonal corners on pure pitch-black to coil tightly into interlocking crackling "
            "electric shackle-rings around center, snapping taut in a blinding thunderclap starburst at climax, then "
            "breaking into erratic fading purple-white lightning filaments."
        ),
        row1=(
            "Frame 1: four tiny faint glowing amethyst-lilac electric sparks near the four inner corners on pure solid pitch-black; "
            "Frame 2: four jagged electric-purple lightning whip-tendrils lashing diagonally inward toward center; "
            "Frame 3: four crackling amethyst-white thunder-tethers crossing near center and beginning to curve into rings; "
            "Frame 4: luminous braided lightning cords coiling tightly around center into two interlocking tilted electric rings."
        ),
        row2=(
            "Frame 5: interlocking royal-amethyst lightning shackle-rings clamping tighter with crisp jagged plasma arcs; "
            "Frame 6: snaring thunder-bindings contracting inward as blinding lilac-white tension sparks leap across the bands; "
            "Frame 7: locked electric ring-shackles flaring blinding white-purple right at the peak thunderclap snap; "
            "Frame 8: PEAK CLIMAX — explosive thunderclap-bind shockwave bursting from the tightly locked crackling royal-amethyst lightning rings with sharp radial lilac-white forks and blazing binding arcs."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — taut glowing amethyst-lilac lightning shackles pulsing fiercely with secondary static tendrils and bright shockwave rings; "
            "Frame 10: bound electric rings vibrating and snapping open into whipping luminous purple lightning cords; "
            "Frame 11: broken amethyst lightning filaments and bright lilac sparks flying outward cleanly; "
            "Frame 12: dimming disconnected purple-white static zigzags and drifting sparks dispersing on pure black."
        ),
        row4=(
            "Frame 13: scattered fading amethyst-lilac electric crackles and static motes on pure black; "
            "Frame 14: sparse tiny glowing lilac-white static dots dimming on pure black; "
            "Frame 15: faint dying purple-white static pinpoints nearly gone on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading pale-lilac pinpoints."
        ),
        palette_and_style=(
            "High-impact Song-Ming xianxia lightning-curse VFX on pure pitch-black (#000000): vivid electric "
            "royal-amethyst (#A666E1), blinding lilac-white plasma core (#D7ACEC), taut crackling electric ring-tethers "
            "and sharp thunderclap arcs popping cleanly against pitch-black."
        ),
    ),
    # 49. tribulation-seal
    _spec(
        art_id="tribulation-seal",
        title="Tribulation Seal — Electrified Orchid-Violet Daoist Calamity Mandala",
        art_description=(
            "An ornate circular Daoist storm-seal mandala (strictly abstract geometric concentric rings, radial bars, "
            "and cloud-fretwork ONLY — ZERO readable text or characters!) forged in crackling orchid-violet (#B86BE0) "
            "and incandescent pale-violet (#DFABEA) lightning on pure pitch-black, rotating and supercharging until a "
            "jagged heavenly bolt strikes clean through its hub at climax in an explosive plasma ring, then fading cleanly."
        ),
        row1=(
            "Frame 1: tiny crackling orchid-violet pinpoint spark dead-center on pure solid pitch-black; "
            "Frame 2: small glowing electric-violet inner geometric ring igniting with crackling static ticks; "
            "Frame 3: ornate concentric circular Daoist storm-seal mandala expanding smoothly in glowing orchid-violet; "
            "Frame 4: full luminous circular geometric thunder-seal rotating briskly with sparkling pale-lilac arcs."
        ),
        row2=(
            "Frame 5: electrified Daoist storm-seal blazing brighter as jagged violet lightning crawls around its rim; "
            "Frame 6: swirling storm-seal mandala supercharging with intense white-violet energy converging on its center; "
            "Frame 7: sharp heavenly white-violet lightning lance plummeting straight into the center of the glowing mandala; "
            "Frame 8: PEAK CLIMAX — explosive tribulation-seal detonation with the blazing circular orchid-violet geometric mandala pierced by a blinding central lightning flash and radiating jagged plasma forks."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — supercharged violet-lilac calamity seal flaring intensely with concentric crackling shockwave rings and flying electric sparks; "
            "Frame 10: circular thunder-seal fracturing cleanly into glowing curved geometric arcs and wild lightning wisps; "
            "Frame 11: broken orchid-violet mandala segments dissolving into scattered jagged static filaments; "
            "Frame 12: fading translucent lilac-purple geometric sparks and dimming lightning crackles."
        ),
        row4=(
            "Frame 13: scattered dimming orchid-violet static sparks and faint broken arc wisps on pure black; "
            "Frame 14: sparse tiny pale-lilac electric dust specks fading on pure black; "
            "Frame 15: faint dying violet spark pinpoints nearly vanished on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading lilac pinpoints."
        ),
        palette_and_style=(
            "Song-Ming xianxia thunder-seal VFX on pure pitch-black (#000000): vivid tribulation orchid-violet "
            "(#B86BE0), incandescent pale-violet white (#DFABEA), crisp geometric concentric seal rings and crackling "
            "lightning arcs. Strictly abstract geometric bars/cloud-fretwork ONLY — ZERO Chinese characters, ZERO letters."
        ),
    ),
    # 50. twin-orb-convergence
    _spec(
        art_id="twin-orb-convergence",
        title="Twin-Orb Convergence — Sun-Gold & Moon-Violet Celestial Eclipse Nova",
        art_description=(
            "Two opposing celestial orbs — a blazing warm sun-gold solar orb and a luminous eclipse-magenta lunar orb "
            "(#8F3A94, #D78FCB) — spiraling rapidly together in a balanced yin-yang orbit on pure pitch-black, "
            "colliding dead-center at climax into a dazzling eclipsed solar-lunar corona nova bursting with golden "
            "flares and violet-rose plasma ribbons, then dispersing into twin swirling gold and violet dust motes."
        ),
        row1=(
            "Frame 1: two tiny faint opposing sparks — one warm sun-gold on the left, one luminous rose-violet on the right — on pure solid pitch-black; "
            "Frame 2: small blazing golden sun-orb and glowing magenta-violet moon-orb igniting and starting to orbit each other; "
            "Frame 3: twin solar-gold and lunar-violet orbs spiraling closer leaving graceful curved taiji light ribbons; "
            "Frame 4: bright twin sun and moon orbs tightening their spiral dance with dazzling interwoven gold and magenta trails."
        ),
        row2=(
            "Frame 5: accelerating solar-gold and eclipse-violet orbs nearly touching at center, pulling luminous plasma bridges between them; "
            "Frame 6: twin orbs overlapping at center into a stark blazing eclipsed ring edged in brilliant gold and magenta-violet; "
            "Frame 7: solar and lunar energies fusing violently in a blinding white-gold and rose-violet convergence flash; "
            "Frame 8: PEAK CLIMAX — breathtaking celestial eclipse nova bursting radially from the fused twin-orb core with blazing golden solar flares, vivid eclipse-magenta (#8F3A94) and rose-lavender (#D78FCB) lunar plasma ribbons, and a crisp glowing eclipse ring."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — radiant swirling solar-gold and lunar-violet nova pulsing intensely with double spiral corona streamers and bright twin-colored sparks; "
            "Frame 10: dazzling eclipse corona expanding outward and unwinding into silky intertwined gold and rose-violet ribbons; "
            "Frame 11: twin celestial ribbons fragmenting into swirling golden star-embers and luminous magenta-lilac motes; "
            "Frame 12: gentle fading double-spiral cloud of warm gold and soft violet-pink stardust dispersing."
        ),
        row4=(
            "Frame 13: scattered dimming gold and rose-violet stardust motes and delicate fading wisps on pure black; "
            "Frame 14: sparse tiny antique-gold and pale-lavender sparkles drifting apart on pure black; "
            "Frame 15: faint dying twin gold and violet pinpoints nearly vanished on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading pinpoints (one gold, one lilac)."
        ),
        palette_and_style=(
            "High-craft Song-Ming painterly xianxia celestial-eclipse VFX on pure pitch-black (#000000): deep "
            "eclipse-magenta plum (#8F3A94), luminous rose-lavender moonlight (#D78FCB), paired in striking contrast "
            "with blazing warm solar gold and white-gold corona highlights against pure pitch-black."
        ),
    ),
    # 51. umbral-eclipse-shroud
    _spec(
        art_id="umbral-eclipse-shroud",
        title="Umbral Eclipse Shroud — Billowing Lunar-Umbra Silk Veil & Crescent Corona",
        art_description=(
            "Billowing translucent Song-Ming silk-veil ribbons of deep glowing umbral-violet (#7333A2) edged with "
            "razor-bright eclipse-lilac (#BB80D7) moonlight sweeping smoothly around a glowing eclipsed lunar crescent "
            "core on pure pitch-black, unfurling at climax into a hypnotic swirling lunar-eclipse shroud vortex, then "
            "unraveling cleanly into delicate fading violet-silver silk wisps."
        ),
        row1=(
            "Frame 1: tiny faint glowing eclipse-lilac crescent glint at center on pure solid pitch-black; "
            "Frame 2: slender translucent ribbon of deep umbral-violet silk edged in luminous lilac curling around center; "
            "Frame 3: twin billowing dark-violet lunar silk veils sweeping gracefully around a glowing thin eclipse ring; "
            "Frame 4: lush layered umbral-purple veil ribbons spiraling outward with razor-bright lilac-silver rim light."
        ),
        row2=(
            "Frame 5: hypnotic lunar eclipse ring brightening at center as silky violet shadow-veils wrap smoothly around it; "
            "Frame 6: swirling umbral-violet silk shrouds expanding into a dramatic sweeping vortex trailed by eclipse mist; "
            "Frame 7: luminous silver-lilac lunar corona flaring sharply along the dark-centered eclipse ring inside the billowing veils; "
            "Frame 8: PEAK CLIMAX — sweeping majestic umbral-eclipse shroud vortex with rich glowing royal-violet (#7333A2) billowing silk ribbons, blinding eclipse-lilac (#BB80D7) rim-light, glowing eclipsed moon-ring core, and drifting violet shadow-sparks."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — radiant lunar-umbra veil swirling gracefully at full luminosity with ethereal silver-violet silk folds and floating mist motes; "
            "Frame 10: billowing umbral silk ribbons loosening outward and turning airy translucent violet; "
            "Frame 11: glowing eclipse ring fading softly as trailing royal-violet and lilac silk-wisps uncurl and drift; "
            "Frame 12: delicate wispy lavender-purple veil threads and fine glowing eclipse dust dispersing smoothly."
        ),
        row4=(
            "Frame 13: scattered dimming umbral-violet silk wisps and tiny lilac-silver motes floating on pure black; "
            "Frame 14: sparse tiny pale-violet eclipse sparkles fading gently on pure black; "
            "Frame 15: faint dying lilac mist pinpoints nearly vanished on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading pale-lilac pinpoints."
        ),
        palette_and_style=(
            "Lyrical Song-Ming painterly xianxia lunar-shadow VFX on pure pitch-black (#000000): rich luminous "
            "umbral royal-violet (#7333A2), vivid eclipse-lilac rim-lighting (#BB80D7), silky translucent flowing "
            "cloth-veil brushwork glowing clearly and cleanly against pure pitch-black (never muddy black-on-black)."
        ),
    ),
    # 52. voices-on-the-empty-mountain
    _spec(
        art_id="voices-on-the-empty-mountain",
        title="Voices on the Empty Mountain — Golden Mountain-Valley Acoustic Echo Rings",
        art_description=(
            "Poetic Song-Ming misty mountain-ridge contours rimmed in glowing warm amber-gold (#DE9131) and sunlit "
            "honey-gold (#F5C36C) on pure pitch-black, from which overlapping concentric golden acoustic echo-rings "
            "ripple outward and rebound harmonically across the empty valley at climax, then echoing away softly into "
            "faint golden valley mist motes."
        ),
        row1=(
            "Frame 1: tiny faint glowing sunlit-amber pinpoint spark dead-center on pure solid pitch-black; "
            "Frame 2: single delicate golden acoustic ripple ring expanding from center above a faint glowing mountain-ridge brushstroke; "
            "Frame 3: twin graceful Song-Ming distant mountain-peak contours glowing in warm amber-gold framing concentric sound rings; "
            "Frame 4: luminous honey-gold acoustic waves rippling outward from center and beginning to touch the glowing ridge silhouettes."
        ),
        row2=(
            "Frame 5: warm amber-gold sound-waves rebounding cleanly off the luminous left and right mountain peaks as secondary echoes; "
            "Frame 6: overlapping golden harmonic echo-rings crisscrossing harmoniously amid swirling sunlit valley mist; "
            "Frame 7: radiant layered amber-gold and honey-ivory acoustic wave-arcs resonating brightly across the empty mountain valley; "
            "Frame 8: PEAK CLIMAX — breathtaking poetic resonance of luminous overlapping amber-gold (#DE9131) and sunlit honey-gold (#F5C36C) concentric valley echo-waves blooming across graceful glowing Song-Ming mountain-peak silhouettes with golden mist sparkles."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — resonant golden mountain-echo rings pulsing warmly with shimmering honey-gold acoustic harmonics and drifting valley mist; "
            "Frame 10: overlapping golden echo-waves widening smoothly and turning softly translucent; "
            "Frame 11: glowing mountain-ridge brushstrokes and golden sound rings dissolving into drifting warm amber mist; "
            "Frame 12: delicate fading honey-gold echo arcs and gentle floating warm valley sparkles."
        ),
        row4=(
            "Frame 13: scattered dimming amber-gold mist wisps and tiny warm honey sparkles floating on pure black; "
            "Frame 14: sparse tiny sunlit-gold valley dust specks fading calmly on pure black; "
            "Frame 15: faint dying pale-gold pinpoints nearly gone on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading warm-gold pinpoints."
        ),
        palette_and_style=(
            "Poetic Song-Ming shanshui landscape xianxia echo VFX on pure pitch-black (#000000): warm resonant "
            "amber-gold (#DE9131), sunlit honey-gold mist (#F5C36C), expressive glowing mountain-ridge brush contours "
            "and crisp concentric acoustic wave rings popping vividly against pure pitch-black."
        ),
    ),
    # 53. walking-on-still-water
    _spec(
        art_id="walking-on-still-water",
        title="Walking on Still Water — Weightless Azure Water-Step Ripples & Mirage Silk",
        art_description=(
            "A weightless xianxia lightness-kungfu step across an invisible mirror-water plane on pure pitch-black: "
            "three sequential luminous spring-azure (#3489E4) and glacial water-silver (#8BC9F1) step-ripples bloom "
            "in a swift diagonal path, trailed by a sleek swirling watery afterimage silk-ribbon and dancing droplets "
            "at climax, then vanishing effortlessly into tiny azure glints."
        ),
        row1=(
            "Frame 1: tiny crisp glowing silver-azure water pinpoint near lower-left of center on pure solid pitch-black; "
            "Frame 2: first delicate luminous spring-azure concentric step-ripple blooming lightly at lower-left; "
            "Frame 3: sleek shimmering ribbon of watery silver-aqua afterimage silk gliding forward to spark a second ripple at center; "
            "Frame 4: second luminous concentric water-step ripple blooming wide at center with graceful dancing water droplets."
        ),
        row2=(
            "Frame 5: weightless azure-silver water-silk wake arching swiftly to upper-right to ignite a third delicate step-ripple; "
            "Frame 6: all three stepped concentric spring-azure water ripples overlapping cleanly in luminous silver-blue harmonics; "
            "Frame 7: sleek translucent watery mirage ribbon coiling briskly upward above the three glowing step-ripples with pearlescent spray; "
            "Frame 8: PEAK CLIMAX — exquisite graceful sweep of three overlapping luminous spring-azure (#3489E4) and silver-aqua (#8BC9F1) water-step ripple rings crowned by a flowing watery mirage silk-ribbon and sparkling weightless droplets."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — radiant spring-azure step-ripples and sleek curving water-silk aura shimmering cleanly with fine leaping water pearls; "
            "Frame 10: flowing watery afterimage ribbon lengthening and dissolving into airy silver-cyan mist; "
            "Frame 11: three concentric azure water-ripples widening calmly and fading into delicate thin silver arcs; "
            "Frame 12: softening pale-aqua water-ring remnants and drifting sparkling dew droplets."
        ),
        row4=(
            "Frame 13: scattered dimming silver-azure water droplets and wispy mist trails on pure black; "
            "Frame 14: sparse tiny pale-aqua water glints fading effortlessly on pure black; "
            "Frame 15: faint dying silver-blue water pinpoints nearly vanished on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading pale-azure pinpoints."
        ),
        palette_and_style=(
            "Agile Song-Ming painterly xianxia lightness-movement VFX on pure pitch-black (#000000): clear luminous "
            "spring-azure (#3489E4), glacial water-silver (#8BC9F1), crisp weightless ripple rings and sleek painted "
            "water-silk ribbons glowing cleanly against pitch-black."
        ),
    ),
    # 54. water-abyss-seal-descends
    _spec(
        art_id="water-abyss-seal-descends",
        title="Abyss Seal Descends — Pressurized Deep-Cobalt Ocean-Vortex Seal",
        art_description=(
            "A massive heavy circular abyssal ocean-vortex seal (strictly abstract geometric concentric wave-fretwork "
            "rings ONLY — ZERO readable text or characters!) forged in glowing deep-sea cobalt (#3477E4) and luminous "
            "hydro-cyan (#86BCF2) plunging heavily downward on pure pitch-black into a spiraling maelstrom undertow, "
            "erupting at climax in pressurized concentric deep-water shockwave rings, then sinking away into bubbles."
        ),
        row1=(
            "Frame 1: tiny faint glowing hydro-cyan spark near upper center on pure solid pitch-black; "
            "Frame 2: heavy glowing deep-cobalt geometric water-ring materializing near upper center; "
            "Frame 3: ornate concentric circular abyssal wave-fretwork seal expanding smoothly in deep cobalt and cyan; "
            "Frame 4: massive luminous ocean-seal tilting and plunging downward with swirling pressurized water-vortex ribbons."
        ),
        row2=(
            "Frame 5: descending abyssal cobalt seal crashing into center, twisting the surrounding dark void into a glowing maelstrom; "
            "Frame 6: pressurized concentric hydro-cyan wave-rings crushing outward around the heavy spinning abyssal seal; "
            "Frame 7: deep-sea bioluminescent cobalt currents spiraling violently inward and erupting in bright cyan foam rings; "
            "Frame 8: PEAK CLIMAX — colossal pressurized abyssal cobalt (#3477E4) and hydro-cyan (#86BCF2) circular ocean-seal impact radiating heavy concentric deep-water shockwaves, swirling undertow ribbons, and glowing rising bubbles."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — powerful spinning abyssal water-seal maelstrom pulsing with bioluminescent cyan-blue surge rings and bright spray; "
            "Frame 10: heavy ocean-seal rings slowing and sinking gently as pressurized cyan shockwaves widen and soften; "
            "Frame 11: geometric deep-cobalt seal arcs breaking apart into swirling underwater currents and glowing bubbles; "
            "Frame 12: drifting translucent azure undertow ribbons and rising luminous hydro-cyan bubble pearls."
        ),
        row4=(
            "Frame 13: scattered dimming deep-cobalt water wisps and glowing pale-cyan bubble specks on pure black; "
            "Frame 14: sparse tiny bioluminescent blue bubble dots drifting upward on pure black; "
            "Frame 15: faint dying hydro-cyan water pinpoints nearly gone on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading pale-blue pinpoints."
        ),
        palette_and_style=(
            "Heavy Song-Ming painterly xianxia abyssal-water VFX on pure pitch-black (#000000): deep abyssal ocean "
            "cobalt (#3477E4), luminous hydro-cyan foam (#86BCF2), bioluminescent deep-water brushwork and strictly "
            "abstract geometric concentric wave-fretwork rings ONLY — ZERO Chinese characters, ZERO text, ZERO numbers."
        ),
    ),
    # 55. weigh-the-heart
    _spec(
        art_id="weigh-the-heart",
        title="Weigh the Heart — Heavenly Antique-Gold & Silver Balance-Scale Judgment Cleave",
        art_description=(
            "An ornate Song-Ming painterly heavenly balance-scale forged in luminous antique-gold, cool tempered "
            "slate-silver (#758496), and bright platinum (#C3CED7) floating freely in pure seamless pitch-black "
            "outer-space void: delicate glowing balance pans tip decisively as the golden-silver fulcrum ignites "
            "into a sweeping radiant judgment blade-cleave with symmetrical silver-gold crescent wings at climax, "
            "then dissolves cleanly into fading silver sparks."
        ),
        row1=(
            "Frame 1: tiny faint glowing antique-gold fulcrum spark floating dead-center in pure pitch-black space; "
            "Frame 2: small ornate curved silver-gold balance yoke blooming softly at center; "
            "Frame 3: compact luminous antique-gold and platinum-silver heavenly scale with twin hanging crescent pans glowing evenly; "
            "Frame 4: full ornate celestial balance-scale gleaming calmly in cool platinum-silver and warm antique-gold light."
        ),
        row2=(
            "Frame 5: ornate glowing scale tipping steeply to one side as radiant white-gold judgment fire gathers at its heart; "
            "Frame 6: tipped golden-silver scale morphing swiftly into a blazing tapered celestial sword-blade pointing downward at center; "
            "Frame 7: radiant platinum-silver and antique-gold verdict sword plunging downward inside the inner cell with swirling silver sparks; "
            "Frame 8: PEAK CLIMAX — dramatic Song-Ming painterly judgment cleave of a blazing platinum-white (#C3CED7) and antique-gold verdict sword-flash flanked by luminous sweeping silver-slate (#758496) shockwave crescent wings floating in wide pitch-black space."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — radiant platinum-silver and warm antique-gold judgment halo pulsing crisply around the fading sword-flash with shimmering metallic sparks; "
            "Frame 10: luminous verdict sword-flash softening and narrowing as the symmetrical silver-gold crescent wings drift apart; "
            "Frame 11: silver-slate shockwave arcs breaking smoothly into swirling platinum dust and warm gold embers; "
            "Frame 12: gentle fading silver-gold afterglow and sparse floating judgment sparks."
        ),
        row4=(
            "Frame 13: few scattered dimming platinum-silver sparks and tiny warm gold specks on pure pitch-black; "
            "Frame 14: sparse tiny cool-silver spark specks fading swiftly on pure pitch-black; "
            "Frame 15: barely visible tiny silver dust pinpoints nearly vanished on pure pitch-black; "
            "Frame 16: 99.5% pure solid pitch-black (#000000) completely dark except one minuscule fading silver pinpoint."
        ),
        palette_and_style=(
            "Solemn Song-Ming painterly xianxia metal-judgment VFX floating freely in a seamless pitch-black (#000000) "
            "void: tempered cool slate-steel (#758496), luminous platinum-silver (#C3CED7), warm antique-gold balance "
            "filigree and painterly brushwork glow — completely organic floating sprites with ZERO grid lines or borders."
        ),
        extra="Keep every glowing sprite compact inside the inner 65% of its invisible cell floating in seamless pure #000000 black void (ZERO straight divider lines, ZERO borders anywhere) and make Frame 16 almost 100% pure pitch-black.",
    ),
    # 56. wind-heron-takes-wing
    _spec(
        art_id="wind-heron-takes-wing",
        title="Heron Takes Wing — Soaring Ivory-Celadon Crane-Wing Gale Spiral",
        art_description=(
            "Graceful swirling luminous ivory-mint (#BAEFD9) and jade-celadon (#74D2B3) heron feathers gathering in "
            "a swift rising breeze on pure pitch-black, bursting open at climax into a majestic pair of soaring "
            "painterly heron/crane wind-wings sweeping upward in an exhilarating celadon gale spiral trailed by "
            "luminous feather blades, then scattering smoothly into drifting pale-jade feathers."
        ),
        row1=(
            "Frame 1: tiny faint glowing ivory-celadon feather-spark near lower center on pure solid pitch-black; "
            "Frame 2: three delicate luminous pale-mint heron feathers lifting gracefully in a tiny upward wind curl; "
            "Frame 3: swirling jade-celadon breeze ribbon accelerating upward carrying a crescent fan of glowing white-mint feathers; "
            "Frame 4: bright soaring wind-vortex gathering swiftly at center as twin sweeping wing-shaped gale arcs begin unfolding."
        ),
        row2=(
            "Frame 5: graceful luminous ivory-mint and celadon heron wind-wings spreading wide in a powerful upward downstroke; "
            "Frame 6: surging jade-celadon spiral wind currents whipping around the sweeping feathery wing-blades; "
            "Frame 7: majestic soaring heron-wing gale unfurling to full wingspan with blazing ivory-celadon feather streaks; "
            "Frame 8: PEAK CLIMAX — exhilarating Song-Ming painterly burst of soaring luminous ivory-mint (#BAEFD9) and jade-celadon (#74D2B3) crane-heron wind-wings sweeping upward inside a radiant swirling gale spiral brimming with razor-bright glowing feathers."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — soaring celadon-jade wing-gale pulsing with silky rushing wind ribbons and abundant spinning luminous heron feathers; "
            "Frame 10: outstretched wind-wings lifting higher and gracefully parting into long trailing celadon breeze ribbons; "
            "Frame 11: swirling gale spiral loosening into fluttering luminous pale-mint feathers and airy jade wind wisps; "
            "Frame 12: delicate floating ivory-celadon feathers and gentle spiraling wind-motes dispersing cleanly."
        ),
        row4=(
            "Frame 13: scattered dimming pale-celadon feathers and thin jade breeze wisps drifting upward on pure black; "
            "Frame 14: sparse tiny glowing ivory-mint feather glints fading softly on pure black; "
            "Frame 15: faint dying celadon wind pinpoints nearly vanished on pure black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny fading pale-mint pinpoints."
        ),
        palette_and_style=(
            "Exhilarating Song-Ming painterly xianxia wind-feather VFX on pure pitch-black (#000000): luminous "
            "jade-celadon gale (#74D2B3), radiant ivory-mint featherlight highlights (#BAEFD9), crisp silky rushing "
            "wind-ribbon brushwork and graceful soaring heron wing-feathers popping vividly against pitch-black."
        ),
    ),
)

assert len(TIERC_T3B_SPECS) == 28, f"Expected 28 specs, got {len(TIERC_T3B_SPECS)}"


@dataclass
class QCResult:
    """Structured result of the 5 strict automated flipbook QC gates."""

    passed: bool
    reasons: list[str]
    metrics: dict[str, Any]


def _rgb_to_luma(arr_rgb: np.ndarray) -> np.ndarray:
    """Compute Rec.601 luminance from an HxWx3 float32 RGB array."""
    return 0.299 * arr_rgb[..., 0] + 0.587 * arr_rgb[..., 1] + 0.114 * arr_rgb[..., 2]


def _extract_frames(luma_1024: np.ndarray) -> list[np.ndarray]:
    """Slice a 1024x1024 luminance array into 16 256x256 frames in row-major order."""
    return [
        luma_1024[r * CELL_SIZE : (r + 1) * CELL_SIZE, c * CELL_SIZE : (c + 1) * CELL_SIZE]
        for r in range(GRID_ROWS)
        for c in range(GRID_COLS)
    ]


def evaluate_flipbook_qc(
    raw_resized_1024: Image.Image | None,
    processed_1024: Image.Image,
) -> QCResult:
    """Evaluate all 5 strict automated QC gates on raw (if provided) and processed 1024x1024 sheets."""
    reasons: list[str] = []
    metrics: dict[str, Any] = {}

    if processed_1024.size != (SHEET_SIZE, SHEET_SIZE):
        reasons.append(f"size_mismatch:{processed_1024.size}")

    proc_arr = np.asarray(processed_1024.convert("RGB"), dtype=np.float32)
    proc_luma = _rgb_to_luma(proc_arr)
    proc_frames = _extract_frames(proc_luma)

    # Gate 1 (raw seam check) & Gate 5 (raw outer 6px border ring check)
    if raw_resized_1024 is not None:
        raw_arr = np.asarray(raw_resized_1024.convert("RGB"), dtype=np.float32)
        raw_luma = _rgb_to_luma(raw_arr)

        seam_bands = [
            ("row_255_257", raw_luma[255:258, :]),
            ("row_511_513", raw_luma[511:514, :]),
            ("row_767_769", raw_luma[767:770, :]),
            ("col_255_257", raw_luma[:, 255:258]),
            ("col_511_513", raw_luma[:, 511:514]),
            ("col_767_769", raw_luma[:, 767:770]),
        ]
        seam_means = {name: round(float(band.mean()), 2) for name, band in seam_bands}
        max_seam_luma = max(seam_means.values())
        overall_seam_luma = round(float(np.mean(list(seam_means.values()))), 2)
        metrics["raw_seam_max_luma"] = max_seam_luma
        metrics["raw_seam_overall_luma"] = overall_seam_luma
        metrics["raw_seam_bands"] = seam_means
        if max_seam_luma > QC_MAX_SEAM_LUMA:
            reasons.append(f"grid_lines_seam_luma={max_seam_luma:.2f}>{QC_MAX_SEAM_LUMA}")

        # Gate 5: outer 6px border ring of each cell before hard zeroing
        raw_frames = _extract_frames(raw_luma)
        ring_mask = np.zeros((CELL_SIZE, CELL_SIZE), dtype=bool)
        ring_mask[:QC_BORDER_RING_PX, :] = True
        ring_mask[-QC_BORDER_RING_PX:, :] = True
        ring_mask[:, :QC_BORDER_RING_PX] = True
        ring_mask[:, -QC_BORDER_RING_PX:] = True

        cell_ring_means = [round(float(f[ring_mask].mean()), 2) for f in raw_frames]
        overall_ring_mean = round(float(np.mean(cell_ring_means)), 2)
        max_cell_ring_mean = max(cell_ring_means)
        metrics["raw_border_ring_mean"] = overall_ring_mean
        metrics["raw_border_ring_max_cell"] = max_cell_ring_mean
        if overall_ring_mean >= QC_MAX_BORDER_RING_LUMA:
            reasons.append(
                f"cell_margin_border_ring_mean={overall_ring_mean:.2f}>={QC_MAX_BORDER_RING_LUMA}"
            )
        elif max_cell_ring_mean >= QC_MAX_SINGLE_CELL_RING_LUMA:
            reasons.append(
                f"cell_margin_single_cell_ring={max_cell_ring_mean:.2f}>={QC_MAX_SINGLE_CELL_RING_LUMA}"
            )
    else:
        metrics["raw_qc_skipped_existing_file"] = True

    # Gate 2: Pure dark fade-out on frame 16 (processed bottom-right cell)
    f16 = proc_frames[15]
    f16_mean = float(f16.mean())
    f16_p99 = float(np.percentile(f16, 99))
    metrics["f16_mean"] = round(f16_mean, 2)
    metrics["f16_p99"] = round(f16_p99, 2)
    if f16_mean >= QC_MAX_F16_MEAN:
        reasons.append(f"f16_mean={f16_mean:.2f}>={QC_MAX_F16_MEAN}")
    if f16_p99 >= QC_MAX_F16_P99:
        reasons.append(f"f16_p99={f16_p99:.2f}>={QC_MAX_F16_P99}")

    # Gate 3: True climax curve (frames 5..12 peak vs frame 1 and frame 16)
    frame_means = [float(f.mean()) for f in proc_frames]
    f1_mean = frame_means[0]
    peak_mid = max(frame_means[4:12])  # 1-indexed frames 5..12
    peak_frame_idx = 5 + int(np.argmax(frame_means[4:12]))
    ratio_f1 = peak_mid / max(f1_mean, 1e-4)
    ratio_f16 = peak_mid / max(f16_mean, 1e-4)
    metrics["f1_mean"] = round(f1_mean, 2)
    metrics["peak_mid_mean"] = round(peak_mid, 2)
    metrics["peak_frame_num"] = peak_frame_idx
    metrics["peak_over_f1"] = round(ratio_f1, 2)
    metrics["peak_over_f16"] = round(ratio_f16, 2)
    metrics["frame_means"] = [round(m, 2) for m in frame_means]

    if peak_mid < QC_MIN_CLIMAX_ABS:
        reasons.append(f"climax_too_dim={peak_mid:.2f}<{QC_MIN_CLIMAX_ABS}")
    if peak_mid < QC_MIN_CLIMAX_OVER_F1 * f1_mean:
        reasons.append(f"climax_over_f1={ratio_f1:.2f}x<{QC_MIN_CLIMAX_OVER_F1}x")
    if peak_mid < QC_MIN_CLIMAX_OVER_F16 * f16_mean:
        reasons.append(f"climax_over_f16={ratio_f16:.2f}x<{QC_MIN_CLIMAX_OVER_F16}x")

    # Gate 4: Real animation motion (mean consecutive inter-frame diff across frames 1..15 -> 15 pairs)
    inter_diffs = [float(np.mean(np.abs(proc_frames[i + 1] - proc_frames[i]))) for i in range(15)]
    mean_inter_diff = float(np.mean(inter_diffs))
    metrics["mean_interframe_diff"] = round(mean_inter_diff, 2)
    if mean_inter_diff < QC_MIN_INTERFRAME_DIFF:
        reasons.append(f"low_motion_diff={mean_inter_diff:.2f}<{QC_MIN_INTERFRAME_DIFF}")

    return QCResult(passed=(len(reasons) == 0), reasons=reasons, metrics=metrics)


def _retry_guidance_from_reasons(reasons: list[str]) -> str:
    """Build targeted corrective prompt hints based on which QC gate(s) failed."""
    hints: list[str] = []
    joined = " ".join(reasons)
    if "grid_lines" in joined:
        hints.append(
            "CRITICAL RETRY CORRECTION: Your previous draft drew visible grid lines or bright cell edges. "
            "Draw ZERO divider lines, ZERO grid lines, ZERO frames, ZERO gray backgrounds between cells — "
            "pure uniform #000000 black everywhere between the 16 floating effects."
        )
    if "cell_margin" in joined:
        hints.append(
            "CRITICAL RETRY CORRECTION: Keep every glowing effect strictly smaller and centered inside the "
            "inner 70% of each cell so there is a wide, completely pure #000000 pitch-black border margin "
            "around all four sides of EVERY cell (especially peak climax frames 7-10)."
        )
    if "f16_" in joined:
        hints.append(
            "CRITICAL RETRY CORRECTION: Frame 16 (bottom-right cell) MUST be 99% pure solid pitch-black (#000000) "
            "with almost everything completely vanished except 1-2 tiny faint dust pinpoints."
        )
    if "climax_" in joined:
        hints.append(
            "CRITICAL RETRY CORRECTION: Make Frame 1 a tiny faint ignition spark (<5% cell area), make "
            "Frames 7-10 a vivid, expansive, high-luminance Song-Ming painterly climax burst, and make "
            "Frame 16 almost completely pure pitch-black."
        )
    if "low_motion" in joined:
        hints.append(
            "CRITICAL RETRY CORRECTION: Do NOT repeat static copies of the same image. Show clear, dramatic "
            "frame-by-frame motion progression from tiny spark -> expanding buildup -> explosive climax -> full fade."
        )
    return " ".join(hints)


def _wait_for_request_slot(extra_cooldown: float = 0.0) -> None:
    """Space outgoing Gemini image calls across worker threads to avoid RPM 429 bursts."""
    global _NEXT_REQUEST_TS
    with _PACE_LOCK:
        now = time.monotonic()
        if extra_cooldown > 0.0:
            _NEXT_REQUEST_TS = max(_NEXT_REQUEST_TS, now + extra_cooldown)
            return
        wait_sec = max(0.0, _NEXT_REQUEST_TS - now)
        _NEXT_REQUEST_TS = max(now, _NEXT_REQUEST_TS) + MIN_REQUEST_INTERVAL_SEC + random.uniform(0.2, 0.8)
    if wait_sec > 0.0:
        time.sleep(wait_sec)


def _generate_raw_with_backoff(
    spec: FlipbookSpec,
    api_key: str,
    model_name: str,
    max_api_attempts: int = 8,
) -> bytes:
    """Call Gemini image generation with paced scheduling and exponential backoff on 429/500/502/503/504."""
    from google import genai  # type: ignore[import-not-found]
    from google.genai import errors as genai_errors  # type: ignore[import-not-found]

    client = genai.Client(api_key=api_key)
    prompt = build_flipbook_prompt(spec)
    last_err = ""

    for attempt in range(max_api_attempts):
        _wait_for_request_slot()
        try:
            return _call_model_once(client, model_name, prompt)
        except genai_errors.APIError as exc:
            status_code = getattr(exc, "code", None)
            last_err = f"{model_name} HTTP {status_code}: {str(exc)[:260]}"
            if status_code in (429, 500, 502, 503, 504) and attempt < max_api_attempts - 1:
                base = 12.0 if status_code == 429 else 5.0
                delay = min(120.0, (base * (2**attempt)) + random.uniform(1.0, 4.0))
                if status_code == 429:
                    _wait_for_request_slot(extra_cooldown=min(30.0, delay * 0.5))
                print(
                    f"[{spec.sheet_id}] Transient HTTP {status_code} (attempt {attempt + 1}/{max_api_attempts}); "
                    f"backing off {delay:.1f}s...",
                    flush=True,
                )
                time.sleep(delay)
                continue
            break
        except Exception as exc:
            last_err = f"{model_name}: {str(exc)[:260]}"
            if attempt < max_api_attempts - 1:
                delay = min(60.0, (4.0 * (2**attempt)) + random.uniform(0.5, 2.5))
                print(
                    f"[{spec.sheet_id}] Transient error (attempt {attempt + 1}/{max_api_attempts}); "
                    f"backing off {delay:.1f}s...",
                    flush=True,
                )
                time.sleep(delay)
                continue
            break

    raise RuntimeError(f"Gemini generation failed for {spec.sheet_id}: {last_err}")


def generate_and_qc_one(
    spec: FlipbookSpec,
    api_key: str,
    model_name: str,
    force: bool = False,
    max_qc_retries: int = 2,
) -> dict[str, Any]:
    """Idempotently generate, postprocess, QC-gate (with retries), and save one t3_<art_id>.webp."""
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    out_path = OUT_DIR / f"{spec.sheet_id}.webp"

    # Idempotency check: skip existing files that already pass QC unless --force
    if out_path.exists() and not force:
        try:
            existing_img = Image.open(out_path).convert("RGB")
            existing_qc = evaluate_flipbook_qc(raw_resized_1024=None, processed_1024=existing_img)
            if existing_qc.passed:
                return {
                    "sheet_id": spec.sheet_id,
                    "status": "skipped_ok",
                    "output": str(out_path),
                    "model_used": "existing",
                    "retries": 0,
                    "elapsed_sec": 0.0,
                    "size_kb": round(out_path.stat().st_size / 1024.0, 2),
                    "qc_passed": True,
                    "qc_reasons": [],
                    "qc_metrics": existing_qc.metrics,
                }
            print(
                f"[{spec.sheet_id}] Existing file failed QC ({', '.join(existing_qc.reasons)}); regenerating...",
                flush=True,
            )
        except Exception as exc:
            print(f"[{spec.sheet_id}] Existing file unreadable ({exc}); regenerating...", flush=True)

    t0 = time.perf_counter()
    active_spec = spec
    last_qc: QCResult | None = None
    attempt_history: list[dict[str, Any]] = []

    for retry_idx in range(max_qc_retries + 1):
        raw_bytes = _generate_raw_with_backoff(active_spec, api_key=api_key, model_name=model_name)
        raw_src = Image.open(io.BytesIO(raw_bytes)).convert("RGB")
        raw_resized = raw_src.resize((SHEET_SIZE, SHEET_SIZE), Image.Resampling.LANCZOS)
        final_img, pp_metrics = postprocess_flipbook(raw_bytes)

        qc = evaluate_flipbook_qc(raw_resized_1024=raw_resized, processed_1024=final_img)
        last_qc = qc
        attempt_history.append(
            {
                "attempt": retry_idx + 1,
                "passed": qc.passed,
                "reasons": qc.reasons,
                "seam_max": qc.metrics.get("raw_seam_max_luma"),
                "border_max": qc.metrics.get("raw_border_ring_max_cell"),
                "f16_mean": qc.metrics.get("f16_mean"),
                "f16_p99": qc.metrics.get("f16_p99"),
                "peak_mid": qc.metrics.get("peak_mid_mean"),
                "peak_over_f1": qc.metrics.get("peak_over_f1"),
                "peak_over_f16": qc.metrics.get("peak_over_f16"),
                "inter_diff": qc.metrics.get("mean_interframe_diff"),
            }
        )

        if qc.passed:
            final_img.save(out_path, format="WEBP", quality=WEBP_QUALITY, method=6)
            elapsed = round(time.perf_counter() - t0, 1)
            size_kb = round(out_path.stat().st_size / 1024.0, 2)
            return {
                "sheet_id": spec.sheet_id,
                "status": "generated_ok",
                "output": str(out_path),
                "model_used": model_name,
                "retries": retry_idx,
                "elapsed_sec": elapsed,
                "size_kb": size_kb,
                "qc_passed": True,
                "qc_reasons": [],
                "qc_metrics": qc.metrics,
                "postprocess_metrics": pp_metrics,
                "attempt_history": attempt_history,
            }

        if retry_idx < max_qc_retries:
            print(
                f"[{spec.sheet_id}] QC FAIL on attempt {retry_idx + 1}/{max_qc_retries + 1}: "
                f"{'; '.join(qc.reasons)} -> retrying with corrective guidance...",
                flush=True,
            )
            guidance = _retry_guidance_from_reasons(qc.reasons)
            active_spec = replace(spec, extra_rules=f"{spec.extra_rules} {guidance}".strip())
            time.sleep(2.0)

    elapsed = round(time.perf_counter() - t0, 1)
    return {
        "sheet_id": spec.sheet_id,
        "status": "qc_failed",
        "output": str(out_path),
        "model_used": model_name,
        "retries": max_qc_retries,
        "elapsed_sec": elapsed,
        "size_kb": 0.0,
        "qc_passed": False,
        "qc_reasons": last_qc.reasons if last_qc else ["unknown_failure"],
        "qc_metrics": last_qc.metrics if last_qc else {},
        "attempt_history": attempt_history,
    }


def build_contact_sheet(
    specs: list[FlipbookSpec],
    out_path: Path = CONTACT_SHEET_PATH,
    cols: int = 7,
) -> Path:
    """Build a contact sheet sampling Frame 8 (row 1, col 3) of all 28 flipbooks."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    rows = (len(specs) + cols - 1) // cols
    pad = 12
    label_h = 30
    header_h = 44
    tile_w = CELL_SIZE
    tile_h = CELL_SIZE + label_h

    canvas_w = pad + cols * (tile_w + pad)
    canvas_h = header_h + pad + rows * (tile_h + pad)
    sheet = Image.new("RGB", (canvas_w, canvas_h), (18, 20, 26))
    draw = ImageDraw.Draw(sheet)

    try:
        font_title = ImageFont.truetype("arial.ttf", 20)
        font_label = ImageFont.truetype("arial.ttf", 13)
    except OSError:
        font_title = ImageFont.load_default()
        font_label = ImageFont.load_default()

    draw.text(
        (pad, 12),
        f"Tier-3 Ultimate Flipbooks — Lane 3B (28 Arts, Frame 8 Peak Climax Sample)",
        fill=(235, 232, 220),
        font=font_title,
    )

    for idx, spec in enumerate(specs):
        r = idx // cols
        c = idx % cols
        x0 = pad + c * (tile_w + pad)
        y0 = header_h + pad + r * (tile_h + pad)

        webp_path = OUT_DIR / f"{spec.sheet_id}.webp"
        art_label = spec.sheet_id.removeprefix("t3_")
        if len(art_label) > 34:
            art_label = art_label[:31] + "..."

        if webp_path.exists():
            img = Image.open(webp_path).convert("RGB")
            # Frame 8 is 1-indexed cell 8 -> row=1, col=3 -> x=768..1024, y=256..512
            frame8 = img.crop((3 * CELL_SIZE, 1 * CELL_SIZE, 4 * CELL_SIZE, 2 * CELL_SIZE))
            sheet.paste(frame8, (x0, y0))
            border_color = (72, 168, 120)
            label_color = (225, 228, 235)
        else:
            missing_tile = Image.new("RGB", (CELL_SIZE, CELL_SIZE), (55, 18, 18))
            sheet.paste(missing_tile, (x0, y0))
            border_color = (210, 65, 65)
            label_color = (240, 110, 110)

        draw.rectangle([x0 - 1, y0 - 1, x0 + CELL_SIZE, y0 + CELL_SIZE], outline=border_color, width=1)
        draw.text((x0 + 2, y0 + CELL_SIZE + 7), f"{idx + 29:02d}. {art_label}", fill=label_color, font=font_label)

    sheet.save(out_path, format="PNG", optimize=True)
    return out_path


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Generate 28 Tier-3B bespoke 4x4 xianxia VFX flipbooks with strict automated QC."
    )
    parser.add_argument(
        "--only",
        nargs="+",
        default=None,
        help="Optional subset of art_ids (with or without 't3_' prefix) to generate.",
    )
    parser.add_argument(
        "--model",
        default=PRIMARY_MODEL,
        help=f"Gemini image model (default: {PRIMARY_MODEL}).",
    )
    parser.add_argument(
        "--workers",
        type=int,
        default=3,
        help="Parallel generation workers (default: 3).",
    )
    parser.add_argument(
        "--max-qc-retries",
        type=int,
        default=2,
        help="Maximum automatic QC retries per failed sheet (default: 2).",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="Regenerate even if an existing file already passes QC.",
    )
    parser.add_argument(
        "--contact-only",
        action="store_true",
        help="Skip generation and rebuild the Frame-8 contact sheet from existing files.",
    )
    args = parser.parse_args()

    all_specs = list(TIERC_T3B_SPECS)
    specs = all_specs

    if args.only:
        normalized = {item if item.startswith("t3_") else f"t3_{item}" for item in args.only}
        known = {s.sheet_id for s in all_specs}
        unknown = sorted(normalized - known)
        if unknown:
            print(f"Unknown art_id(s): {', '.join(unknown)}", file=sys.stderr)
            return 2
        specs = [s for s in all_specs if s.sheet_id in normalized]

    if args.contact_only:
        contact_path = build_contact_sheet(all_specs)
        print(f"Built contact sheet: {contact_path}", flush=True)
        return 0

    api_key = read_gemini_api_key()
    print(
        f"Tier-3B Flipbook Pipeline: processing {len(specs)}/28 sheet(s) | model={args.model} | "
        f"workers={args.workers} | max_qc_retries={args.max_qc_retries} | force={args.force}",
        flush=True,
    )

    results: list[dict[str, Any]] = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.workers)) as pool:
        future_map = {
            pool.submit(
                generate_and_qc_one,
                spec,
                api_key,
                args.model,
                args.force,
                args.max_qc_retries,
            ): spec
            for spec in specs
        }
        for fut in concurrent.futures.as_completed(future_map):
            spec = future_map[fut]
            try:
                res = fut.result()
            except Exception as exc:
                res = {
                    "sheet_id": spec.sheet_id,
                    "status": "error",
                    "output": str(OUT_DIR / f"{spec.sheet_id}.webp"),
                    "model_used": args.model,
                    "retries": args.max_qc_retries,
                    "elapsed_sec": 0.0,
                    "size_kb": 0.0,
                    "qc_passed": False,
                    "qc_reasons": [str(exc)[:300]],
                    "qc_metrics": {},
                }
            results.append(res)
            qm = res.get("qc_metrics", {})
            if res["qc_passed"]:
                print(
                    f"[PASS] {res['sheet_id']}.webp ({res['status']}) | retries={res['retries']} | "
                    f"{res['size_kb']} KB | {res['elapsed_sec']}s | "
                    f"seam={qm.get('raw_seam_max_luma', '-')} | "
                    f"ring={qm.get('raw_border_ring_mean', '-')}(max={qm.get('raw_border_ring_max_cell', '-')}) | "
                    f"f1={qm.get('f1_mean', '-')} peak={qm.get('peak_mid_mean', '-')} f16={qm.get('f16_mean', '-')} "
                    f"(p99={qm.get('f16_p99', '-')}) | diff={qm.get('mean_interframe_diff', '-')}",
                    flush=True,
                )
            else:
                print(
                    f"[FAIL] {res['sheet_id']} ({res['status']}) | retries={res['retries']} | "
                    f"reasons={'; '.join(res.get('qc_reasons', []))}",
                    file=sys.stderr,
                    flush=True,
                )

    results_sorted = sorted(results, key=lambda r: r["sheet_id"])
    STAGING_DIR.mkdir(parents=True, exist_ok=True)
    QC_REPORT_PATH.write_text(json.dumps(results_sorted, indent=2), encoding="utf-8")

    contact_path = build_contact_sheet(all_specs)
    print(f"\nContact sheet written: {contact_path}", flush=True)
    print(f"QC report written: {QC_REPORT_PATH}", flush=True)

    passed_count = sum(1 for r in results_sorted if r["qc_passed"])
    failed_count = len(results_sorted) - passed_count
    total_retries = sum(int(r.get("retries", 0)) for r in results_sorted)
    retried_sheets = sum(1 for r in results_sorted if int(r.get("retries", 0)) > 0)

    print(
        f"\nSummary: {passed_count}/{len(results_sorted)} PASSED | {failed_count} FAILED | "
        f"retried_sheets={retried_sheets} (total_retries={total_retries})",
        flush=True,
    )
    if failed_count > 0:
        failed_ids = [r["sheet_id"] for r in results_sorted if not r["qc_passed"]]
        print(f"Failed sheets: {', '.join(failed_ids)}", file=sys.stderr, flush=True)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
