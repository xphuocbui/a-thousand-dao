# Living Fighters v2 Specification (`main-rust` / Rust + Electron + Three.js WebGL2)

> **Status:** Authoritative Reverse-Engineered Implementation Spec (v2.0, 2026-12-28)
> **Source Provenance:** Reverse-engineered from legacy Godot branch `feat/living-fighters` (`882537a2c`..`77e57e00d`, 10 commits) and reconciled against `main-rust` `v2/` (Rust `1.100.1` + Electron `45.8.2` + React `19.3.1` + Vite `8.4.5` + Three.js `0.188.0` `WebGLRenderer` + GLSL).
> **Binding Rules:** [`v2/AGENTS.md`](../../v2/AGENTS.md), [`fighter-look-decision.md`](file:///C:/Users/xphuo/.claude/projects/C--Users-xphuo-IdeaProjects-my-game/memory/fighter-look-decision.md), `no-spatial-fight.md`, `no-environment-conditions.md`, `design/ux/fight-screen.md` (D1–D8 Living Fighters contract).

---

## 1. Executive Summary & Provenance

### 1.1 Branch Provenance (`feat/living-fighters`: `882537a2c..77e57e00d`)

The Living Fighters overhaul was prototyped, asset-populated, and verified in Godot (`165/165` GdUnit4 PASS, `0` L10N violations) across ten commits on `feat/living-fighters`:

| Commit | Scope Reverse-Engineered |
|---|---|
| `882537a2c` | D1–D8 Fight Screen UX contract (`design/ux/fight-screen.md`) & D2 art-generation rules |
| `874ee388c` | Fighter auto-rigging pipeline (`tools/asset-pipeline/fighters/`) & initial 12 rigged fighters (`2` demo + `10` masters) |
| `e0a526c81` | Modular `src/ui/fight/living/` subsystem, `living_*.gdshader`, `FightScreen` Duel Scroll wiring, `fighter_style` setting + EN/VI L10N |
| `33753ba8d` | Universal soulful context-driven art rule & Codex → OpenAI API fallback pipeline |
| `bbb889e01` | Full Step 6a roster in `assets/fighters/fighters.json` (`51` Style C, `2` Chibi, `6` D7 presets, `31` bosses/beasts) |
| `49023eb04` | D7 New Game birth presets (`GameMenu`/`MapScreen`), all 31 bosses/beasts resolution, `4×` wall-clock flash guard, smooth KO settle |
| `c6b7f8b80` | Painterly GPU shader pass for `living_realm_presence.gdshader` & procedural art shaders (see VFX Quality Ruling below) |
| `cdf35c538` | Logged Step 6a completion & user's 2026-12-20 VFX quality rework ruling |
| `994c5c03f` | Archived 39 bespoke prompts & PoC notes (`design/world/depth/art/fighters/`) |
| `77e57e00d` | Synced v2 carry-over TODOs (`production/todo.md` §11) before settling Godot branch |

### 1.2 VFX Quality Ruling (2026-12-20) — What to Port vs. What NOT to Port

The user explicitly reviewed the Godot procedural combat-art shaders on 2026-12-20 and ruled that **body-attached Living Fighters craft MUST be ported, while rough procedural combat-art shaders MUST NOT replace v2's production combat VFX pipeline**:

| Disposition | Scope | Rationale & v2 Target |
|---|---|---|
| **PORT DIRECTLY** | **Assets & Manifest:** `assets/fighters/fighters.json` + `51` Style C painted fighters + `2` Chibi fighters + `15` two-phase tribulation bosses + `16` spirit beasts + `6` D7 player presets *(already extracted into `main-rust` `assets/fighters/`)* | Engine-agnostic art & rig maps (`16.55 MiB`, 0 `.import` files) |
| **PORT DIRECTLY** | **Fighter Core & Contracts:** 11-socket contract (`ground`, `core`, `chest`, `head`, `hand`, `weapon_base`, `weapon_tip`, `back`, `above`, `outline`, `loose`), fixed 11-layer depth stack, Side-B canonical `flip_x` mirroring, `LivingFighterVisual`, `BossFighterVisual`, and D4 `PortraitCardVisual` fallback | Drops cleanly into `v2`'s `FighterVisual` abstraction (`fighter_visual.ts`) |
| **PORT DIRECTLY** | **D1 Body-Attached Living FX:** `WardShellFx` (`10` canonical looks, up to `3` concentric shells, ground-up raise, hit ripple, `<= 30%` cracks, ballistic shatter shards), `FormationRingFx` (squashed Bagua ground plate + live diagram nodes/links/polarity glyphs/firing pillars/feed orbs), `FlyingWeaponFx` (6-phase *ngự kiếm* + `open_tex` detach/re-attach + procedural spirit blade fallback), tasteful `RealmPresenceFx` (5 cultivation tiers + braided 1–3 roots, suppressed on bosses), dual back/front instanced element motes, 5 body-worn statuses (`burn`, `frost`, `poison`, `bound`, `soul_slip`), smooth KO defeat settle (`0.65 s`), and wall-clock `_realT` decoupled from `1×/2×/4×` speed | Gives every cultivator & boss organic xianxia physicality without fighting combat-art VFX |
| **PORT DIRECTLY** | **UI, Settings & D7 Presets:** Small square portraits (`64×64` @1080p / `48×48` @720p) beside HP bars on living/boss sides only (`0 px` collapsed on D4 fallback), `fighter_style` setting (`style_c` / `chibi`, strictly one style on screen at a time), `Diagram: Off` stage expansion, and D7 6 New Game birth presets (`FighterPresetPicker.tsx` inside `TitleNewGameModal.tsx`) | Full UX parity with `design/ux/fight-screen.md` & `fighter-look-decision.md` |
| **DO NOT PORT** | Godot's rough procedural combat-art shaders & controller: `living_slash_arc.gdshader`, `living_palm.gdshader`, `living_lightning.gdshader`, `living_flow_stream.gdshader`, `living_growth_fx.gdshader`, `living_fall_sound_spirit.gdshader`, `living_floor_fx.gdshader`, `living_thin_hit.gdshader`, and `living_art_effects.gd` | **Preserve and anchor `v2`'s existing production 17-shader + 98-painted-flipbook + 28-archetype + 14-xianxia-rig + dual-layer `<= 3 flashes/s` VFX pipeline (`FightMeshBank`, `vfx_timeline.ts`, `WallBeatFlashGate`) directly onto Living Fighters' live sockets** (`weapon_tip`/`hand` launch, `chest`/`head`/`ground` impact, `back` aura) |

---

## 2. Asset & Manifest Contract (`assets/fighters/fighters.json`)

### 2.1 On-Disk Inventory & Packaging Status

`assets/fighters/` is already synced onto `main-rust` (`16.55 MiB` total: `1` `.json` [`0.12 MiB`], `59` `.webp` [`12.99 MiB`], `110` `.png` [`3.44 MiB`], `0` Godot `.import` sidecars):

| Category | Count | Source Breakdown / Details |
|---|---:|---|
| **Style C Painted Fighters** (`painted`) | **51** | `2` `demo_approved` (`lang_hong_tieu`, `so_ngoc_ho`), `10` `master_codex_v1`, `33` `top38_soulful_v1`, `6` `d7_presets_soulful_v1` |
| **Style A Chibi Fighters** (`chibi`) | **2** | `lang_hong_tieu`, `so_ngoc_ho` (all other fighters gracefully fall back to D4 `PortraitCardVisual` when `fighter_style == "chibi"` until Step 6c populates the chibi cast) |
| **Detached Weapon Pieces** (`weapon_piece`) | **1** | `lang_hong_tieu` (both `painted` & `chibi`); all other blade-art fighters use `FlyingWeaponFx`'s procedural spirit-blade shader mode (`uProceduralBlade = 1.0`) |
| **Two-Phase Tribulation Bosses** (`bosses`, `kind: "tribulation"`) | **15** | `storm_tex` (`assets/portraits/tribulation/<id>.webp`) + `lord_tex` (`...__p2.webp`), `1024×1536`, `design_height: 430` |
| **Single-Phase Spirit Beasts** (`bosses`, `kind: "beast"`) | **16** | `tex` / `lord_tex` (`assets/portraits/beasts/<id>.webp`), `1024×1536`, `design_height: 400` |
| **D7 Player Birth Presets** (`player_presets`) | **6** | `tan_tu_m`, `tan_tu_f`, `tong_mon_m` *(default)*, `tong_mon_f`, `gia_toc_m`, `gia_toc_f` |
| **Master Archetypes** (`master_archetypes`) | **10** | `poised_swordsman`, `polearm_warrior`, `silk_swordswoman`, `elder_taoist`, `elder_healer`, `scholar_musician`, `talisman_priest`, `body_fist`, `shadow_cultivator`, `young_prodigy` |

### 2.2 Manifest Schema (`assets/fighters/fighters.json`)

```jsonc
{
  "schema_version": 1,
  "canonical_facing": "right",
  "styles": {
    "painted": { "design_height": 290, "tuned_height": 388, "work_body_height": 980, "dir": "res://assets/fighters/painted/" },
    "chibi":   { "design_height": 235, "tuned_height": 300, "work_body_height": 760, "dir": "res://assets/fighters/chibi/" }
  },
  "master_archetypes": { "<arch_id>": { "master_key": "...", "master_name": "...", "label": "...", "weapon_kind": "..." } },
  "fighters": {
    "<fighter_key>": {
      "name": "Lăng Hồng Tiêu",
      "archetype": "crimson_swordswoman_ref",
      "is_master": true,
      "source": "demo_approved",
      "painted": {
        "tex": "res://assets/fighters/painted/<key>.webp",
        "sway_map": "res://assets/fighters/painted/<key>-map.png",
        "outline_map": "res://assets/fighters/painted/<key>-out.png",
        "w": 1216, "h": 1520, "m": 272,
        "pic_w": 671, "pic_h": 974, "body_h": 974.0,
        "has_weapon": true,
        "stand": [332.0, 960.0],
        "body": [360.0, 500.0],
        "focus": [524.0, 172.0, 664.0, 8.0],
        "sockets": {
          "core": [400.0, 357.0], "chest": [368.0, 235.0], "head": [335.0, 92.0], "neck": [350.0, 175.0],
          "hand": [490.0, 218.0], "weapon_base": [490.0, 218.0], "weapon_tip": [666.0, 5.0],
          "ground": [332.0, 960.0], "back": [95.3, 186.3], "above": [335.0, -122.3]
        },
        "weapon_piece": {
          "open_tex": "res://assets/fighters/painted/<key>-open.webp",
          "open_sway_map": "res://assets/fighters/painted/<key>-open-map.png",
          "open_outline_map": "res://assets/fighters/painted/<key>-open-out.png",
          "weapon_tex": "res://assets/fighters/painted/<key>-weapon.webp",
          "weapon_held_tex": "res://assets/fighters/painted/<key>-weapon-held.webp",
          "x": 411, "y": -40, "hilt": [490, 218], "tip": [666, 5]
        }
      },
      "chibi": { /* optional, identical shape */ }
    }
  },
  "bosses": {
    "<boss_key>": {
      "kind": "tribulation" | "beast",
      "element": "bang",
      "storm_tex": "res://assets/portraits/tribulation/<id>.webp",   // tribulation only (15)
      "lord_tex":  "res://assets/portraits/tribulation/<id>__p2.webp",
      "tex":       "res://assets/portraits/beasts/<id>.webp",        // beast only (16)
      "w": 1024, "h": 1536, "m": 0, "pic_w": 1024, "pic_h": 1536,
      "design_height": 430, // 430 tribulation, 400 beast
      "stand": [512.0, 1536.0],
      "sockets": { "ground": [...], "head": [...], "neck": [...], "chest": [...], "core": [...], "hand": [...], "weapon_base": [...], "weapon_tip": [...], "back": [...], "above": [...] }
    }
  },
  "player_presets": {
    "tan_tu_m":   "m_youth_loose_low_0",
    "tan_tu_f":   "f_youth_loose_low_0",
    "tong_mon_m": "m_youth_minor_chinh_low_0",
    "tong_mon_f": "f_youth_minor_chinh_low_0",
    "gia_toc_m":  "m_youth_minor_trung_low_0",
    "gia_toc_f":  "f_youth_minor_trung_low_0"
  },
  "default_player_preset": "tong_mon_m"
}
```

### 2.3 Path Normalization, Rig-Map Channel Semantics & Packaging

1. **Path normalization (`normalizeFighterAssetUrl`):** Strip leading `res://`, strip any leading `/`, and resolve to `/${rel}` (e.g. `res://assets/fighters/painted/lang_hong_tieu.webp` → `/assets/fighters/painted/lang_hong_tieu.webp`). Never emit `res://` to `fetch()` or `<img>`.
2. **Texture formats & channel semantics (`tools/asset-pipeline/fighters/autorig.py`):**
   - **Padded sprite (`<key>.webp`, `<key>-open.webp`):** Straight RGBA (`q=94`) padded by `m` transparent pixels on all four sides (`w = pic_w + 2*m`, `h = pic_h + 2*m`) with RGB color-bleed into transparent border pixels so mipmapped linear filtering has zero dark fringes. Upload with `THREE.NoColorSpace` (raw sRGB pass-through matching all v2 fight shaders), `generateMipmaps = true`, `minFilter = THREE.LinearMipmapLinearFilter`.
   - **Sway / Looseness map (`<key>-map.png`, `<key>-open-map.png`):** Lossless RGBA PNG, uploaded **linear raw (`NoColorSpace`, `generateMipmaps = false`, `LinearFilter`, `ClampToEdgeWrapping`)**:
     - **`R` (`0..1`):** Cloth/hair looseness amplitude (0 = rigid torso/head, 1 = free hem/ribbons/hair tips).
     - **`G` (`0..1`):** Normalized chain distance from anchor (`along = G * 600.0` drives traveling wave phase).
     - **`B`, `A` (`0..1`):** Packed 2D cloth/hair flow vector (`run = (BA - 0.5) * 2.0`, perpendicular `across = (-run.y, run.x)`).
     - *Critical WebGL rule:* Upload `-map.png` with `premultiplyAlpha = false`! Because channel `A` stores `run.y` (NOT alpha!), premultiplying RGB by A would corrupt `R`, `G`, and `B`!
   - **Outline SDF (`<key>-out.png`, `<key>-open-out.png`):** Lossless 8-bit grayscale (`L` → sampled via `.r`), `0.0` inside body silhouette, `1.0` at outer margin `m` (`d_px = texture(uOutside, uv).r * (margin * px)`). Upload with `NoColorSpace`, `generateMipmaps = false`, `LinearFilter`, `ClampToEdgeWrapping`.
   - **Weapon piece (`-weapon.webp`, `-weapon-held.webp`):** Extracted flying weapon sprite; `hilt` and `tip` in manifest are in picture-space pixels, converted to weapon-local pixels via `hilt_local = hilt - vec2(x, y)` and `tip_local = tip - vec2(x, y)`.
3. **Vite & Electron `app://` Packaging:**
   - **Vite dev/preview:** `v2/apps/web/vite.config.ts` (`serveRepoAssetsPlugin`) already serves `<repo>/assets/*` at `/assets/*` with MIME types for `.json`, `.png`, `.webp`, `ETag`, and `Cache-Control`.
   - **Electron desktop (`app://`):** `v2/apps/desktop/src/main/app-protocol.ts` serves `/assets/*` from `resolveAssetsRoot()` (`process.resourcesPath/assets` when packaged, `<repo>/assets` in dev).
   - **Electron packager:** `v2/apps/desktop/scripts/pack-dir.mjs` recursively copies `<repo>/assets/**` into `resources/assets/**` while excluding `.import`, `icons/dao_do/_src`, legacy map JPGs, and superseded `portraits/cast/*__p1.webp`. Therefore `resources/assets/fighters/**` is automatically packaged with zero changes to `pack-dir.mjs` (verify in packaged smoke test!).

---

## 3. Rust `sim-api` & `sim-session` Contract

All Rust changes strictly respect `v2/AGENTS.md` (`#![forbid(unsafe_code)]`, zero `serde_json::Value` in `sim-api`, `ts-rs` v12 export, `<= 780` LOC hard cap per production `.rs` file excluding `#[cfg(test)]`).

### 3.1 Additive Optional Fields on `FighterLookDto` (`v2/crates/sim-api/src/view_fight.rs`)

Add 11 additive, wire-compatible optional fields to `FighterLookDto` (every field carries `#[serde(default)]` and `#[ts(optional = nullable)]` so existing snapshots, fixtures, and tests continue deserializing cleanly):

```rust
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct FighterLookDto {
    // ... existing 15 fields unchanged ...

    /// Authored cast key (e.g. `"lang_hong_tieu"`) for direct Style C / Chibi lookup.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub cast_key: Option<String>,
    /// Gender token (`"male"` | `"female"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub gender: Option<String>,
    /// True when this side is a spirit beast (`PersonRecord.is_beast`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub is_beast: Option<bool>,
    /// Beast species/family slug (`PersonRecord.species`, e.g. `"bach_ho_vuong"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub species: Option<String>,
    /// Explicit tribulation boss or beast manifest key (e.g. `"tk_huyen_bang_loi"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub boss_id: Option<String>,
    /// True when this side represents a Heavenly Tribulation entity.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub is_tribulation: Option<bool>,
    /// True when this side is the active mortal player character (`PersonRecord.is_player`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub is_player: Option<bool>,
    /// Persisted D7 player birth preset key (`"tan_tu_m"`..`"gia_toc_f"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub fighter_preset: Option<String>,
    /// Equipped weapon base/category hint (`"sword"`, `"polearm"`, `"flute"`, `"talisman"`, `"none"`, etc.).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub weapon_type: Option<String>,
    /// Up to 3 canonical normalized spirit-root element slugs (`["hoa", "loi"]`) for braided RealmPresenceFx.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub root_elements: Option<Vec<String>>,
    /// Primary active ward visual look hint (`"brass_bell"`, `"jade_lotus"`, ..., `"porcelain"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub ward_style_hint: Option<String>,
}
```

**Population in `v2/crates/sim-session/src/views/fight.rs` (`fighter_look()`):**
- `cast_key`: `p.cast_key.clone()`
- `gender`: `p.gender.clone()`
- `is_beast`: `Some(p.is_beast)`
- `species`: `p.species.clone()`
- `boss_id`: resolved from tribulation context (`tk_*`) or `p.is_beast` → `p.species` / `p.cast_key`
- `is_tribulation`: `Some(is_trib)` (set when building tribulation wave/replay playbacks, `Some(false)` for normal duels)
- `is_player`: `Some(p.is_player)`
- `fighter_preset`: `p.extras.get("fighter_preset").and_then(Value::as_str).map(str::to_owned)` (when `p.is_player` and absent on legacy saves, infer deterministically from `origin` + `gender` or fall back to `"tong_mon_m"`)
- `weapon_type`: inspected from equipped `weapon` slot item's `base_id`/`kind` in `db.items`
- `root_elements`: up to 3 top-weight canonical element slugs extracted from `p.linh_can` (falling back to `[primary_element(p)]`)
- `ward_style_hint`: mapped from the fighter's primary equipped/compiled ward ID or `None` (client resolves via exact `LivingPalette` ward look rules)

### 3.2 Additive Optional Fields on `Command::NewGame` (`v2/crates/sim-api/src/command.rs`)

Add two optional fields to `Command::NewGame`:

```rust
        /// Optional D7 player combat appearance preset (`"tan_tu_m"`..`"gia_toc_f"`).
        #[serde(default)]
        #[ts(optional = nullable)]
        fighter_preset: Option<String>,
        /// Optional verified youth type portrait key matching the chosen preset (e.g. `"m_youth_minor_chinh_low_0"`).
        #[serde(default)]
        #[ts(optional = nullable)]
        portrait_key: Option<String>,
