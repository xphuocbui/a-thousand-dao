"""Generate and install stage-evolving panoramic banners (s0..s<N_k>) for all 10 Great Projects.

For each Great Project kind in assets/data/great_projects.json:
  - Copies existing completed banner assets/illustrations/great_projects/<kind>.png (640x256)
    directly to assets/illustrations/great_projects/<kind>_s<max_stages>.png.
  - Generates stages s0..s<max_stages - 1> (35 new paintings total) via OpenAI /v1/images/edits
    using the raw 1536x1024 master tools/asset-pipeline/icons/ai/openai/gp_banners/<kind>.png
    as visual reference so terrain, skyline, horizon, lighting, and camera stay locked.
  - STRICT QUALITY CONSTRAINT: Always uses model="gpt-image-2", quality="low", size="1536x1024".
  - Applies the exact GP_BANNER_CROP_Y crop from gen_buildings_and_gp_art.py and LANCZOS resize
    to 640x256 RGB so stage transitions align pixel-for-pixel.
  - Builds QC contact sheet production/qa/evidence/gp-stage-banners-qc.png (10 rows x s0..sN_k).

Usage (repo root):
  python -I tools/asset-pipeline/icons/gen_gp_stage_banners.py [--dry] [--only k1_s0,k2] [--force]
                                                               [--install-only] [--qc-only] [--jobs 8]
"""

import argparse
import base64
import concurrent.futures
import json
import os
import shutil
import sys
import time
import urllib.error
import urllib.request
import uuid

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))

GP_DATA_PATH = os.path.join(ROOT, "assets", "data", "great_projects.json")
RAW_GP_REF_DIR = os.path.join(HERE, "ai", "openai", "gp_banners")
RAW_GP_STAGE_DIR = os.path.join(HERE, "ai", "openai", "gp_stage_banners")
OUT_GP_BANNERS = os.path.join(ROOT, "assets", "illustrations", "great_projects")
QC_SHEET_PATH = os.path.join(ROOT, "production", "qa", "evidence", "gp-stage-banners-qc.png")

MODEL = "gpt-image-2"
QUALITY = "low"  # MANDATORY: strictly low quality only
SIZE = "1536x1024"

# Must match tools/asset-pipeline/icons/gen_buildings_and_gp_art.py exactly so s0..sN_k align pixel-for-pixel.
GP_BANNER_CROP_Y = {
    "tu_linh_dai_tran": 0.10,
    "hai_de": 0.27,
    "tang_kinh_cac": 0.04,
    "dan_lo": 0.23,
    "tinh_that": 0.24,
}

ANCHOR_PREFIX = (
    "Edit the provided reference panoramic xianxia landscape painting to depict THIS EXACT SAME LOCATION "
    "at an earlier construction stage, BEFORE the monument is completed. "
    "CRITICAL CAMERA & LANDSCAPE LOCK: Keep the EXACT same camera viewpoint, focal length, horizon line, "
    "distant mountain silhouettes, cliffs, waterfalls, coastline/riverbanks, foreground trees and rocks, "
    "sky clouds, sunset/twilight lighting mood, and classical East Asian ink-and-gold painterly brushwork "
    "aligned pixel-for-pixel with the reference painting. Do NOT shift, zoom, tilt, or recompose the camera. "
    "Only alter the monument structures, scaffolding, and spiritual qi effects as specified below.\n\n"
)

ANCHOR_SUFFIX = (
    "\n\nMaintain shadowed atmospheric depth across the lower third for UI legibility. "
    "Full-bleed painting edge-to-edge: NO text, NO letters, NO Chinese characters, NO calligraphy, "
    "NO labels, NO numbers, NO red seals, NO borders, NO frames, NO watermarks."
)

