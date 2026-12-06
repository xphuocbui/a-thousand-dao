---
paths:
  - "assets/portraits/**"
  - "assets/icons/**"
  - "assets/map/**"
  - "assets/ui/**"
  - "tools/asset-pipeline/**"
  - "design/world/depth/art/**"
---

# Art & Image Generation Rules

- **Provider routing (user ruling 2026-12-06):**
  - **OpenAI (`gpt-image-2`) is REQUIRED** for **character portraits, công pháp techniques, combat arts, wards, places, UI, traits, status/effect icons, and all other non-item visual assets**.
  - **Gemini (`image-generator`) is permitted ONLY for items** (named items, artifacts, equipment icons under `assets/icons/items/`). Never use Gemini for portraits, techniques, arts, wards, or other non-item assets.
- **Quality & cost discipline:**
  - Default to OpenAI `quality: "low"` (`image-quality-low`); ask the user before using `medium` or `high`.
  - State estimated cost upfront before running a batch (including repaints) and stop at any budget cap given.
- **Style & install hygiene:**
  - Portraits use `XIANXIA_STYLE` + `USAGE` (`1024x1536` WebP q=90 installed to `assets/portraits/cast/<key>.webp` + indexed in `assets/portraits/portraits.json` + prompt archived under `design/world/depth/art/portraits/`).
  - Techniques, arts, wards, and items are installed at `128x128` RGB PNG (`LANCZOS`) matching existing reference style; always visually inspect and show renders to the user for review before installing into `assets/`.
