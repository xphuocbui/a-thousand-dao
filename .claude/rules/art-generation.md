---
paths:
  - "assets/portraits/**"
  - "assets/fighters/**"
  - "assets/icons/**"
  - "assets/map/**"
  - "assets/ui/**"
  - "assets/vfx/masks/**"
  - "tools/asset-pipeline/**"
  - "design/world/depth/art/**"
---

# Art & Image Generation Rules

- **Soulful, context-driven hand-authored prompts (ALL image assets — universal standing rule 2026-12-20):**
  - Never generate image assets from thin or repetitive template prompts. For **every** character fighter, portrait, place, artifact, technique, or other image asset, hand-author the prompt using the full surrounding world context (character's lore, personality, sect, realm, công pháp, signature weapon/items, mood, age, and story) so the result has soul and individuality.
  - **Identity consistency:** Always attach the character's canonical portrait (`Image 1`) when generating their combat fighter avatar so the portrait and fighter are unmistakably the same person.
- **Provider routing (user rulings 2026-12-06 & 2026-12-19/20):**
  - **OpenAI (`gpt-image-2`) is REQUIRED** for **character portraits, công pháp techniques, combat arts, wards, places, UI, traits, status/effect icons, and all other non-item visual assets**.
  - **Gemini (`image-generator`) is permitted ONLY for items** (named items, artifacts, equipment icons under `assets/icons/items/`). Never use Gemini for portraits, fighters, techniques, arts, wards, or other non-item assets.
  - **Branch exception (`feat/fight-vfx-sfx-rework`, D4 approved 2026-12-06):** **Gemini (`gemini-nano-banana-2.1`) is permitted ONLY for monochrome grayscale combat VFX luminance masks under `assets/vfx/masks/**`** (and staging under `build/vfx-sfx-staging/`). OpenAI (`gpt-image-2`) remains strictly required for all portraits, techniques, arts, wards, places, UI, traits, and status icons.
  - **Living Combat Fighters (D2 approved 2026-12-19/20) with automatic fallback:** Use **Codex subscription (`codex exec` + built-in `image_gen`) first** for full-body combat fighter sprites under `assets/fighters/**` (and staging under `build/living-fighters-*/`); when Codex quota is exhausted or fails, **automatically fall back to OpenAI API (`/v1/images/edits` with attached portrait + scale ref)** via `tools/asset-pipeline/fighters/paint_character.py`. Style C (`painted`, portrait-matching) takes priority across the cast before Chibi. OpenAI (`gpt-image-2`) remains strictly required for portraits, techniques, arts, wards, places, UI, traits, and status icons; Gemini remains restricted to items and VFX luminance masks.
- **Quality, cost & meter discipline:**
  - OpenAI batches: default to `quality: "low"` (`image-quality-low`); ask the user before using `medium` or `high`. State estimated cost upfront before running a batch (including repaints) and stop at any budget cap given.
  - Codex fighter batches: state estimated Codex subscription meter usage (5-hour and weekly share; ~1.2% 5-hour meter per picture, ~350–700 pictures/week shared with other Codex use) upfront before bulk runs, and stop at any paint cap given.
- **Style & install hygiene:**
  - Portraits use `XIANXIA_STYLE` + `USAGE` (`1024x1536` WebP q=90 installed to `assets/portraits/cast/<key>.webp` + indexed in `assets/portraits/portraits.json` + prompt archived under `design/world/depth/art/portraits/`).
  - Techniques, arts, wards, and items are installed at `128x128` RGB PNG (`LANCZOS`) matching existing reference style; always visually inspect and show renders to the user for review before installing into `assets/`.
  - **Living Combat Fighters (`assets/fighters/`):**
    - **Storage & index:** Store all fighter sprites, sway maps (`*-map.png`), outline distance maps (`*-out.png`), optional weapon cutouts, and metadata exclusively under dedicated `assets/fighters/` indexed by `assets/fighters/fighters.json` — **never inside `assets/portraits/`**. Stage work-in-progress outputs under `build/living-fighters-*/`.
    - **Custom per-character poses, proportions & presence quality gate (user ruling 2026-12-20):** **Every fighter gets a custom, character-authored pose written in its own prompt** (derived from the character's lore, personality, weapon, sect, realm, công pháp, age, and build — never recycled from fixed pose templates). Always attach the character's canonical portrait as `Image 1`. When passing an existing approved fighter (`Image 2`) as a reference, use it **strictly for camera distance, figure height, lighting brightness, and painterly finish** (never to copy pose). Painted Style C (`painted`, default) fighters require **~7–7.5 head adult proportions** (never miniature/big-headed), **natural poised stances** (never forced unnatural lunges or deep crouches that inflate scaled body size), **readable front-lit contrast on dark backdrops** (light-to-middle figure values, lightest face, light linings/inner robes on dark-clad characters), **no blinking** (banned by user ruling 2026-12-19), and auto-rigged named socket + sway/outline maps. Paint one fighter per picture with whole body, feet, and weapon inside frame on consistent eye/foot lines.
    - **Batching & rollout order (D3):** Roll out custom-posed fighters in **batches of ~50**: top **38 named characters** first, then the remaining cast in **Style C (`painted`, priority)**, then **Style A (`chibi`)** — authoring a bespoke pose prompt per character rather than reusing fixed archetype pose templates. Every batch must pass automated checks (single person, unclipped body/feet/weapon, clean edge, presence metrics) and a **visual contact sheet inspected on the real darkened combat backdrop** beside source portraits before advancing to the next batch.