# Canonical stage labels (from assets/l10n/ui/en.po) + scene-anchored visual prompts for s0..s<max_stages-1>.
STAGE_SPECS = {
    "tu_linh_dai_tran": {
        "name": "Great Gathering Array",
        "max_stages": 5,
        "labels": {
            0: "Unbuilt Site",
            1: "Survey Stakes & Nine Foundation Stones",
            2: "Ring of Script-Carved Stone Pillars",
            3: "Lit Pillars & Golden Qi Filaments",
            4: "Double Ring & Overhead Array Figure",
            5: "Glowing Array Ground & Cloud-Spiral Pillar",
        },
        "prompts": {
            0: (
                "STAGE 0 — UNBUILT SITE (Quiet Mountain Capital): "
                "Completely remove the colossal central golden-jade circular formation wheel, the towering central spire, "
                "all four giant standing jade-gold obelisks, and ALL swirling golden qi light ribbons and sky energy spirals. "
                "Keep the exact same mountain cliffs with the left waterfall, jagged distant karst peaks on left and right, "
                "warm sunlit clouds in the blue sky, and the traditional East Asian mountain capital city of dark-tiled roofs "
                "and foreground right pagoda nestled in the valley floor, with a calm open stone-paved central plaza where "
                "no giant monument has been built yet. Pure peaceful natural golden-hour light, zero magical glow."
            ),
            1: (
                "STAGE 1 — SURVEY STAKES & NINE FOUNDATION STONES: "
                "Completely remove the giant circular formation wheel, tall obelisks, towering central spire, and ALL magical golden qi swirls. "
                "Keep the exact same cliffs, left waterfall, distant jagged peaks, sunlit clouds, and surrounding mountain city rooftops. "
                "In the open central plaza of the city, show early construction just beginning: a neat circle of nine heavy pale carved "
                "foundation stones and wooden survey stakes set around the plaza, low bamboo scaffolding, wooden cranes, and stacked "
                "masonry blocks around the central stone dais. Natural golden-hour daylight with no magical energy glow yet."
            ),
            2: (
                "STAGE 2 — RING OF SCRIPT-CARVED STONE PILLARS: "
                "Remove the giant circular formation rings, finished colossal obelisks, and bright golden qi light swirls. "
                "Keep the exact same cliffs, left waterfall, distant peaks, sky clouds, and valley city roofs. "
                "Rising from the central city ring are sturdy, half-height carved grey-and-jade stone pillars wrapped in bamboo "
                "scaffolding and wooden work platforms, surrounding the freshly raised lower timber-and-stone tiers of the central "
                "pavilion. Solid unlit carved stone and construction timber — no glowing qi streams or sky spiral yet."
            ),
            3: (
                "STAGE 3 — LIT PILLARS & GOLDEN QI FILAMENTS: "
                "Keep the exact same mountain cliffs, left waterfall, distant peaks, clouds, and city roofs. "
                "The inner ring of tall carved jade-stone obelisks now rises clearly above the city rooftops, the central tiered "
                "pavilion stands completed, and the lower curved stone-and-gold arc of the central circular frame is half-built "
                "amid bamboo scaffolding (top half of the great wheel is NOT built yet). Faint, delicate golden qi filaments "
                "and soft amber light glow along the carved pillars and link across the city roofs — visibly awakening, "
                "but far subtler than the final wonder and with NO giant swirling golden cloud spiral in the sky."
            ),
            4: (
                "STAGE 4 — DOUBLE RING & OVERHEAD ARRAY FIGURE: "
                "Keep the exact same cliffs, left waterfall, distant peaks, clouds, and valley city. "
                "Now an imposing double ring of tall carved jade-and-gold obelisks surrounds the central glowing pavilion, "
                "and the grand circular formation wheel stands nearly complete with only light bamboo scaffolding clinging "
                "to the uppermost finial tips. Crisp golden qi lines trace a bright geometric array figure arching over "
                "the city roofs between the double rings — powerful and monumental, yet noticeably calmer than the final "
                "completed wonder: keep the upper sky clear of the massive blazing sky-wide golden cloud-spiral vortex."
            ),
        },
    },
    "linh_mach_cu": {
        "name": "Vein Canal",
        "max_stages": 3,
        "labels": {
            0: "Unbuilt Site",
            1: "Highland Conduit Trench",
            2: "Stone-Lined Channel & Sluice Gates",
            3: "Luminous Qi Canal & Spirit Mist",
        },
        "prompts": {
            0: (
                "STAGE 0 — UNBUILT SITE (Natural Mountain River Valley): "
                "Completely remove the entire white-jade arched aqueduct, all bridge piers and ornate gatehouse pavilions, "
                "and ALL glowing azure spirit-water channels and luminous blue waterfalls. "
                "Keep the exact same jagged misty mountain peaks in the background, the bright golden sunrise sky on the right, "
                "the dark pine-clad rocky cliffs in the left and right foreground, and the natural winding mountain river valley "
                "flowing peacefully through mossy rocky islets below with normal natural water and tiny rustic riverside shrines."
            ),
            1: (
                "STAGE 1 — HIGHLAND CONDUIT TRENCH: "
                "Remove the monumental arched white-jade aqueduct, gatehouse towers, and glowing azure spirit waterfalls. "
                "Keep the exact same misty mountain peaks, golden sunrise sky on the right, dark pine cliffs in foreground, and river valley. "
                "Show early civil engineering starting across the valley: a freshly excavated rock-and-earth conduit trench "
                "cut along the upper-left rocky slope, the first low stone pier footings and timber cofferdams laid in the "
                "riverbed along the future aqueduct line, wooden cranes, scaffolding, and stacked pale stone blocks on the banks. "
                "Ordinary natural river water, no glowing azure qi mist."
            ),
            2: (
                "STAGE 2 — STONE-LINED CHANNEL & SLUICE GATES: "
                "Keep the exact same mountain peaks, golden sunrise sky on the right, dark pine foreground cliffs, and river valley. "
                "In the exact position and span of the reference aqueduct, show a sturdy stone-lined arched aqueduct bridge "
                "constructed of weathered grey-and-pale stone masonry with heavy timber-and-iron sluice gates and unfinished "
                "stone gatehouse towers wrapped in bamboo scaffolding (no gilded curved palace roofs yet). "
                "Clear ordinary mountain river water flows inside the top stone channel — remove ALL glowing neon-azure spirit "
                "luminescence and remove the glowing blue spirit-waterfalls pouring down the piers."
            ),
        },
    },
    "linh_dien": {
        "name": "Spirit Field Terraces",
        "max_stages": 3,
        "labels": {
            0: "Unbuilt Site",
            1: "Marked Slopes & First Terrace Walls",
            2: "Stepped Hillside Terraces",
            3: "Verdant Herb Terraces & Crest Gathering Stone",
        },
        "prompts": {
            0: (
                "STAGE 0 — UNBUILT SITE (Wild Forested Mountain Slope): "
                "Completely remove ALL terraced herb gardens, stone retaining walls, glowing emerald-jade crops, cascades, "
                "and ornate golden-roofed pavilions covering the large right-hand mountainside. "
                "Keep the exact same golden sunrise sky and misty valley on the left, the steep dark cliff on the far left "
                "(with only natural pines or a tiny rustic lookout), the distant mountain peaks, and the dark foreground pine ridges. "
                "Restore the entire sweeping right-hand mountainside to wild, untouched craggy rock slopes covered in dense "
                "dark mountain pine forest, wild undergrowth, and drifting natural white mist."
            ),
            1: (
                "STAGE 1 — MARKED SLOPES & FIRST TERRACE WALLS: "
                "Keep the exact same golden sunrise sky on the left, far-left steep cliff, distant mountain peaks, and foreground pine ridges. "
                "Remove all glowing emerald spirit-herb fields and grand tiered palaces from the right mountainside. "
                "On the lower-middle portion of the wild forested right-hand slope, show the first stage of terrace construction: "
                "cleared strips of brown earth, wooden survey stakes, and the first few low rough stone retaining walls cut into "
                "the hillside with humble wooden work sheds and stacked rocks. The upper half of the mountain remains wild "
                "dark forest and raw cliff rock with no glowing herbs or grand pavilions."
            ),
            2: (
                "STAGE 2 — STEPPED HILLSIDE TERRACES: "
                "Keep the exact same golden sunrise sky, far-left cliff, distant peaks, and foreground pine ridges. "
                "Now broad curved grey-stone terraced fields step cleanly up the lower and middle right-hand mountainside "
                "in the exact sweeping contour of the reference terraces, filled with freshly tilled dark soil, modest stone "
                "irrigation rills, and young muted natural-green plantings, with a few simple timber-and-tile farm pavilions "
                "under bamboo scaffolding. Keep colors natural and earthy — NO glowing emerald-jade luminescence, NO ornate "
                "gilded summit palace cluster at the upper-right crest, and NO crest gathering monument yet."
            ),
        },
    },
    "thien_the": {
        "name": "Cloud Ladder",
        "max_stages": 4,
        "labels": {
            0: "Unbuilt Site",
            1: "Cliff Anchors & First Plank Walk",
            2: "Cliff-Face Stair & Plank Road",
            3: "Roofed Lantern Sky-Bridge",
            4: "Twin Sky-Bridges & Cliffside Waystation",
        },
        "prompts": {
            0: (
                "STAGE 0 — UNBUILT SITE (Sheer Untouched Cloud Peaks): "
                "Completely remove the grand marble stairway climbing the central mountain, BOTH massive foreground left and right "
                "stone archways/gatehouses, all mid-cliff lantern pavilions, and all summit gates. "
                "Keep the exact same jagged misty mountain peaks, the towering central rocky massif, the tall white waterfalls "
                "cascading down the right cliff face, the sea of clouds, the golden sunset sky, and the dark foreground pine crags. "
                "Show the steep mountain completely wild, rugged, and untouched with zero stairs, paths, or architecture."
            ),
            1: (
                "STAGE 1 — CLIFF ANCHORS & FIRST PLANK WALK: "
                "Remove both huge foreground stone archways, the grand paved marble stairway, all lantern shrines, and all summit gates. "
                "Keep the exact same jagged misty peaks, central steep cliff massif, tall right-hand waterfalls, sea of clouds, "
                "golden sky, and dark foreground pine crags. "
                "Along the lower central cliff face, show only the perilous first stage of construction: iron cliff anchors "
                "hammered into bare rock, narrow raw-timber plank walkways and wooden trestle scaffolding hugging the lower crags, "
                "ropes, and tiny wooden builder huts at the foot. No stone arches, no glowing lanterns, upper cliff still wild."
            ),
            2: (
                "STAGE 2 — CLIFF-FACE STAIR & PLANK ROAD: "
                "Keep the exact same misty mountain peaks, right-hand waterfalls, sea of clouds, golden sky, and foreground pine crags. "
                "Remove both towering completed foreground stone gateways and the ornate summit palaces. "
                "A continuous rough-hewn stone stairway and sturdy timber plank road with wooden railings now climbs along the exact "
                "central winding path up the steep mountain slope into the mid-cliff clouds, with early low stone plinths and "
                "bamboo scaffolding marking where the lower gatehouses will later rise. Plain stone and timber with only tiny "
                "warm work torches — no grand ornate archways or lantern-lit roofed sky-bridges yet."
            ),
            3: (
                "STAGE 3 — ROOFED LANTERN SKY-BRIDGE & FIRST GATEWAY: "
                "Keep the exact same misty peaks, right-hand waterfalls, sea of clouds, golden sky, and foreground pine crags. "
                "Keep the exact same architecture layout as the reference painting — do NOT add any extra horizontal bridge "
                "across the foreground valley! The broad paved marble stairway now climbs high up the central cliff lined with "
                "glowing golden lanterns and the mid-cliff lantern archways/sky-bridge landings along the stair; the foreground "
                "LEFT grand stone gateway stands completed and softly lantern-lit. However, the foreground RIGHT stone gateway "
                "is still only half-built inside dense bamboo scaffolding (no finished tiled roof yet), and the uppermost "
                "summit waystation gatehouses at the top peak are still under scaffolding and incomplete."
            ),
        },
    },
    "thuong_hoi_quan": {
        "name": "Trade Quarter",
        "max_stages": 4,
        "labels": {
            0: "Unbuilt Site",
            1: "Cleared Market Square & Timber Frames",
            2: "Covered Halls & Storehouses",
            3: "Walled Trade Quarter & Guild Hall",
            4: "Grand Guild Halls & Caravan Yards",
        },
        "prompts": {
            0: (
                "STAGE 0 — UNBUILT SITE (Quiet Riverside Crossing): "
                "Completely remove the sprawling gilded imperial trade complex, all grand stone arched bridges, the towering "
                "central golden palace, the distant tall pagoda on the upper right, the glowing waterfront pavilions, and the "
                "fleet of ornate merchant barges. Keep the exact same golden sunset sky on the upper left, distant misty mountains, "
                "wide reflective river in the foreground, and dark pine-covered rocky banks at bottom-left and bottom-right. "
                "Along the far riverbank show only a quiet, humble riverside market village of modest dark-tiled timber houses, "
                "simple wooden jetties, grassy banks, and two tiny wooden fishing skiffs on the calm golden-lit water."
            ),
            1: (
                "STAGE 1 — CLEARED MARKET SQUARE & TIMBER FRAMES: "
                "Keep the exact same golden sunset sky on upper left, distant mountains, wide reflective river, and dark foreground pine banks. "
                "Remove the grand gilded palaces, finished stone bridges, right-hand distant pagoda, and dense neon-warm city glow. "
                "Along the far riverbank where the trade quarter will rise, show early construction: a broad cleared packed-earth "
                "and flagstone market square, early stone bridge piers and wooden pilings standing in the river, raw skeletal "
                "timber building frames and bamboo scaffolding of new market halls, stacked timber, and a few simple wooden cargo "
                "boats at humble quays. Subdued natural sunset light with very few lanterns."
            ),
            2: (
                "STAGE 2 — COVERED HALLS & STOREHOUSES: "
                "Keep the exact same sunset sky, distant mountains, wide river, and dark foreground pine banks. "
                "A sturdy stone arched canal bridge now spans the riverfront, bordered by neat rows of dark-tiled timber storehouses, "
                "covered market halls, and stone quays lit by scattered warm lanterns with several loaded wooden merchant barges "
                "on the water. The colossal central multi-story gilded guild palace, grand ceremonial stairway, sprawling right-bank "
                "expansion halls, and distant tall pagoda on the upper right are NOT built yet (only low terraced ground and early "
                "foundation walls behind the storehouses)."
            ),
            3: (
                "STAGE 3 — WALLED TRADE QUARTER & GUILD HALL: "
                "Keep the exact same sunset sky, distant mountains, wide river, and dark foreground pine banks. "
                "A prosperous stone-walled trade quarter now crowns the stone arched canal bridges, anchored by one tall central "
                "multi-story guild hall glowing warmly with lanterns and flying plain coloured guild banners, surrounded by lively "
                "covered markets and merchant barges. Keep it clearly smaller than the completed wonder: the second outer guild "
                "hall and sprawling caravan yards on the right bank remain modest or under scaffolding, and the tall distant "
                "pagoda on the upper right is not yet erected."
            ),
        },
    },
    "hai_de": {
        "name": "Harbour Works",
        "max_stages": 4,
        "labels": {
            0: "Unbuilt Site",
            1: "Timber Pilings & Rubble Mole",
            2: "Stone Breakwater & Quays",
            3: "Breakwater Lighthouse Pagoda",
            4: "Full Sheltered Basin, Dry Docks & Customs Hall",
        },
        "prompts": {
            0: (
                "STAGE 0 — UNBUILT SITE (Open Natural Coastal Bay): "
                "Completely remove BOTH massive curved stone sea-wall breakwaters, the towering stone lighthouse pagoda, "
                "all harbour watchtowers, stone quays, piers, and the grand tiered hillside customs palace on the upper left. "
                "Keep the exact same brilliant golden sunset over the ocean on the right, distant jagged sea stacks, misty "
                "coastal karst mountains and cliff waterfall on the left, and dark pine trees in the bottom-left foreground. "
                "Show a wild, open natural bay where ocean waves roll directly against a bare rocky central headland and a "
                "small humble fishing village of simple wooden huts along the left beach with a few tiny fishing boats."
            ),
            1: (
                "STAGE 1 — TIMBER PILINGS & RUBBLE MOLE: "
                "Keep the exact same golden sunset over the ocean, sea stacks, misty left coastal mountains, waterfall, and dark pine foreground. "
                "Remove both finished stone breakwaters, the tall lighthouse pagoda, watchtowers, and the grand upper-left palace. "
                "Along the left shoreline sits a modest coastal port town; extending partway out from the rocky central headland "
                "into the crashing surf is the earliest harbour work: rows of driven wooden pilings, a rough low mound of dumped "
                "boulders and rubble forming a raw unfinished mole, timber cranes, and stone-hauling work barges. "
                "The bay remains wide open to rough ocean swells with NO lighthouse tower yet."
            ),
            2: (
                "STAGE 2 — STONE BREAKWATER & QUAYS: "
                "Keep the exact same golden sunset, ocean, sea stacks, misty left mountains, waterfall, and dark pine foreground. "
                "Now a single sturdy curved grey-stone inner breakwater sweeps around the rocky central headland, sheltering "
                "calm turquoise water inside with newly built stone quays, wooden jetties, and anchored sailing junks. "
                "On the central headland sits only a low wide octagonal stone foundation plinth wrapped in bamboo scaffolding — "
                "NO tall lighthouse pagoda yet! Also remove the massive SECOND outer sea-wall breakwater across the right waves "
                "(open rough sea waves break directly against the single inner wall) and keep the left hillside town modest."
            ),
            3: (
                "STAGE 3 — BREAKWATER LIGHTHOUSE PAGODA: "
                "Keep the exact same golden sunset, ocean, sea stacks, misty left mountains, waterfall, and dark pine foreground. "
                "The inner curved stone breakwater and quays are complete, and the towering stone coastal lighthouse pagoda with "
                "its warm glowing beacon stands proudly atop the central headland! Merchant vessels anchor in the turquoise inner bay. "
                "However, REMOVE the massive SECOND outer sea-wall breakwater curving through the foreground right surf and its "
                "watchtowers (leaving open breaking ocean waves outside the single inner breakwater, with only early submerged "
                "rubble footings visible), and keep the upper-left hillside customs hall smaller/under construction."
            ),
        },
    },
    "ho_thanh_dai_tran": {
        "name": "Warding Wall",
        "max_stages": 4,
        "labels": {
            0: "Unbuilt Site",
            1: "Earth Rampart & Palisade",
            2: "Stone Walls & Gate Towers",
            3: "Talisman-Hung Walls & Faint Ward Dome",
            4: "Double Watchtower Walls & Script-Banded Dome",
        },
        "prompts": {
            0: (
                "STAGE 0 — UNBUILT SITE (Unfortified Mountain Seat): "
                "Completely remove ALL five glowing translucent golden protective barrier domes, ALL massive crenellated "
                "stone fortress curtain walls, all gatehouse towers, and the fortified lower approach bastions. "
                "Keep the exact same steep rocky mountain massif, flanking jagged mountain peaks, white waterfalls tumbling "
                "down the central cliffs, warm golden-hour clouds, and dark misty pine ridges across the bottom foreground. "
                "Perched naturally across the rocky hillside ledges is an open, unwalled East Asian mountain town and hillside "
                "sect halls surrounded by pines and cliffs, with zero defensive walls and zero magical light."
            ),
            1: (
                "STAGE 1 — EARTH RAMPART & PALISADE: "
                "Remove ALL golden magical barrier domes and ALL massive stone fortress walls and grand gate towers. "
                "Keep the exact same mountain massif, cliffs, waterfalls, golden-hour clouds, and dark misty foreground pine ridges. "
                "Around the hillside town along the lower rocky ridge where the fortress wall will stand, show early earthen "
                "fortifications: packed-earth rampart embankments topped with rows of sharpened timber palisade stakes, simple "
                "wooden watchtowers, a plain timber-and-stone mountain approach road, and stacked quarry stones. Zero magical glow."
            ),
            2: (
                "STAGE 2 — STONE WALLS & GATE TOWERS: "
                "Keep the exact same mountain massif, cliffs, waterfalls, golden-hour clouds, and dark misty foreground pine ridges. "
                "Completely remove ALL glowing golden protective barrier domes and magical script light! "
                "Show imposing crenellated grey-stone inner fortress walls, stone gatehouses, tiled gate towers, and the stone "
                "approach bridge rising from the bottom-right guarding the hillside citadel. Pure solid weathered mortal stone "
                "architecture bathed in natural golden-hour sunlight — no outer secondary bastion rings and no glowing ward shields."
            ),
            3: (
                "STAGE 3 — TALISMAN-HUNG WALLS & FAINT WARD DOME: "
                "Keep the exact same mountain massif, cliffs, waterfalls, golden-hour clouds, and dark misty foreground pine ridges. "
                "The main stone fortress walls and gate towers are completed and draped with warm glowing amber-gold ward banners "
                "and vertical talisman strips hanging along the stone battlements. Over the central upper citadel peak, keep ONE "
                "clearly visible translucent golden protective ward dome shimmering smoothly across the summit (unmistakably "
                "visible against the sky, though slightly softer and less ornate than the reference). COMPLETELY REMOVE all four "
                "smaller flanking golden domes on the left and right ridges so ONLY the single central summit dome is active, "
                "and keep the outermost flanking watchtowers simpler."
            ),
        },
    },
    "tang_kinh_cac": {
        "name": "Scripture Pavilion",
        "max_stages": 3,
        "labels": {
            0: "Unbuilt Site",
            1: "Cleared Stone Foundation Terrace",
            2: "Three-Storey Rising Pavilion",
            3: "Five-Storey Library Pagoda & Brass Finial",
        },
        "prompts": {
            0: (
                "STAGE 0 — UNBUILT SITE (Misty Waterfall Cliff): "
                "Completely remove the towering multi-story scripture library pagoda, all flanking wooden library wings, "
                "stone terraces, balustrades, and warm amber lantern lights. "
                "Keep the exact same ancient gnarled pine tree framing the left foreground, the dramatic jagged mountain peak "
                "rising behind center-left, the warm golden sunset sky and low sun on the right, the pine treetops at bottom-right, "
                "and the rocky cliff face with white cascading waterfalls plunging from the center ledge. "
                "Restore the cliff top above the waterfalls to raw untouched mossy crags, boulders, and wild mountain pines."
            ),
            1: (
                "STAGE 1 — CLEARED STONE FOUNDATION TERRACE: "
                "Keep the exact same ancient gnarled pine tree on the left, jagged background mountain peak, golden sunset sky "
                "and low sun on the right, bottom-right pines, and cascading white waterfalls plunging from the cliff. "
                "Remove the tall multi-story pagoda and glowing library halls. Directly atop the cliff above the waterfalls, "
                "show early site preparation: a newly levelled pale-stone foundation terrace with carved stone retaining walls, "
                "stone steps, neat rows of pillar base stones, stacked cedar timber beams, and a couple of small wooden builder "
                "sheds. Clear open sunset sky where the tall tower will later rise."
            ),
            2: (
                "STAGE 2 — THREE-STOREY RISING PAVILION: "
                "Keep the exact same ancient gnarled pine tree on the left, jagged background peak, golden sunset sky and low sun "
                "on the right, bottom-right pines, and cascading waterfalls below. "
                "Rising on the stone terrace above the waterfalls is the pagoda mid-construction at ONLY THREE STORIES tall "
                "(roughly half the height of the reference pagoda): its first two tiers have dark curved tile roofs glowing "
                "faintly with warm work lanterns, while the third tier is exposed raw timber framing wrapped in dense bamboo "
                "scaffolding and wooden hoists. Remove the upper four stories, top roof, and brass spire finial — open sunset "
                "clouds and the mountain peak appear clearly above the unfinished third story."
            ),
        },
    },
    "dan_lo": {
        "name": "Great Furnace",
        "max_stages": 3,
        "labels": {
            0: "Unbuilt Site",
            1: "Stone Platform & Flue",
            2: "Furnace Hall & Tall Chimney",
            3: "Glowing Master Furnace & Plume of Pale Smoke",
        },
        "prompts": {
            0: (
                "STAGE 0 — UNBUILT SITE (Natural Geothermal Spirit Cavern): "
                "Completely remove the colossal bronze tripod cauldron furnace, ALL massive iron anchor chains, the flanking "
                "stone chain-anchor towers, the arched stone bridge on the left, the circular terraced stone furnace walkways, "
                "and the blazing golden furnace glow. Keep the exact same bright sunlit clouds and sky on the left, the massive "
                "jagged rocky cavern overhang curving across the upper right, the distant cliffside sect pavilion and waterfall "
                "on the far left, and the rugged canyon slopes. Under the rocky cave overhang show a raw natural geothermal "
                "cavern floor of dark volcanic rock ledges with faint pale wisps of natural steam rising from rock fissures."
            ),
            1: (
                "STAGE 1 — STONE PLATFORM & FLUE: "
                "Keep the exact same sunlit clouds on the left, massive rocky cavern overhang across the upper right, distant "
                "far-left cliffside pavilion and waterfall, and canyon slopes. Remove the giant bronze cauldron, massive iron "
                "chains, and blazing golden inferno. Beneath the cavern overhang over the geothermal vent, show early foundation "
                "work: a broad circular carved-stone platform being laid over a dimly glowing earth-fire vent, a stout stone "
                "exhaust flue rising against the right cavern wall, early stone bridge piers starting on the left canyon side, "
                "wooden cranes, bamboo scaffolding, and stacked masonry blocks."
            ),
            2: (
                "STAGE 2 — FURNACE HALL & TALL CHIMNEY: "
                "Keep the exact same sunlit clouds on the left, massive rocky cavern overhang on upper right, distant far-left "
                "pavilion, and canyon slopes. The arched stone approach bridge on the left and the flanking stone anchor pillars "
                "are now built. On the central circular stone platform beneath the cavern overhang stands a substantial brick-and-stone "
                "furnace hall with a tall smoking stone chimney and the heavy lower bronze cradle/ring base of the great cauldron "
                "wrapped in timber scaffolding, glowing warmly with deep amber hearth-fire inside. Remove the colossal completed "
                "upper cauldron dome, giant taut anchor chains, and blinding golden steam eruption."
            ),
        },
    },
    "tinh_that": {
        "name": "Sanctuary",
        "max_stages": 2,
        "labels": {
            0: "Unbuilt Site",
            1: "Cleared Mountain Path & Marker Stones",
            2: "Open Pavilion & Ring of Stone Lanterns",
        },
        "prompts": {
            0: (
                "STAGE 0 — UNBUILT SITE (Untouched Starlit Mountain Peak): "
                "Completely remove the graceful two-tiered jade-and-cedar sanctuary pavilion atop the central peak AND "
                "completely remove the carved stone stairway and balustrades winding up the mountain ridge. "
                "Keep the exact same deep indigo starry twilight sky and Milky Way arching overhead, the warm golden sunrise "
                "glow on the left horizon, the sea of clouds, the flanking sharp mountain peaks on left and right, and the "
                "central pine-studded craggy mountain pinnacle — leaving the summit completely wild, rugged bare granite "
                "and windswept mountain pines with zero human structures or trails."
            ),
            1: (
                "STAGE 1 — CLEARED MOUNTAIN PATH & MARKER STONES: "
                "Keep the exact same deep indigo starry sky and Milky Way above, warm golden sunrise glow on the left horizon, "
                "sea of clouds, flanking sharp mountain peaks, and central pine-studded mountain pinnacle. "
                "Completely remove the roofed two-tiered sanctuary pavilion atop the summit. Instead, along the exact ridge "
                "line of the reference stairway, show a narrow cleared rocky mountain footpath with rough early stone steps "
                "lined by a few humble carved stone trail markers and tiny stone lanterns, leading up to a small flat cleared "
                "stone terrace with low foundation marker stones nestled quietly among the summit pines. No roofed pavilion yet."
            ),
        },
    },
}


