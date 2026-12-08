"""Build high-resolution side-by-side Pilot comparison contact sheets.

Generates:
  - build/place-art-pipeline/pilot_comparison_1.png (first 2 pilot regions)
  - build/place-art-pipeline/pilot_comparison_2.png (last 2 pilot regions)

For each region, displays 2 rows x 3 columns (6 panels):
  - Top-left panel: EXISTING assets/art/places/<anchor_id>.webp banner from that region (gold border)
  - Remaining 5 panels: 5 NEW Pilot WebPs from build/place-art-pipeline/webp/<id>.webp
Each panel includes a crisp dark caption bar with id, name, kind, main good, essence density, and KB.

Usage (repo root):
  python -I tools/asset-pipeline/places/build_pilot_comparison.py
"""
import json
import os
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
STAGE_DIR = os.path.join(ROOT, "build", "place-art-pipeline")
WEBP_DIR = os.path.join(STAGE_DIR, "webp")
GAME_DIR = os.path.join(ROOT, "assets", "art", "places")
PROMPTS_PATH = os.path.join(HERE, "pilot_20_prompts.json")
DOSSIERS_PATH = os.path.join(STAGE_DIR, "dossiers.json")
CONT_PATH = os.path.join(ROOT, "assets", "data", "world_continent.json")
PROVS_PATH = os.path.join(ROOT, "assets", "data", "world_provinces.json")

TILE_W, TILE_H = 640, 360  # crisp 16:9 tiles
CAP_H = 52
PAD = 18
HDR_H = 44
BG = (20, 22, 26)
CAP_BG = (30, 33, 40)
ANCHOR_CAP_BG = (52, 42, 22)
ANCHOR_BORDER = (224, 180, 74)
PILOT_BORDER = (80, 88, 102)
TEXT_MAIN = (242, 240, 232)
TEXT_SUB = (182, 190, 204)
TEXT_GOLD = (248, 214, 118)


def load_font(size, bold=False):
    candidates = [
        "C:/Windows/Fonts/segoeuib.ttf" if bold else "C:/Windows/Fonts/segoeui.ttf",
        "C:/Windows/Fonts/arialbd.ttf" if bold else "C:/Windows/Fonts/arial.ttf",
    ]
    for p in candidates:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except OSError:
                pass
    return ImageFont.load_default()