```

### 3.3 Persistence on `PersonRecord` & Validation

1. **Canonical D7 allowlist (6 entries, zero arbitrary filesystem paths):**
   - `"tan_tu_m"` ↔ `"m_youth_loose_low_0"`
   - `"tan_tu_f"` ↔ `"f_youth_loose_low_0"`
   - `"tong_mon_m"` ↔ `"m_youth_minor_chinh_low_0"` *(default)*
   - `"tong_mon_f"` ↔ `"f_youth_minor_chinh_low_0"`
   - `"gia_toc_m"` ↔ `"m_youth_minor_trung_low_0"`
   - `"gia_toc_f"` ↔ `"f_youth_minor_trung_low_0"`
2. **Resolution & validation at `spawn_player` / `worldgen`:**
   - If `opts.fighter_preset` is `Some(k)` and matches the 6-entry allowlist, use `k`. Otherwise auto-derive from `(origin_id, gender)` → default `"tong_mon_m"`.
   - Persist `p.extras.insert("fighter_preset".to_owned(), Value::String(canon_preset.to_owned()))`.
   - Determine `portrait_key`: if `opts.portrait_key` matches one of the 6 allowlisted keys (or verified in `portraits.json`'s `type` list), use it; else derive the paired portrait key from `canon_preset`.
   - Set `p.portrait_path = Some(format!("assets/portraits/type/{verified_key}.webp"))`. Because `views/portraits.rs:94` (`resolve_portrait_path_with_data`) already honors verified `person.portrait_path` first, the player's chosen D7 portrait automatically appears consistently across Character Sheet, HUD, Fight Vitals small portrait, and D4 fallback.
   - **Zero `rng` draws:** Preset & portrait assignment consumes zero `GodotPcg32` calls, preserving bit-exact worldgen determinism for every seed.
   - **Save compatibility:** `PersonRecord.extras` and `portrait_path` already round-trip through `TTD2` (`lz4_flex` JSON) saves with zero schema version bump.

### 3.4 `settings.fighter_style` Normalization (`v2/crates/sim-api/src/settings.rs`)

- **Canonical stored value in v2:** `"style_c"` (default) or `"chibi"`.
- **Normalization helper (`normalize_fighter_style(raw: &str) -> Option<&'static str>`):**
  - Trim & ASCII-lowercase:
    - `"style_c" | "painted"` → `Some("style_c")` *(accepts Godot v1 `"painted"` alias seamlessly for save/settings migration and direct API callers)*
    - `"chibi"` → `Some("chibi")`
    - anything else → `None` *(preserves previous setting value in `apply_patch`, or defaults to `"style_c"` on struct load)*