def is_valid_raw_master(path: str) -> bool:
    """Return True if path exists and is a readable 1536x1024 PNG."""
    if not os.path.exists(path) or os.path.getsize(path) < 10_000:
        return False
    try:
        with Image.open(path) as im:
            im.verify()
        with Image.open(path) as im:
            return im.size == (1536, 1024)
    except Exception:
        return False


def call_openai_image_edit(ref_path: str, prompt: str) -> dict:
    """Invoke OpenAI /v1/images/edits with a PNG reference image. Strictly enforces quality='low'."""
    assert QUALITY == "low", f"Refusing to run with non-low quality: {QUALITY!r}"
    api_key = os.environ.get("OPENAI_API_KEY", "")
    if not api_key:
        raise RuntimeError("OPENAI_API_KEY environment variable is not set")

    with open(ref_path, "rb") as f:
        ref_bytes = f.read()

    fields = {
        "model": MODEL,
        "prompt": prompt,
        "n": "1",
        "size": SIZE,
        "quality": "low",  # hardcoded low
    }
    boundary = uuid.uuid4().hex
    parts = []
    for k, v in fields.items():
        parts.append(
            f'--{boundary}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'.encode("utf-8")
        )
    parts.append(
        (
            f'--{boundary}\r\nContent-Disposition: form-data; name="image[]"; '
            f'filename="{os.path.basename(ref_path)}"\r\nContent-Type: image/png\r\n\r\n'
        ).encode("utf-8")
        + ref_bytes
        + b"\r\n"
    )
    parts.append(f"--{boundary}--\r\n".encode("utf-8"))
    body = b"".join(parts)

    req = urllib.request.Request(
        "https://api.openai.com/v1/images/edits",
        data=body,
        headers={
            "Authorization": "Bearer " + api_key,
            "Content-Type": f"multipart/form-data; boundary={boundary}",
        },
    )

    last_err = None
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=600) as resp:
                return json.load(resp)
        except urllib.error.HTTPError as e:
            err_body = e.read().decode("utf-8", errors="replace")[:500]
            last_err = f"HTTP {e.code}: {err_body}"
            if e.code in (429, 500, 502, 503) and attempt < 3:
                time.sleep(15 * (attempt + 1))
                continue
            raise RuntimeError(last_err)
        except Exception as e:
            last_err = str(e)
            if attempt < 3:
                time.sleep(10 * (attempt + 1))
                continue
            raise RuntimeError(last_err)
    raise RuntimeError(last_err or "unknown error")


