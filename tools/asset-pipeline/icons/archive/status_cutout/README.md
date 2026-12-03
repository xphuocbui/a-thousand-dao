# Archived Status Cutout Icons (`status_cutout`)

This archive holds **34 processed 128x128 transparent RGBA cutout PNGs** (`status_*.png`) and their visual QC contact sheet ([status-cutout-archive-qc.png](status-cutout-archive-qc.png)).

## Origin & Processing Specs

- **Raw masters (gitignored):** All 34 raw 1024x1024 master PNGs and their `*-meta.json` files remain intact in `tools/asset-pipeline/icons/ai/openai/status_cutout/`.
- **Post-processing:** Processed with the exact chroma-keying, edge-localized despill, alpha trim (`alpha > 16`), and `112x112` centered-in-`128x128` RGBA (`8px` transparent margin, LANCZOS downscale, faint halo cleanup `< 12`) pipeline from `tools/asset-pipeline/icons/gen_combat_status_icons.py`.
- **Verification:** All 34/34 archived PNGs are `128x128` `RGBA` with `alpha_min == 0` and all four corners `alpha == 0`.
- **Contact sheet:** `status-cutout-archive-qc.png` previews all 34 cutouts at `64px` on dark rosewood (`#1B130E`), `32px` on dark rosewood (`#1B130E`), and `32px` on warm parchment (`#ECE5D3`).

## Chroma-Key Breakdown (34 Icons)

- **Green (`#00FF00`, 27 icons):**
  `status_afraid`, `status_bleed`, `status_blinded`, `status_bound`, `status_charmed`, `status_drowned`, `status_eroded`, `status_exposed`, `status_ghost_fire`, `status_heat_haze`, `status_hooked`, `status_leaking_ward`, `status_off_guard`, `status_possessed`, `status_pressed`, `status_qi_disruption`, `status_rift`, `status_sealed_meridian`, `status_sealed_qi`, `status_silence`, `status_slackened_soul`, `status_sleep`, `status_slowed_time`, `status_sundered`, `status_veiled`, `status_weighed`, `status_withering`
- **Magenta (`#FF00FF`, 5 icons):**
  `status_drunk`, `status_fogged`, `status_heavy_breath`, `status_snared`, `status_stagnation`
- **Blue (`#0000FF`, 2 icons):**
  `status_corpse_rot`, `status_paralytic`

## Re-Installing Later

To install any or all of these icons into the game later, copy the desired `status_*.png` files from this directory to `assets/icons/status/` (and wire them into your status/HUD data or atlas as needed).