- `SettingsView::default().fighter_style` remains `"style_c"`. Never mutates `sim_hash` (ADR-0007).

### 3.5 `lifecycle.rs` (`780/780` LOC) & Tight-Cap Safety Plan

Four `sim-session` files are near or at the `780` LOC hard fail ceiling (`gate_sizes()`):
- `v2/crates/sim-session/src/lifecycle.rs`: **`780 / 780` LOC** *(0 lines spare!)*
- `v2/crates/sim-session/src/worldgen_player.rs`: **`772 / 780` LOC** *(8 lines spare)*
- `v2/crates/sim-session/src/worldgen.rs`: **`768 / 780` LOC** *(12 lines spare)*
- `v2/crates/sim-session/src/host_commands.rs`: **`754 / 780` LOC** *(26 lines spare)*

**Mandatory extraction plan (before adding any `NewGame` fields):**
1. Extract `NewGameRequest`, `handle_new_game`, `handle_new_game_with_opts`, and a pure `resolve_d7_player_preset(origin, gender, preset, portrait_key) -> (&'static str, &'static str)` helper into a new sibling module **`v2/crates/sim-session/src/lifecycle_new_game.rs`** (`~150` LOC). Re-export `pub use lifecycle_new_game::{handle_new_game, handle_new_game_with_opts, NewGameRequest};` from `lifecycle.rs` — dropping `lifecycle.rs` from `780` to **`~690` LOC**.
2. Add `pub fighter_preset: Option<String>` and `pub portrait_key: Option<String>` to `WorldGenOptions` in `worldgen.rs` (`+4` lines → `772/780`, or move `WorldGenOptions` struct + `Default` into `worldgen_options.rs` if additional headroom is needed).
3. Apply `extras["fighter_preset"]` and `portrait_path` via a 1-line call to `crate::lifecycle_new_game::apply_player_preset_to_person(p, opts)` inside `worldgen.rs` right beside the existing `p.birth_mode` / `p.gender` block (`worldgen.rs:212-230`), keeping `worldgen_player.rs` untouched (`772/780`).
4. Keep `host_commands.rs` well under `780` by forwarding the two fields in `Command::NewGame { .. }` (`+4` lines → `758/780`).
5. Regenerate TypeScript bindings (`cargo test -p sim-api` / `sim-cli` export) so `@ttd/bridge-types` includes all new optional fields cleanly.

---

## 4. Three.js WebGL Renderer Architecture (`v2/apps/web/src/render/fight/living/`)