def paint_stage_job(job: dict) -> tuple[str, str]:
    """Generate a single stage raw master via images/edits if missing (or forced)."""
    raw_path = job["raw_path"]
    label = job["id"]
    if not job["force"] and is_valid_raw_master(raw_path):
        return label, "skip"
    os.makedirs(os.path.dirname(raw_path), exist_ok=True)
    t0 = time.time()
    try:
        r = call_openai_image_edit(job["ref_path"], job["prompt"])
        img_bytes = base64.b64decode(r["data"][0]["b64_json"])
        tmp_path = raw_path + ".tmp"
        with open(tmp_path, "wb") as f:
            f.write(img_bytes)
        os.replace(tmp_path, raw_path)
        meta_path = raw_path[:-4] + "-meta.json"
        with open(meta_path, "w", encoding="utf-8") as f:
            json.dump(
                {
                    "id": label,
                    "kind": job["kind"],
                    "stage": job["stage"],
                    "model": MODEL,
                    "size": SIZE,
                    "quality": "low",
                    "ref_path": os.path.relpath(job["ref_path"], ROOT).replace("\\", "/"),
                    "prompt": job["prompt"],
                    "usage": r.get("usage"),
                    "elapsed_s": round(time.time() - t0, 1),
                },
                f,
                ensure_ascii=False,
                indent=2,
            )
        return label, f"ok ({time.time() - t0:.1f}s)"
    except Exception as e:
        return label, f"ERROR: {e}"