def build_sheet(region_specs, pilot_by_region, dossiers_by_id, cont_by_id, prov_by_place, out_path):
    f_hdr = load_font(19, bold=True)
    f_title = load_font(16, bold=True)
    f_sub = load_font(13, bold=False)

    cols = 3
    rows_per_reg = 2
    cell_w = TILE_W
    cell_h = TILE_H + CAP_H

    sheet_w = PAD + cols * (cell_w + PAD)
    reg_block_h = HDR_H + rows_per_reg * (cell_h + PAD) + 10
    sheet_h = PAD + len(region_specs) * reg_block_h

    canvas = Image.new("RGB", (sheet_w, sheet_h), BG)
    draw = ImageDraw.Draw(canvas)

    y_cur = PAD
    for rspec in region_specs:
        rid = int(rspec["region_id"])
        aid = int(rspec["anchor_id"])
        anc_p = cont_by_id[aid]
        reg_places = pilot_by_region[rid]
        reg_name = dossiers_by_id[reg_places[0]["id"]]["region_name"]
        reg_gloss = dossiers_by_id[reg_places[0]["id"]]["region_gloss"]

        # Region section banner
        draw.rectangle([PAD, y_cur, sheet_w - PAD, y_cur + HDR_H - 6], fill=(34, 38, 46))
        draw.text(
            (PAD + 14, y_cur + 7),
            f"REGION {rid:02d}: {reg_name} ({reg_gloss})  —  Top-Left: EXISTING Banner #{aid} | Right & Row 2: 5 NEW Pilot Paintings (gpt-image-2.6-sunburst low, 1536x864 WebP q=84)",
            fill=TEXT_GOLD,
            font=f_hdr,
        )
        y_cur += HDR_H

        # Assemble 6 cards: [anchor] + 5 pilot places
        cards = []
        anc_path = os.path.join(GAME_DIR, f"{aid}.webp")
        anc_kb = os.path.getsize(anc_path) / 1024.0
        anc_pr = prov_by_place.get(aid)
        anc_good = anc_pr["stats"].get("main_good", "-") if anc_pr else "-"
        cards.append(
            {
                "is_anchor": True,
                "img_path": anc_path,
                "line1": f"EXISTING ANCHOR #{aid}: {anc_p['name']} [{anc_p['kind']}]",
                "line2": f"R{rid:02d} | good={anc_good} | D={anc_p.get('density', 0):.2f} | {anc_kb:.1f} KB (existing assets/art/places)",
            }
        )

        for pl in reg_places:
            pid = int(pl["id"])
            dos = dossiers_by_id[pid]
            w_path = os.path.join(WEBP_DIR, f"{pid}.webp")
            kb = os.path.getsize(w_path) / 1024.0
            mg = dos["province"]["main_good"] if dos.get("province") else "-"
            cards.append(
                {
                    "is_anchor": False,
                    "img_path": w_path,
                    "line1": f"NEW #{pid}: {pl['name']} [{pl['kind']}]",
                    "line2": f"{dos['gloss']} | good={mg} | D={dos['qi']['density']:.2f} ({dos['qi']['dominant_element_label']}) | {kb:.1f} KB",
                }
            )

        for idx, card in enumerate(cards):
            r = idx // cols
            c = idx % cols
            x0 = PAD + c * (cell_w + PAD)
            y0 = y_cur + r * (cell_h + PAD)

            im = Image.open(card["img_path"]).convert("RGB").resize((TILE_W, TILE_H), Image.LANCZOS)
            canvas.paste(im, (x0, y0))

            cap_bg = ANCHOR_CAP_BG if card["is_anchor"] else CAP_BG
            border = ANCHOR_BORDER if card["is_anchor"] else PILOT_BORDER
            draw.rectangle([x0, y0 + TILE_H, x0 + cell_w - 1, y0 + cell_h - 1], fill=cap_bg)
            draw.rectangle([x0, y0, x0 + cell_w - 1, y0 + cell_h - 1], outline=border, width=3 if card["is_anchor"] else 1)

            draw.text((x0 + 10, y0 + TILE_H + 6), card["line1"], fill=TEXT_GOLD if card["is_anchor"] else TEXT_MAIN, font=f_title)
            draw.text((x0 + 10, y0 + TILE_H + 28), card["line2"], fill=TEXT_SUB, font=f_sub)

        y_cur += rows_per_reg * (cell_h + PAD) + 10

    canvas.save(out_path, "PNG")
    print(f"Wrote {out_path} ({canvas.size[0]}x{canvas.size[1]}, {os.path.getsize(out_path)/1e6:.2f} MB)")


def main():
    prompts_raw = json.load(open(PROMPTS_PATH, encoding="utf-8"))
    dossiers_raw = json.load(open(DOSSIERS_PATH, encoding="utf-8"))["places"]
    cont_raw = json.load(open(CONT_PATH, encoding="utf-8"))["places"]
    provs_raw = json.load(open(PROVS_PATH, encoding="utf-8"))["provinces"]

    dossiers_by_id = {int(p["id"]): p for p in dossiers_raw}
    cont_by_id = {int(p["id"]): p for p in cont_raw}
    prov_by_place = {}
    for pr in provs_raw:
        if pr.get("seat_place") is not None:
            prov_by_place[int(pr["seat_place"])] = pr
        for pl in pr.get("places", []):
            prov_by_place[int(pl["id"])] = pr

    pilot_by_region = {}
    for pl in prompts_raw["places"]:
        pilot_by_region.setdefault(int(pl["region"]), []).append(pl)

    regs = prompts_raw["pilot_regions"]
    build_sheet(regs[:2], pilot_by_region, dossiers_by_id, cont_by_id, prov_by_place, os.path.join(STAGE_DIR, "pilot_comparison_1.png"))
    build_sheet(regs[2:], pilot_by_region, dossiers_by_id, cont_by_id, prov_by_place, os.path.join(STAGE_DIR, "pilot_comparison_2.png"))


if __name__ == "__main__":
    main()