**Hard Constraints (`v2/AGENTS.md` §§2–4):**
- **`WebGLRenderer` + GLSL (`three@0.188.0`) ONLY** — no `WebGPURenderer`, no TSL.
- **`<= 600` LOC hard cap** on every `.ts` / `.tsx` / `.css` file.
- **Zero bare `new THREE.*` outside `ResourceScope`** — every geometry, material, texture, `InstancedMesh`, and `DataTexture` MUST be created via `scope.create*()` or registered via `scope.own(...)`.
- **CPU-only caches:** Module-level caches may store ONLY parsed JSON (`fighters.json`) and decoded CPU `HTMLImageElement` promises (`loadImageCached`). **Zero global `THREE.Texture` instances** — every GPU texture belongs to a `ResourceScope` disposed deterministically on scene unmount / style swap / WebGL context restore (`Δgeometries === 0 && Δtextures === 0`).
- **Color-space parity:** All Living Fighters shaders operate directly on sRGB-encoded values (matching `v2`'s existing 17 fight shaders and Godot v1). Tag all shader-sampled textures with `THREE.NoColorSpace`.

### 4.1 Module Decomposition & LOC Budgets

Create a dedicated, cleanly factored directory `v2/apps/web/src/render/fight/living/`:

| Module | Responsibility | Target LOC | Cap |
|---|---|---:|---:|
| `living/fighter_registry.ts` | Loads/caches `fighters.json` (CPU-only JSON cache), `res://` → `/assets/` normalizer, fighter/boss/D7 preset lookup, DI overrides for Node unit tests | ~240 | 600 |
| `living/living_palette.ts` | 12-element Song-Ming 3-stop ramps (`dark`, `mid`, `bright`, `rise`, `moteMode`), Okabe-Ito colorblind remaps, 10 canonical ward profiles, 5 status colors, realm tier (`0..4`) & 1–3 root parser | ~280 | 600 |
| `living/socket_provider.ts` | Unified `FighterSocketProvider` over `LivingFighterVisual`, `BossFighterVisual`, and D4 `PortraitCardVisual`; 11 named sockets, deterministic fallback chain, D6 effect scales (`0.82`/`1.00`/`1.35`) | ~220 | 600 |
| `living/living_fighter_visual.ts` | Implements `FighterVisual` (+ extended living bridge): main/open sprite mesh, 4-iteration inverse-bend solver, Side-B `flip_x`, dual back (`42`) & front (`26`) instanced motes, 5 body statuses, vitals, wall-clock `_realT` | ~420 | 600 |
| `living/boss_fighter_visual.ts` | Implements `FighterVisual` (+ extended living bridge): single-painting spirit beasts + 2-phase tribulation `storm_tex` → `lord_tex` morph, Voronoi fracture wounds (`damage_share`), defeat dissolve (`gone`), `60` instanced motes | ~340 | 600 |
| `living/ward_shell_fx.ts` | Up to 3 concentric body-fitting shells (`[1.00, 1.14, 1.28]`), back (`side=-1`) + front (`side=+1`) meshes, 10 `style_id` profiles, raise/hit-ripple/low<=30%/shatter + instanced ballistic shards (`180`/`110`) | ~360 | 600 |
| `living/formation_ring_fx.ts` | Floor-projected squashed (`0.25`) Bagua shader plate + instanced/batched GPU lines, diagram figure primitives, polarity glyphs (`+`/`-`/`?`/plain), live node fire pulses, `128 px` light pillars, and 7-bead traveling feed orbs | ~380 | 600 |
| `living/flying_weapon_fx.ts` | 6-phase deterministic *ngự kiếm* flight (`idle`/`poise`/`outbound`/`impact`/`returning`/`done`), cubic Bezier path, ribbon trail mesh, `open_tex` weapon detach/re-attach, procedural spirit blade fallback, Side-B upright flip | ~340 | 600 |
| `living/realm_presence_fx.ts` | 5-tier painterly FBM realm presence quad behind mortal living cultivators (suppressed on bosses), braided 1–3 root hues, `qi_share` dim + low-Qi guttering | ~180 | 600 |
| `living/living_stage_controller.ts` | Orchestrates Side A & Side B mode resolution (`boss` / `living` / `fallback`), uniform 1080p/720p world coordinate placement, live `style_c` ↔ `chibi` swap without losing `tMs`, D1 FX sync, smooth KO defeat settle, and `ResourceScope` teardown | ~440 | 600 |
| `living/shaders/living_fighter_shaders.ts` | GLSL strings for `living_fighter`, `living_boss`, `living_motes` | ~460 | 600 |
| `living/shaders/living_fx_shaders.ts` | GLSL strings for `living_ward_shell`, `living_shards`, `living_bagua`, `living_piece`, `living_realm_presence` | ~480 | 600 |

**`fight_scene.ts` (`586/600` LOC) safety:** Rather than bloating `fight_scene.ts`, delegate all living-mode instantiation, style switching, socket resolution, and D1 FX frame updates to a single owned `LivingStageController` instance (replacing ~25 lines of direct `PortraitCardVisual` construction with ~30 lines of `livingStage` delegation, keeping `fight_scene.ts` `<= 595` LOC).

### 4.2 Coordinate Mapping (Godot Logical Stage → Three.js Perspective Plane)

`FightScene` renders onto a Three.js `PerspectiveCamera` positioned at `(0, 0, dist)` where:
- `DUEL_HALF_X = 6.6`, `DUEL_HALF_Y = 3.7` (`v2/apps/web/src/render/fight/fight_constants.ts`).
- `tanHalfFov = Math.tan(degToRad(camera.fov * 0.5))`
- `dist = Math.max(DUEL_HALF_Y / tanHalfFov, DUEL_HALF_X / camera.aspect / tanHalfFov)`
- Visible world plane at `z = 0`: `visibleHalfY = dist * tanHalfFov`, `visibleHalfX = visibleHalfY * camera.aspect`.
- Depth-compensated visible half-extents at fighter plane `z = zPlane` (`zPlane = 0.25` for fighters):
  $$\text{depthScale} = \frac{\text{dist} - z_{\text{plane}}}{\text{dist}}, \quad \text{effHalfX} = \text{visibleHalfX} \cdot \text{depthScale}, \quad \text{effHalfY} = \text{visibleHalfY} \cdot \text{depthScale}$$
- Pixel-to-world conversion on the active canvas `(stageW, stageH)`:
  $$\text{pxPerWorldY} = \frac{\text{stageH}}{2 \cdot \text{effHalfY}}, \quad \text{worldPerPx} = \frac{1}{\text{pxPerWorldY}}$$

**Mapping Godot's `1892×443` logical stage & heights onto Three.js world space:**
1. **Uniform Stage Scale (`stageScale`):**
   - Mirrors `LivingStageController.relayout()`:
     $$\text{stageScale} = \begin{cases} 1.0 & \text{if } \text{stageH} \ge 400 \\ \operatorname{clamp}(\text{stageH} / 443.0,\; 0.42,\; 1.0) & \text{otherwise} \end{cases}$$
   - At `1920×1080` (`stageH ≈ 443..475 px`): `stageScale = 1.0` → painted height = **`290 px`**, chibi height = **`235 px`**, beast height = **`400 px`**, tribulation boss height = **`430 px`**.
   - At `1280×720` (`stageH ≈ 275..300 px`): `stageScale ≈ 0.62..0.68` → painted height ≈ **`180 px`**, chibi height ≈ **`145 px`**, bosses scale uniformly without cropping.
   - Convert pixel heights to world units: `worldTall = (designHeight * stageScale) * worldPerPx`.
2. **Outer Foot Marks (identical for Painted Style C & Chibi Style A):**
   - Horizontal inset from outer stage edges: `insetPx = clamp(stageW * (330 / 1920), 130, 340)`.
   - World foot X:
     $$\text{footX}_A = -\text{effHalfX} + \text{insetPx} \cdot \text{worldPerPx}, \qquad \text{footX}_B = +\text{effHalfX} - \text{insetPx} \cdot \text{worldPerPx}$$
   - World ground Y (bottom-up Y in Three.js vs. top-down Y in Godot!):
     $$\text{groundInsetPx} = \max(24.0,\; \text{stageH} \cdot 0.08), \qquad \text{groundY} = -\text{effHalfY} + \text{groundInsetPx} \cdot \text{worldPerPx}$$
   - Open Clash Stage between Side A & Side B spans `~860–940 px` @1080p and `~460–520 px` @720p.
3. **`Diagram: Off` Stage Expansion:**
   - When `settings.fight_formation_diagram === false`, `FightBottomTrays` collapses its formation pane into a compact horizontal `48×48` arts bar so `.ttd-fight-stage` grows dynamically (`~55–58%` viewport H @1080p, `~48–50%` @720p). `FightScene.frame()` reads `renderer.getSize()` automatically and keeps fighters grounded on the same `groundInsetPx` floor line while granting extra headroom for *Hóa Thần* `RealmPresenceFx`, bosses, and Tier-3 Domain Takeovers.
4. **UV Y-Axis Conversion Rule (Godot Top-Down → Three.js Bottom-Up):**
   - Godot `UV.y = 0` is **top** and `UV.y = 1` is **bottom** (feet). `v2`'s existing `FIGHT_QUAD_VERT` (`v2/apps/web/src/render/fight/shaders/common.ts`) already converts Three.js bottom-up `uv` into Godot top-down `vUv = vec2(uv.x, 1.0 - uv.y)` once in the vertex shader, and fragment shaders sample Three.js textures at `vec2(gUv.x, 1.0 - gUv.y)`.
   - **Rule:** Reusing this exact convention (`vUv = vec2(uv.x, 1.0 - uv.y)` in the vertex shader + `sampleTopDown(tex, gUv) = texture(tex, vec2(gUv.x, 1.0 - gUv.y))` in GLSL3 fragment shaders) guarantees 1:1 math identity with every `.gdshader`'s `foot`, `up`, `sway`, `shell_profile`, and `core_uv` formulas and eliminates double-flip / inverted-sway bugs!

### 4.3 Fixed 11-Layer Depth Stack (`Z` & `renderOrder`)

Aligns `v2`'s existing `FightMeshBank` (`fight_mesh_bank.ts`, `renderOrder` `0..25`) with Living Fighters strictly back-to-front (`depthWrite: false` on all transparent meshes):

| Spec Layer | Layer Name | `Z` Band | `renderOrder` | Hosted Meshes / Elements |
|---:|---|---:|---:|---|
| **1** | `backdrop` | `-2.00` | `0` | `FightMeshBank`: `duel_scroll_backdrop` (place painting or tribulation storm sky) |
| **2** | `domain takeover` | `-1.20` .. `-0.80` | `1` | `FightMeshBank`: `vfx_domain_wash` (`-1.2`, order `1`), `tribVortexMesh` (`-0.8`, order `1`) |
| **3** | `far phantom / realm` | `-0.45` .. `-0.35` | `2` | `RealmPresenceFx` (`-0.38`, order `2`, mortal living only) + `FightMeshBank`: `vfx_dao_array` (`-0.45`, order `2`) |
| **4** | `ground / formation ring` | `-0.30` .. `-0.22` | `2`–`3` | `FormationRingFx`: Bagua plate (`-0.30`, order `2`) + formation lines/nodes/feed orbs/light pillars (`-0.26`, order `3`) |
| **5** | `behind fighter` | `-0.18` .. `+0.16` | `3`–`5` | `FightMeshBank`: `vfx_aura_column` (`-0.18`, order `3`, suppressed when living `RealmPresenceFx` active), `WardShellFx` back half (`side = -1`, `z = 0.10`, order `4`), `LivingFighterVisual` back motes (`42`, `z = 0.16`, order `5`) |
| **6** | `fighter` | `+0.25` | `6`–`8` | `LivingFighterVisual` body (`z = 0.25`, order `6`) / `BossFighterVisual` body (`z = 0.25`, order `6`) / D4 `PortraitCardVisual` (`card=6`, `frame=7`, `rim=8`); `LivingFighterVisual` front motes (`26`, `z = 0.30`, order `8`) / `BossFighterVisual` motes (`60`, `z = 0.30`, order `8`) |
| **7** | `on-fighter statuses` | *(in-shader)* / `+0.36` | `6` / `10` | **Living/Boss:** rendered directly inside `living_fighter` shader (`burn`, `frost`, `poison`, `bound`, `soul_slip` hugging `-map`/`-out` — suppresses `v2` rectangular `statusAuraMeshes` on living sides). **D4 Fallback:** keeps `FightMeshBank.statusAuraMeshes` (`z = 0.36`, order `10`). |
| **8** | `ward shell` | `+0.32` .. `+0.42` | `9`–`10` | **Living/Boss:** `WardShellFx` front half (`side = +1`, `z = 0.34`, order `9`) + ballistic `living_shards` (`z = 0.42`, order `10`) — suppresses `v2`'s `vfx_ward_mandala` on living/boss sides. **D4 Fallback:** keeps `FightMeshBank` `wardA`/`wardB` (`z = 0.32`, order `9`). |
| **9** | `flying weapons & combat VFX` | `+1.10` .. `+2.15` | `11`–`25` | `FlyingWeaponFx` (`z = 1.35`, order `11`, trail + `living_piece`) + **ALL existing `v2` `FightMeshBank` combat VFX** (`fissure=11`, `blade=12`, `inkRing=13`, `inkRibbon=14`, `xianxiaRig=15`, `companion=16`, `qiBeam/tribPillar=17`, `tribSeal=18`, `bolts=19`, `projSprites=20`, `bloom=21`, `flipbook=22`, `flipbookAdd=23`, `propBurn=24`, `particles=25`) anchored onto live fighter sockets! |
| **10** | `sky band (DOM)` | DOM `z-index` `10..12` | — | Tier-2 calligraphy art name ribbons, Tier-3 cut-in banner, `DEFEATED` stamp, `AutopsyPanel` verdict plaque |
| **11** | `damage numbers (DOM)` | DOM `z-index` `14..15` | — | Floating damage / crit / ward / heal numbers — **always strictly above all WebGL VFX and cut-ins** (Art Bible Principle 1) |

### 4.4 11-Socket Contract, Inverse-Bend Solver & `FighterVisual` Bridge

#### Named Sockets & Deterministic Fallback Chain
```ts
export type LivingSocketName =
  | "ground" | "core" | "chest" | "head" | "hand"
  | "weapon_base" | "weapon_tip" | "back" | "above"
  | "outline" | "loose";
```
- **Fallback chain** (max 8 hops, never throws or returns `NaN`):
  - `weapon_tip → hand → chest`
  - `weapon_base → hand → chest`
  - `hand → chest`
  - `core → waist → chest`
  - `above → head → chest`
  - `back → chest`
  - `ground → bottom-center of fighter / foot mark`
  - `outline` / `loose` → returns body center as point; `outlineTexture()` / `looseTexture()` return `null` on boss/fallback cleanly.
- **D6 Effect Scale Multipliers:** `SCALE_CHIBI = 0.82`, `SCALE_PAINTED = 1.00`, `SCALE_BOSS = 1.35`.

#### Exact 4-Iteration Inverse-Bend Solver (`fromPicture`)
Because `living_fighter` bends UVs in fragment space (lean, recoil, wound sag, breathing), any socket coordinate `picPoint` (in unpadded picture pixels) is mapped to exact screen/world space by solving `_bendUv(s) = want` in 4 fixed-point iterations (zero drift from shader):
1. `want = (picPoint + (m, m)) / (w, h)` (top-down Godot UV space).
2. `s = want`; repeat 4 times: `s = s + (want - bendUv(s))`, where:
   - `foot = (h - m) / h`, `bodySpan = max((h - 2*m) / h, 0.01)`
   - `up = clamp((foot - uv.y) / bodySpan, 0, 1.3)`
   - `woundSag = (1 - hpShare) * 0.018 + (defeated ? 0.055 : 0)`
   - `breath = (reducedMotion || defeated) ? 0 : 1 + (1 - hpShare) * 0.55`
   - `localToward = flipX ? -toward : toward`
   - `out.x = uv.x - localToward * (0.10 * lean - 0.12 * hurt) * up * up - localToward * 0.004 * breath * sin(effT * 0.95) * up * up`
   - `out.y = foot - (foot - uv.y) / max(1 - 0.035 * max(lean, 0) - 0.03 * hurt - woundSag, 0.75) + 0.0035 * breath * sin(effT * 1.9) * smoothstep(0.25, 0.75, up)`
3. Apply Side-B canonical mirroring: `if (flipX) s.x = 1 - s.x`.
4. Convert normalized top-down `s` on the fighter quad `(quadLeft, quadTop, quadW, quadH)` to Three.js world `(x, y)`:
   `worldX = quadLeft + s.x * quadW`, `worldY = quadTop - s.y * quadH`.
5. For `BossFighterVisual`, the 4-iteration solver uses `up = clamp(0.75 - uv.y, 0, 0.75)` and `bendUv(uv) = uv - vec2(toward * (0.14 * lean - 0.14 * hurt) * up, 0.006 * sway * sin(effT * 1.1) * up)`.

#### Side-B Canonical `flip_x` Mirroring
- Manifest `canonical_facing` defaults to `"right"`.
- `toward = side === "A" ? +1 : -1`.
- `flipX = canonicalFacing === "left" ? (side === "A") : (side === "B")`.
- Foot alignment mirrors `stand.x`: `effStandPxX = flipX ? (w - (m + standX)) : (m + standX)`, placing Side B's feet on the exact symmetric `footX_B` mark.

#### `FighterVisual` 4-Method Bridge
Both `LivingFighterVisual` and `BossFighterVisual` implement the existing `FighterVisual` interface (`load`, `pose`, `anchor`, `dispose`) in `v2/apps/web/src/render/fight/fighter_visual.ts`:
- `anchor("head")` → `socketWorld("head")`
- `anchor("hand")` → `socketWorld("weapon_tip")` *(or `"hand"` if no weapon)*
- `anchor("chest")` → `socketWorld("chest")`
- `anchor("feet")` → `socketWorld("ground")`
- **Anchoring v2 VFX onto live sockets:** `FightScene.applyFrameState()` reads `sideA.anchor(...)` and `sideB.anchor(...)` (plus extended `socketWorld("ground"|"back"|"above"|"weapon_tip")`) and passes live positions into `evalFightFrame(...)` and `applyStageAndForegroundShaders(...)`, so every one of v2's 17 shaders, 98 painted flipbooks, 7 projectile bolts, 14 xianxia rigs, and 28 archetypes launches from and impacts the real living fighter's weapon/hand/chest!

### 4.5 Ported GLSL Shader Specifications (8 Shaders)

All 8 shaders target WebGL2 / GLSL (`THREE.ShaderMaterial`, `depthWrite: false`, `transparent: true`, **zero blinking code anywhere**). All premultiplied-alpha shaders use Three.js custom blending `{ blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneMinusSrcAlphaFactor, blendEquation: THREE.AddEquation }` (equivalent to Godot `blend_premul_alpha`).

1. **`living_fighter` (`LivingFighterVisual` body)**
   - **Blending:** Premultiplied alpha (`One`, `OneMinusSrcAlpha`).
   - **Uniforms:** `uTexture`, `uLoose` (`-map.png`, raw non-premultiplied!), `uOutside` (`-out.png`), `uHasLoose`, `uHasOutside`, `uPic (vec2)`, `uMargin`, `uPx`, `uTime` (`_realT`, `0` in `reducedMotion`), `uToward`, `uFlipX`, `uLean`, `uHurt`, `uRush`, `uFlash` (clamped `<= 0.45`, `<= 0.15` in `reducedMotion`), `uPower`, `uOrbitSize`, `uOrbit`, `uSway`, `uSmear`, `uBreathAmp`, `uQiDark/Mid/Bright (vec3)`, `uQiRise`, `uFocus (vec4)`, `uBody (vec2)`, `uGlowLight (vec4)`, `uNeck`, `uBurnStrength`, `uFrostStrength`, `uPoisonStrength`, `uBoundStrength`, `uSoulSlip`, `uPoisonTint/uBoundTint/uSoulTint (vec3)`, `uHpShare`, `uDefeated`.
   - **Features:** Cloth/hair wave sway (`along = m.g * 600.0`, `gust`, `wave = sin(ph) + 0.30*sin(...)`), 10-tap dash smear, fold specular, edge qi rim + robe veins, SDF exterior qi aura (`qi_rise >= 0` rising tongues vs `< 0` drifting wisps) + 3 back/front orbiting comets, weapon/palm `focus` glow, all 5 body-worn statuses (Voronoi crystal frost rime, climbing hem burn embers, poison venation, torso bound constraint bands below `neck`, ghostly horizontal `soul_slip` silhouette), low-HP desat (`0.18`) & defeat cool settle (`0.55` desat, `0.26` darken, `0.12` alpha fade).
   - **WebGL2 / GLSL3 note:** Because `living_fighter`, `living_piece`, `living_ward_shell`, `living_shards`, and `living_bagua` rely on `dFdx`/`dFdy`/`fwidth`/`textureGrad`/`textureLod`, compile all 8 Living Fighters `ShaderMaterial`s with `glslVersion: THREE.GLSL3` (using `in`/`out`, `texture()`, `textureGrad()`, `textureLod()`, and `out vec4 fragColor` — never GLSL1 `texture2D`/`gl_FragColor`/`varying`/`attribute` inside GLSL3 shaders).

2. **`living_boss` (`BossFighterVisual` body)**
   - **Blending:** Premultiplied alpha.
   - **Uniforms:** `uTexture` (`lord_tex`), `uStorm` (`storm_tex`), `uHasStorm`, `uTime`, `uToward`, `uLean`, `uHurt`, `uFlash`, `uSway`, `uPower`, `uForm` (`0..1` storm→lord), `uGone` (`0..1` defeat dissolve), `uDamageShare` (`0..1` Voronoi fracture cracks), `uGlowLight (vec4)`, `uWound (vec2)`, `uAccentColor`, `uWoundColor`, `uWoundHot`.
   - **Features:** Single-painting living beast (`uHasStorm = 0`, preserves cutout alpha) and 2-phase tribulation storm-eye swirl morph (`uHasStorm = 1`), isotropic 2D FBM shimmer (zero vertical seams), radiating dual-scale Voronoi fracture cracks (`split_voronoi`) from chest wound, soft elliptical vignette blend.

3. **`living_motes` (`InstancedMesh` — 42 back / 26 front per living fighter, 60 per boss)**
   - **Blending:** Premultiplied alpha (`alpha = 0` for glowing additive-like sparks/wisps, `alpha > 0` for solid petals/snowflakes).
   - **Per-instance attribute:** `aSeed (vec4)` matching Godot `INSTANCE_CUSTOM` deterministic PRNG (`seed = 11+side` back, `26+side` front, `31+side` boss).
   - **Uniforms:** `uTime` (`_realT + 20.0`), `uPower`, `uMoteMode` (`0` rising embers/petals, `1` drifting frost/6-point snowflakes, `2` swirling qi wisps), `uColorPrimary/Bright/Accent (vec3)`, `uTop` (`9.0` back/boss; `clamp(neck - 0.08, 0.30, 0.75)` front to keep face clear), `uArea (vec2)`, `uOpacity`.
   - **Visibility:** Hidden completely under `reducedMotion || defeated`.

4. **`living_ward_shell` (`WardShellFx` back `side=-1` & front `side=+1`)**
   - **Blending:** Premultiplied alpha.
   - **Uniforms:** `uTime`, `uSide (-1 | +1)`, `uStyleId (0..9)`, `uRaise (0..1)`, `uSince`, `uStruck (vec2)`, `uLow (0..1)`, `uShatter`, `uMotionScale`, `uColourblindPattern`, `uTint`, `uAccent`, `uPx (vec2)`.
   - **10 Canonical Styles (`style_id`):** `0: brass_bell`, `1: jade_lotus`, `2: obsidian`, `3: earth`, `4: flame`, `5: talisman`, `6: hex_cloud`, `7: sword`, `8: frost_aegis`, `9: porcelain`.
   - **Accessibility:** Front half applies `face_clear = mix(0.28, 1.0, smoothstep(0.32, 0.92, abs(nx)))` so the fighter's face stays clear; `uColourblindPattern > 0.5` draws a double-dashed geometric rim (`nx = 0.92` & `0.84`) so barrier state never depends on color alone.

5. **`living_shards` (`WardShellFx` ballistic shatter `InstancedMesh` — `180` inner / `110` outer)**
   - **Blending:** Premultiplied alpha.
   - **Per-instance attributes:** `aStartVel (vec4: startX, startY, velX, velY)`, `aRand (vec4: sizeSeed, spinSeed, lifeSeed, shadeSeed)`.
   - **Uniforms:** `uSinceBreak`, `uDark (vec3)`, `uLight (vec3)`, `uGravity`, `uDrag (1.6)`, `uMotionScale`.
   - **Motion:** Exponential drag `(1 - exp(-drag * s)) / drag` + gravity + tumbling triangular shard SDF; velocities dampened to `0.25×` and gravity to `0.15×` under `reducedMotion` (or omitted in calm shatter).

6. **`living_bagua` (`FormationRingFx` foreshortened floor plate)**
   - **Blending:** Premultiplied alpha with `alpha = 0.0` (pure emissive additive glow on floor).
   - **Uniforms:** `uTime`, `uPower`, `uSpinScale` (`0` in `reducedMotion`), `uTint`, `uAccent`.
   - **Features:** Concentric rings (`0.94`, `0.87`, `0.52`), 8 authentic 3-bar I-Ching Bagua trigrams (`bits >> i & 1`), counter-rotating outer 12-tick compass ring (`0.975`), sweeping qi highlight, and soft interior FBM fog.

7. **`living_piece` (`FlyingWeaponFx` weapon cutout OR procedural spirit blade)**
   - **Blending:** Premultiplied alpha.
   - **Uniforms:** `uTexture`, `uTexelSize (vec2)`, `uTime`, `uPower`, `uTint`, `uBright`, `uFlash`, `uProceduralBlade (0 | 1)`.
   - **Dual Mode:** When `uProceduralBlade > 0.5`, draws a crisp tapered horizontal spirit blade (hilt `x=0.05..0.20`, guard `x=0.20`, blade `x=0.18..0.97`) with FBM qi aura; when `0`, wraps `weapon_tex` with mipmap-sampled (`textureLod` 3.0 & 5.0) edge qi aura + running pulse.

8. **`living_realm_presence` (`RealmPresenceFx` — refined tasteful 5-tier atmospheric aura)**
   - **Blending:** Premultiplied alpha (capped `alpha <= 0.52` in v2 so it harmonizes cleanly with `duel_scroll_backdrop` and `vfx_domain_wash` without washing out the background).
   - **Uniforms:** `uTier (0..4)`, `uTime`, `uBrightness`, `uMotionScale`, `uPrimary/Secondary/Tertiary/Hot (vec3)`, `uCoreUv (vec2)`, `uAboveUv (vec2)`, `uSeed`.
   - **5 Tiers (zero hard geometric rings or stick-figure outlines):**
     - `0` (*Luyện Khí*): faint FBM qi wisps around `core`
     - `1` (*Trúc Cơ*): rising laminar silk-mist aura hugging body
     - `2` (*Kết Đan* / *Kim Đan*): radiant golden-core solar glow + 6-ray soft corona at `core`
     - `3` (*Nguyên Anh*): dreamy elemental crown mist + star-motes at `above`
     - `4+` (*Hóa Thần*+): billowing domain-warped FBM *pháp tướng* clouds & soft 7/11-ray celestial corona behind `back`/shoulders.

### 4.6 D1 Living FX State Machines

1. **`WardShellFx`:**
   - Supports `MAX_CONCENTRIC_SHELLS = 3` at scales `[1.00, 1.14, 1.28]`.
   - Width ratio: `0.64 * tall` (chibi) vs `0.54 * tall` (painted/boss); height `1.16 * tall`.
   - `RAISE_DURATION = 0.65 s` (instant `1.0` in `reducedMotion`), `LOW_HP_THRESHOLD = 0.30` (triggers progressive Voronoi fracture cracks `low = 0.45..1.0`), `SHATTER_LIFETIME = 1.55 s` (hides shell after `0.12 s`, animates seeded ballistic shards).
   - Purely scrub-deterministic from `combat_t` (`raisedAt`, `struckAt`, `brokenAt` derived from `FightFrameState` / timeline scan).
   - **Mutual Exclusion:** When a side is in `"living"` or `"boss"` mode, `FightScene` hides `FightMeshBank`'s `wardA`/`wardB` rectangular `vfx_ward_mandala` and lets `WardShellFx` own the ward presentation; D4 `"fallback"` sides continue using `vfx_ward_mandala`.

2. **`FormationRingFx`:**
   - Anchored at `socket("ground")`, scaled by `DEFAULT_RING_RADIUS (135 px) * stageScale * provider.effectScale()`, squashed vertically by `SQUASH = 0.25`.
   - Projects the fighter's real combat formation (`FormationBoardView` / diagram definition: `figure` primitives, `nodes`, `links`) onto the perspective floor ellipse (rotating slowly at `realT * 0.10 rad/s`, `0` in `reducedMotion`).
   - Renders polarity-distinct nodes (`+` solid filled circle + bold ring, `-` double hollow ring, `?` diamond, plain subtle dot + ring) so polarity is shape-coded without color.
   - When an art fires at `evT`, node intensity evaluates purely as `smoothstep(0, 0.10, dt) * exp(-max(dt - 0.10, 0) * 1.5)`, raising a `128 px`-scaled luminous light pillar and sending 7-bead energy orbs along outgoing `feed` links.
   - **Implementation note for Three.js:** Render the Bagua floor plate with `living_bagua`, and render the dynamic overlay (lines, nodes, pillars, feed orbs) onto a small pooled `CanvasTexture` (`512×256`, `NoColorSpace`, `AdditiveBlending`) or batched `BufferGeometry` inside `ResourceScope` so draw calls stay `<= 2` per fighter with zero per-frame allocations!

3. **`FlyingWeaponFx` (*Ngự Kiếm*):**
   - Triggered for blade archetypes (`single_slash`, `cross_x_cleave`, `crescent_wave`, `triple_flurry`, `spear_pierce`, `sword_rain_barrage`, `giant_descending_blade`) when attacker is `"living"`.
   - **6 deterministic phases** (local time `t = combat_t - launch_t`, default durations: `poise = 0.14 s`, `fly = 0.42 s`, `linger = 0.10 s`, `return = 0.52 s`; total `1.04 s`):
     1. `idle` (`t < -poise`): hidden, weapon held (`open_tex` off).
     2. `poise` (`-poise <= t < 0`): weapon detaches (`setWeaponDetached(true)` swaps body to `open_tex`), lifts smoothly from `weapon_tip` to poise point `hand + (toward * 0.42, +0.26) * tall`.
     3. `outbound` (`0 <= t < fly`): cubic Bezier arc (`arcHeight = 85 px * effScale`, reduced `0.25×` in `reducedMotion`) toward defender `chest` socket with 16-segment glowing ribbon trail.
     4. `impact` (`fly <= t < fly + linger`): `26 px * effScale` follow-through + capped impact flash.
     5. `returning` (`fly + linger <= t < total`): curved return arc with smooth spin (`-TAU`/`+TAU` suppressed to linear lerp in `reducedMotion`).
     6. `done` (`t >= total`): hidden, weapon re-attaches (`setWeaponDetached(false)` restores primary `tex`).
   - **Side-B upright flip:** When `attacker.toward() < 0`, invert Y scale (`scaleY = -scale`) and mirror base angle (`dirAngle + baseAngle`) so curved/guard silhouettes never fly upside down.

4. **`RealmPresenceFx`:**
   - Mounted ONLY on mortal `"living"` sides (suppressed on `"boss"` sides whose `living_boss` storm-to-lord shader and motes express boss presence).
   - Anchored behind fighter (`z = -0.38`, `renderOrder = 2`), sizing quad by tier (`T0: 260×270`, `T1: 300×330`, `T2: 310×320`, `T3: 330×370`, `T4+: 410×420` scaled by `effectScale * (tallPx / 290)`).
   - Braids 1–3 root elements (`root_elements` from `FighterLookDto`), modulates brightness by `0.16 + 0.84 * qiShare` (with gentle `0.78 + 0.22 * sin(11t) * cos(6.3t)` guttering below `20%` Qi, frozen under `reducedMotion`).

5. **Smooth KO Defeat Settle & Wall-Clock `_realT`:**
   - Ambient hair/cloth sway, breathing, motes, Bagua spin, and realm mist run strictly on wall-clock `_realT` (frozen when `reducedMotion === true`), completely decoupled from `1×`/`2×`/`4×` combat speed.
   - On KO, `defeatSettle` progresses smoothly over `DEFEAT_SETTLE_SEC = 0.65 s` via Hermite smoothstep `s*s*(3 - 2*s)` (snaps instantly to `1.0` under `reducedMotion`, resets to `0.0` when scrubbing before KO): drops figure `14 px` downward, eases lean to `-0.10`, desaturates/dims figure (`defeated = 1.0`), and fades `FormationRingFx` + `RealmPresenceFx` opacity to `0.12`.

---

## 5. UI, Settings, D7 New Game Presets & L10N Specification

### 5.1 `FightVitalsHeader.tsx` Small Square Portraits & `fight_living.css`

- **Conditional Rendering Rule:**
  - `FightVitalsHeader` receives `sideAPortraitUrl`, `sideBPortraitUrl`, `sideAIsLiving`, and `sideBIsLiving` (true when that side resolves to `"living"` or `"boss"`, false on D4 `"fallback"`).
  - **Living / Boss side:** Renders a crisp square carved-brass portrait medallion beside the fighter's HP/Qi bars (`64×64 px` at `>= 1500 px` viewport / 1080p; `48×48 px` at `< 1500 px` or short height / 720p), outer-edge mirrored (left of bars for Side A, right of bars for Side B), top-cropped (`object-fit: cover; object-position: 50% 18%`), desaturated on KO.
  - **D4 Fallback side:** Portrait medallion is **omitted / collapsed to `0 px`** so the large `200×250`/`145×180` D4 `PortraitCardVisual` is never duplicated by a redundant header thumbnail.
- **CSS LOC Safety (`fight.css` is `594/600` LOC!):**
  - Do **NOT** append Living Fighters styles to `v2/apps/web/src/ui/windows/fight/fight.css`.
  - Create **`v2/apps/web/src/ui/windows/fight/fight_living.css`** (`<= 180` LOC) imported directly by `FightScreen.tsx`, owning `.ttd-fight-small-portrait`, `.ttd-fight-small-portrait--defeated`, `720p` media queries, and `.ttd-fight-root--diagram-off` expanded Duel Scroll layout rules.

### 5.2 `FightScreen.tsx` & `use_fight_session.ts` Live Settings Wiring

- **State & Live Swap (`fighter_style`):**
  - `use_fight_session.ts` reads `settingsReply.fighter_style` (normalized to `"style_c" | "chibi"`) and `settingsReply.fight_formation_diagram` (`boolean`) during initial `ViewReq::Settings` fetch.
  - Subscribe to live settings updates (existing `ttd:settings-updated` window event / settings store listener) so changing `fighter_style` in the pause Settings modal swaps `FightScene.setFighterStyle(next)` **live in place without resetting `tMsRef.current` / `tMs`, playback state, or audio cursor**.
  - `FightScene` exposes `getSideModes(): { A: "living" | "boss" | "fallback"; B: "living" | "boss" | "fallback" }` (plus a lightweight callback `onSideModesChanged`) so `FightVitalsHeader` immediately shows or collapses the small square portraits whenever style changes (e.g. swapping from `style_c` to `chibi` on a character without chibi art cleanly transitions to D4 fallback and hides the small portrait).
  - `settings.fight_formation_diagram`: wires a `Diagram: On / Off` toggle in `FightDuelHeader` (persisting via `Command::UpdateSettings { fight_formation_diagram }`) that switches `FightBottomTrays` to compact straight-line arts row and lets `.ttd-fight-stage` expand vertically.

### 5.3 `SettingsRetreatSection.tsx` (`select-fighter-style`)

Update `v2/apps/web/src/ui/settings/SettingsRetreatSection.tsx` (`SettingsAccessDisplaySection`, lines 183–201) to match the approved EN/VI/ZH labels and tooltip:

| Key / Field | EN | VI | ZH |
|---|---|---|---|
| `ui.settings.fighter_style` (Label) | `Fighter style` | `Kiểu hình chiến đấu` | `斗法形象风格` |
| `ui.settings.fighter_style.painted` (`value: "style_c"`) | `Painted` | `Hội họa` | `写实绘像` |
| `ui.settings.fighter_style.chibi` (`value: "chibi"`) | `Chibi` | `Chibi` | `Q版` |
| `ui.settings.fighter_style_tip` (Tooltip) | `Painted matches character portraits; Chibi uses compact RPG sprites. One style is shown on screen at a time; characters without fighter art keep their portrait frame.` | `Hội họa đồng bộ với chân dung nhân vật; Chibi dùng hình RPG thu nhỏ. Mỗi lúc chỉ hiển thị một kiểu hình trên màn hình; nhân vật chưa có hình chiến đấu vẫn giữ khung chân dung.` | `写实绘像与角色肖像风格一致；Q版采用精致缩小形象。同屏仅显示一种风格；尚未配备战斗形象的角色保留肖像画框。` |

- Keep `data-testid="select-fighter-style"`, `btn-fighter-style_c`, and `btn-fighter-chibi` intact so existing settings E2E tests remain green.
- Attach the tooltip via `createTooltipTriggerProps` / `buildInlineTooltip` (matching ADR-0005; never native browser `title` alone).

### 5.4 `FighterPresetPicker.tsx` inside `TitleNewGameModal.tsx` (D7 New Game Presets)

Extract a clean subcomponent **`v2/apps/web/src/ui/overlays/FighterPresetPicker.tsx`** (`~140` LOC, keeping `TitleNewGameModal.tsx` well under 600 LOC):

- **6 Canonical Presets** rendered in a responsive 6-column row (no horizontal clipping at `1920×1080` or `1280×720` inside the `590 px` modal width; each card `>= 74 px` wide):

| Preset ID | Origin | Gender | Portrait URL | EN Short / Full | VI Short / Full |
|---|---|---|---|---|---|
| `tan_tu_m` | `tan_tu` | `male` | `/assets/portraits/type/m_youth_loose_low_0.webp` | `Rogue (M)` / `Rogue · Male` | `Tán · Nam` / `Tán Tu · Nam` |
| `tan_tu_f` | `tan_tu` | `female` | `/assets/portraits/type/f_youth_loose_low_0.webp` | `Rogue (F)` / `Rogue · Female` | `Tán · Nữ` / `Tán Tu · Nữ` |
| `tong_mon_m` *(default)* | `tong_mon` | `male` | `/assets/portraits/type/m_youth_minor_chinh_low_0.webp` | `Sect (M)` / `Sect · Male` | `Tông · Nam` / `Tông Môn · Nam` |
| `tong_mon_f` | `tong_mon` | `female` | `/assets/portraits/type/f_youth_minor_chinh_low_0.webp` | `Sect (F)` / `Sect · Female` | `Tông · Nữ` / `Tông Môn · Nữ` |
| `gia_toc_m` | `gia_toc` | `male` | `/assets/portraits/type/m_youth_minor_trung_low_0.webp` | `Clan (M)` / `Clan · Male` | `Gia · Nam` / `Gia Tộc · Nam` |
| `gia_toc_f` | `gia_toc` | `female` | `/assets/portraits/type/f_youth_minor_trung_low_0.webp` | `Clan (F)` / `Clan · Female` | `Gia · Nữ` / `Gia Tộc · Nữ` |

- **Behavior:**
  - **Top-cropped portrait:** `object-fit: cover; object-position: 50% 18%` inside a carved rosewood/brass card with selected cinnabar/gold rim + `aria-pressed`.
  - **Origin + Gender Auto-Match:** Tracks `presetManualRef` (`boolean`, starts `false`). Until the user explicitly clicks a preset card, changing `originId` or `gender` automatically selects `${activeOrigin}_${gender === "female" ? "f" : "m"}` (defaulting to `tong_mon_m`). Clicking any card sets `presetManualRef = true` and preserves the user's custom pick across subsequent origin/gender changes.
  - **Observer Mode:** Hidden cleanly when `observerStart === true`.
  - **Command Emission:** `TitleNewGameModal` passes `fighter_preset: activeFighterPreset` and `portrait_key: portraitKeyForPreset(activeFighterPreset)` in `Command::NewGame`.
  - **Header & Tooltip L10N (`ui.menu.fighter_preset.*`):**
    - `ui.menu.fighter_preset.header`: EN `"Fighter appearance"` / VI `"Dung mạo chiến đấu"` / ZH `"战斗形象"`
    - `ui.menu.fighter_preset.tip`: EN `"Choose your cultivator's combat appearance and starting portrait. Auto-matches your Origin and Gender until you pick a custom look."` / VI `"Chọn dung mạo chiến đấu và chân dung khởi đầu của tu sĩ. Tự động khớp với Xuất thân và Giới tính cho đến khi bạn tự chọn kiểu riêng."` / ZH `"选择修士的斗法形象与初始肖像。在手动自选之前，将随出身与性别自动匹配。"`
  - **Test IDs:** `data-testid="fighter-preset-picker"`, `data-testid="btn-fighter-preset-<id>"`.

---

## 6. Non-Negotiable Invariants & Verification Matrix

### 6.1 Non-Negotiable Invariants

1. **Strictly Non-Spatial Combat (`no-spatial-fight.md`):** Fighter foot marks, attack leans, hit recoils, flying weapon arcs, and KO settles are **100% visual choreography**. Zero distance, range, knockback, or position state ever enters `sim-combat` or alters combat outcomes.
2. **Pure Visual Atmosphere (`no-environment-conditions.md`):** Place-painting backdrops and *Thiên Kiếp* storm skies are strictly decorative; zero biome/terrain/weather combat rules.
3. **Zero Blinking (`fighter-look-decision.md`):** Zero eye-blink uniforms, timers, UV masks, or overlays in any shader or TS module (enforced by automated static + unit test).
4. **One Style on Screen at a Time:** Either `"style_c"` (Painted) or `"chibi"` is active globally for both sides; never mix Painted on Side A and Chibi on Side B. Missing art in the selected style falls back to D4 `PortraitCardVisual` on that side only.
5. **Photosensitivity Flash Budget:** `<= 3 flashes/s` wall-clock across the entire Duel Scroll (enforced by `v2`'s dual sim + `WallBeatFlashGate` across `1×/2×/4×` speeds, including living fighter hit flashes, ward hits, and flipbooks); `0` bright strobes (`<= 1` gentle highlight/s) under `reduced_motion`.
6. **Reduced Motion (`reduced_motion`):** Freezes hair/cloth sway (`uSway = 0`), breathing (`uBreathAmp = 0`), motes (hidden), Bagua spin (`uSpinScale = 0`), low-Qi guttering, camera shake, hit-stop, and return weapon spin; clamps lean/recoil to `0.25×` and snaps KO settle & ward raise instantly.
7. **Okabe-Ito Colorblind Parity + Shape Redundancy:** All 12 element ramps, 5 status colors, and 10 ward profiles switch cleanly to Okabe-Ito remaps; ward shells add double-dashed geometric rims (`uColourblindPattern = 1`); formation nodes differentiate polarity by geometry (`+` filled circle, `-` double ring, `?` diamond).
8. **Scrub Forward / Backward Determinism:** Scrubbing to any `tMs` forward, backward, or jumping to end yields identical pose, boss phase (`<= 50%` HP), ward crack/shatter state, formation ring lit nodes, flying weapon phase/detach state, and KO settle state (zero stale detached weapons or stuck defeat tint).
9. **`ResourceScope` Zero-Leak Guarantee:** `Δgeometries === 0 && Δtextures === 0` after 30 mount/unmount cycles (`runCycles(30)`), after repeated `style_c` ↔ `chibi` live swaps, and across simulated `webglcontextlost` / `webglcontextrestored`.
10. **CI Structural Gates (`v2/AGENTS.md`):** `python -I v2/tools/v2_check.py --ci` passes with `0` size violations (`<= 780` LOC `.rs`, `<= 600` LOC `.ts/.tsx/.css`), `0` banned pattern hits (no bare `new THREE.*`, no `as any`, no `HashMap` in `crates/`, no `serde_json::Value` in `sim-api`), and fresh `v2/code-map.md`.

### 6.2 Verification Matrix (Ported from All 5 Godot GdUnit4 Suites + v2 CI)

| Layer | Suite / Command | Required Assertions (Mapped from Godot GdUnit4 Suites) |
|---|---|---|
| **Rust `sim-api` & `sim-session`** | `cargo test -p sim-api -p sim-session` | 1. `FighterLookDto` & `Command::NewGame` additive optional fields serialize/deserialize cleanly with legacy JSON omitting them.<br>2. `SettingsView::apply_patch` normalizes `"painted"` / `"style_c"` → `"style_c"`, `"chibi"` → `"chibi"`, rejects invalid tokens (`"pixel"`, `"3d"`, `""`).<br>3. `Command::NewGame` validates all 6 D7 presets, persists `extras["fighter_preset"]` & verified `portrait_path`, falls back to origin+gender / `"tong_mon_m"`, consumes zero RNG (bit-exact `sim_hash` parity with default preset), and round-trips through `TTD2` save/load.<br>4. `fighter_look()` populates `cast_key`, `is_beast`, `species`, `boss_id`, `is_tribulation`, `is_player`, `fighter_preset`, `root_elements`, `weapon_type`, `ward_style_hint`. |
| **Web Node / Vitest Unit Tests** | `pnpm --dir v2 --filter web test` | Ports all pure-logic checks from **`ui_living_fighter_modules_test.gd`**, **`ui_d7_player_presets_and_beasts_test.gd`**, **`ui_fighter_style_setting_test.gd`**, **`ui_living_art_families_test.gd`**:<br>1. `fighters.json` manifest loader: validates all `51` painted, `2` chibi, `15` two-phase tribulation bosses, `16` beasts, `6` D7 presets, `res://` → `/assets/` normalization, DI mock loader.<br>2. **Zero-blinking static check** across all 8 GLSL shader sources and `living/*.ts`.<br>3. `FighterSocketProvider`: all 11 sockets, deterministic fallback chain (`weapon_tip -> hand -> chest`, etc.), D6 scales (`0.82` / `1.00` / `1.35`), 4-iteration inverse-bend accuracy, Side-B `flip_x` mirror symmetry.<br>4. `LivingPalette`: all 12 elements + aliases (normal & Okabe-Ito CB), all 10 canonical ward profiles, 5 realm tiers, 1–3 root parsing.<br>5. State machines: `WardShellFx` (10 looks, 3 concentric shells, raise/hit/low<=30%/shatter), `FormationRingFx` (node pulse decay, polarity shapes, `reducedMotion`), `FlyingWeaponFx` (all 6 phases, `open_tex` detach/re-attach, procedural blade fallback, Side-B upright flip), `RealmPresenceFx` (5 tiers, braided roots, `<20%` Qi dim/gutter), KO smooth settle & scrub reset.<br>6. `FighterPresetPicker` & `SettingsAccessDisplaySection`: EN/VI/ZH labels, auto-match until manual override, Observer mode hide, `select-fighter-style` options. |
| **Playwright E2E & WebGL Leak Gate** | `pnpm --dir v2 --filter web test:e2e` (incl. fight spec) | Ports **`ui_fight_living_integration_test.gd`** + v2 leak gates:<br>1. Living fighter vs. Living fighter (e.g. `lang_hong_tieu` vs `so_ngoc_ho`): both mount `LivingFighterVisual`, show `64×64` (@1080p) / `48×48` (@720p) small square portraits, share identical outer foot marks on live `style_c` ↔ `chibi` toggle without resetting `tMs`.<br>2. D4 fallback fighter: preserves `PortraitCardVisual`, hides small square portrait (`0 px`), keeps v2 `vfx_ward_mandala` & `statusAuraMeshes` active.<br>3. Spirit Beast (`bach_ho_vuong`, `huyen_bang_quy`, `xich_diem_loan`, `family_lynx_tiger`) & Tribulation Boss (`tk_kim_loi_ton`, `tk_cuu_tieu_hinh`, `tk_huyen_bang_loi`): mount `BossFighterVisual`, transition Phase 1→2 at `<= 50%` HP in both scrub directions, show `damage_share` fractures.<br>4. D7 New Game flow: pick preset in `TitleNewGameModal` → start game → enter practice fight → Side A renders matching D7 living fighter + small square youth portrait.<br>5. `WallBeatFlashGate` `<= 3 flashes/s` at `4×` speed & `0` strobes in `reduced_motion`.<br>6. **Zero-leak WebGL gate:** `window.__ttdFightControls.runCycles(30)` + 10 live `style_c`/`chibi` swaps + `WEBGL_lose_context` restore → `Δgeometries === 0 && Δtextures === 0`, `0` console/WebGL errors, `0` HTTP 404s. |
| **Packaged Electron Verification** | `pnpm --dir v2 --filter desktop pack:dir` + packaged smoke | Confirm `resources/assets/fighters/fighters.json`, all `59` `.webp` + `110` `.png` files are staged with `0` `.import` files, served cleanly over `app://local/assets/fighters/...` with zero 404s. |
| **Structural CI Gate** | `python -I v2/tools/v2_check.py --ci` | Zero `gate_sizes()` violations (`lifecycle.rs <= 780`, `fight_scene.ts <= 600`, `fight.css <= 600`, all `living/*.ts <= 600`), zero `gate_banned()` hits, `code-map.md` synced. |
| **Live Dual-Res Visual QA** | Retained screenshots at **`1920×1080`** & **`1280×720`** | Capture and eyes-on inspect: (1) Style C living duel (`1080p` & `720p`), (2) Chibi live toggle at same `tMs` (identical foot marks), (3) D4 portrait fallback (no duplicate small portrait), (4) Active `WardShellFx` + `FormationRingFx` + `FlyingWeaponFx` + v2 painted flipbook strike anchored on live sockets, (5) Tribulation Boss Phase 1 & Phase 2 + Spirit Beast duel, (6) `Diagram: Off` expanded stage, (7) `TitleNewGameModal` D7 6-preset picker (`1080p` & `720p`, zero clipping, EN & VI), (8) `Settings` modal `Fighter style` row (EN & VI), (9) Colorblind mode + `reduced_motion` mode. |