def install_gp_banner(raw_path: str, dst_path: str, crop_y_frac: float = 0.5) -> None:
    """Exact crop + resize from gen_buildings_and_gp_art.py: 1536x1024 -> 1536x614 -> 640x256 RGB."""
    im = Image.open(raw_path).convert("RGB")
    w, h = im.size
    target_h = int(round(w / 2.5))  # 1536 -> 614
    if target_h <= h:
        slack = h - target_h
        y0 = max(0, min(slack, int(round(slack * crop_y_frac))))
        im = im.crop((0, y0, w, y0 + target_h))
    else:
        target_w = int(round(h * 2.5))
        x0 = (w - target_w) // 2
        im = im.crop((x0, 0, x0 + target_w, h))
    out = im.resize((640, 256), Image.LANCZOS)
    os.makedirs(os.path.dirname(dst_path), exist_ok=True)
    out.save(dst_path, "PNG")


def _load_font(size: int):
    for name in ("arial.ttf", "DejaVuSans.ttf", "segoeui.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except Exception:
            pass
    try:
        return ImageFont.load_default(size=size)
    except Exception:
        return ImageFont.load_default()


def load_kind_order_and_verify() -> list[str]:
    """Read canonical kind order from assets/data/great_projects.json and verify max_stages."""
    with open(GP_DATA_PATH, "r", encoding="utf-8") as f:
        data = json.load(f)
    order = data["kind_order"]
    for kind in order:
        expected = len(data["kinds"][kind]["stages"])
        actual = STAGE_SPECS[kind]["max_stages"]
        if expected != actual:
            raise RuntimeError(f"max_stages mismatch for {kind}: json={expected}, script={actual}")
    return order


def build_qc_contact_sheet(kind_order: list[str]) -> str:
    """Build 10-row QC contact sheet showing s0..s<max_stages> left-to-right for every Great Project."""
    font_title = _load_font(22)
    font_kind = _load_font(15)
    font_sub = _load_font(12)
    font_cell = _load_font(11)

    thumb_w, thumb_h = 360, 144  # exact 2.5:1 ratio
    col_gap = 12
    row_gap = 14
    label_col_w = 190
    pad = 20
    header_h = 46
    cell_label_h = 22
    row_h = thumb_h + cell_label_h + 10
    max_cols = 6  # s0..s5

    sheet_w = pad * 2 + label_col_w + max_cols * thumb_w + (max_cols - 1) * col_gap
    sheet_h = pad * 2 + header_h + len(kind_order) * row_h + (len(kind_order) - 1) * row_gap

    sheet = Image.new("RGBA", (sheet_w, sheet_h), (20, 14, 12, 255))
    draw = ImageDraw.Draw(sheet)

    draw.text(
        (pad, pad + 6),
        "Great Projects Stage-Evolving Panoramic Banners QC (10 kinds x s0..sN_k, 640x256 RGB, quality=low)",
        fill=(242, 219, 170, 255),
        font=font_title,
    )

    y = pad + header_h
    for kind in kind_order:
        spec = STAGE_SPECS[kind]
        max_s = spec["max_stages"]
        # Row background card
        draw.rectangle(
            [pad, y, sheet_w - pad, y + row_h],
            fill=(32, 21, 18, 255),
            outline=(102, 74, 42, 255),
            width=1,
        )
        # Left row header
        draw.text((pad + 10, y + 14), spec["name"], fill=(244, 222, 176, 255), font=font_kind)
        draw.text((pad + 10, y + 36), kind, fill=(182, 160, 128, 255), font=font_sub)
        draw.text(
            (pad + 10, y + 56),
            f"stages: s0..s{max_s} ({max_s + 1} imgs)",
            fill=(158, 138, 110, 255),
            font=font_sub,
        )
        crop_y = GP_BANNER_CROP_Y.get(kind, 0.5)
        draw.text((pad + 10, y + 76), f"crop_y: {crop_y:.2f}", fill=(138, 122, 98, 255), font=font_sub)

        for stage in range(0, max_s + 1):
            cx = pad + label_col_w + stage * (thumb_w + col_gap)
            cy = y + 5
            dst_path = os.path.join(OUT_GP_BANNERS, f"{kind}_s{stage}.png")
            if os.path.exists(dst_path):
                im = Image.open(dst_path).convert("RGBA").resize((thumb_w, thumb_h), Image.LANCZOS)
                sheet.alpha_composite(im, (cx, cy))
                border_col = (214, 174, 92, 255) if stage == max_s else (130, 98, 56, 255)
                draw.rectangle([cx, cy, cx + thumb_w - 1, cy + thumb_h - 1], outline=border_col, width=1)
            else:
                draw.rectangle([cx, cy, cx + thumb_w - 1, cy + thumb_h - 1], outline=(220, 60, 60, 255), width=2)
                draw.text((cx + 10, cy + 60), "MISSING", fill=(240, 90, 90, 255), font=font_kind)

            st_label = spec["labels"][stage]
            tag = f"s{stage}: {st_label}" + (" [REF]" if stage == max_s else "")
            if len(tag) > 48:
                tag = tag[:45] + "..."
            text_col = (244, 214, 132, 255) if stage == max_s else (225, 212, 190, 255)
            draw.text((cx + 2, cy + thumb_h + 4), tag, fill=text_col, font=font_cell)

        y += row_h + row_gap

    os.makedirs(os.path.dirname(QC_SHEET_PATH), exist_ok=True)
    sheet.convert("RGB").save(QC_SHEET_PATH, "PNG")
    return QC_SHEET_PATH


def build_jobs(kind_order: list[str], only_tokens: set[str], force: bool) -> list[dict]:
    jobs = []
    for kind in kind_order:
        spec = STAGE_SPECS[kind]
        max_s = spec["max_stages"]
        ref_path = os.path.join(RAW_GP_REF_DIR, f"{kind}.png")
        if not os.path.exists(ref_path):
            raise FileNotFoundError(f"Missing reference raw master: {ref_path}")
        for stage in range(0, max_s):
            sid = f"{kind}_s{stage}"
            if only_tokens and kind not in only_tokens and sid not in only_tokens:
                continue
            prompt = ANCHOR_PREFIX + spec["prompts"][stage] + ANCHOR_SUFFIX
            jobs.append(
                {
                    "id": sid,
                    "kind": kind,
                    "stage": stage,
                    "ref_path": ref_path,
                    "raw_path": os.path.join(RAW_GP_STAGE_DIR, f"{sid}.png"),
                    "dst_path": os.path.join(OUT_GP_BANNERS, f"{sid}.png"),
                    "prompt": prompt,
                    "force": force,
                }
            )
    return jobs


def main() -> int:
    assert QUALITY == "low", "QUALITY must remain 'low'"
    ap = argparse.ArgumentParser(description="Generate & install stage-evolving banners for all 10 Great Projects.")
    ap.add_argument("--dry", action="store_true", help="Print job counts and sample prompts without calling API.")
    ap.add_argument("--only", default="", help="Comma-separated kinds or kind_sN ids (e.g. dan_lo,hai_de_s0).")
    ap.add_argument("--force", action="store_true", help="Regenerate selected raw masters even if they already exist.")
    ap.add_argument("--install-only", action="store_true", help="Skip API calls; crop/copy and rebuild QC sheet.")
    ap.add_argument("--qc-only", action="store_true", help="Only rebuild the QC contact sheet.")
    ap.add_argument("--jobs", type=int, default=8, help="ThreadPoolExecutor worker count (default 8).")
    args = ap.parse_args()

    kind_order = load_kind_order_and_verify()

    if args.qc_only:
        out = build_qc_contact_sheet(kind_order)
        print(f"QC contact sheet written: {out}")
        return 0

    only_tokens = {t.strip() for t in args.only.split(",") if t.strip()}
    jobs = build_jobs(kind_order, only_tokens, args.force)

    if args.dry:
        print(f"Model={MODEL}, quality={QUALITY}, size={SIZE}")
        print(f"Total generated stage jobs selected: {len(jobs)} (plus 10 copied final stages = {len(jobs) + 10} total)")
        if jobs:
            print(f"\n--- Sample [{jobs[0]['id']}] ---")
            print(jobs[0]["prompt"])
        return 0

    errors = []
    if not args.install_only:
        todo = [j for j in jobs if j["force"] or not is_valid_raw_master(j["raw_path"])]
        print(
            f"Generating {len(todo)}/{len(jobs)} stage masters (model={MODEL}, quality={QUALITY}, size={SIZE}) "
            f"with ThreadPoolExecutor({args.jobs})...",
            flush=True,
        )
        if todo:
            with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as ex:
                for label, status in ex.map(paint_stage_job, todo):
                    print(f"  [{status}] {label}", flush=True)
                    if status.startswith("ERROR"):
                        errors.append((label, status))
        else:
            print("All selected stage masters already exist and are valid (skipping API calls).", flush=True)

    # Install cropped 640x256 banners for s0..s<max_stages - 1>
    installed_gen = 0
    for j in jobs:
        if is_valid_raw_master(j["raw_path"]):
            install_gp_banner(j["raw_path"], j["dst_path"], GP_BANNER_CROP_Y.get(j["kind"], 0.5))
            installed_gen += 1

    # Copy completed final stage <kind>.png -> <kind>_s<max_stages>.png
    copied_final = 0
    for kind in kind_order:
        max_s = STAGE_SPECS[kind]["max_stages"]
        src_final = os.path.join(OUT_GP_BANNERS, f"{kind}.png")
        dst_final = os.path.join(OUT_GP_BANNERS, f"{kind}_s{max_s}.png")
        if only_tokens and kind not in only_tokens and f"{kind}_s{max_s}" not in only_tokens:
            continue
        if not os.path.exists(src_final):
            raise FileNotFoundError(f"Missing completed final banner: {src_final}")
        shutil.copy2(src_final, dst_final)
        copied_final += 1

    print(
        f"Installed: generated_stages={installed_gen}/{len(jobs)}, copied_finals={copied_final}, "
        f"total_touched={installed_gen + copied_final}",
        flush=True,
    )

    qc_path = build_qc_contact_sheet(kind_order)
    print(f"QC contact sheet written: {qc_path}", flush=True)

    if errors:
        print(f"FAILED JOBS ({len(errors)}):", errors, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
