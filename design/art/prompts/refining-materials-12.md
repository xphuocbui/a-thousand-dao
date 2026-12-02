# Refining & Companion Material Item Icon Prompts (12 Newer Materials)

> **Phase**: Phase D Art Integration  
> **Source Data**: [`assets/data/items_materials.json`](../../../assets/data/items_materials.json) (12 newer rows starting at `huyen_thiet`), [`design/gdd/artifact-refining.md`](../../gdd/artifact-refining.md), [`design/gdd/spirit-beasts.md`](../../gdd/spirit-beasts.md)  
> **Art Standard**: [`design/art/art-bible.md`](../art-bible.md) (§4 Color System, §7.5 Icon Hue Table, §8.6 Quality Checklist)  
> **Generator**: [`tools/asset-pipeline/icons/gen_item_icons.py`](../../../tools/asset-pipeline/icons/gen_item_icons.py) (`gpt-image-2`, `quality: "low"`, `size: "1024x1024"` -> `128x128` RGB PNG)  
> **Machine-Readable Companion**: [`design/art/prompts/refining-materials-12.json`](refining-materials-12.json)  
> **Estimated Cost**: `12 × $0.006 = $0.072 USD` (unverified `gpt-image-2` low-quality 1024×1024 estimate, matching `gen_ai.py`)

---

## Shared Style Block (`gen_item_icons.STYLE`)

```text
A single inventory item icon for a historical grand-strategy RPG set in an original Chinese cultivation (xianxia) world: %s. The object alone, centred and filling about 80 % of the square, three-quarter view, on a plain very dark warm-brown background with a soft vignette. Refined semi-realistic painting, crisp edges and strong contrast so it reads at 48 pixels, gentle light from the upper left, a faint glow of spiritual energy where it suits. No text, no letters, no characters, no frame, no border, no watermark.
```

---

## Silhouette & Palette Matrix (All 12 New vs 13 Existing Materials)

Existing 13 material icons in `assets/icons/items/` kept distinct from all 12 entries below:
`linh_thach_khoang` (teardrop grey rock w/ bright blue core), `tinh_thiet` (diagonal smooth silver-grey trapezoidal ingot), `yeu_dan` (blood-red pearl gripped in dark claws), `han_ngoc` (chunky opaque white jade block), `xich_dong` (concave fiery-red boat ingot), `linh_moc_tam` (bark log slab w/ jade heartwood rings), `huyen_hoang_thach` (carved bright-yellow ovoid formation stone), `loi_kich_moc` (forked scorched branch w/ violet lightning), `tu_kim_sa` (conical purple-gold sand heap), `yeu_cot` (straight diagonal pale femur bone), `yeu_thu_bi` (tied furry red scaly hide roll), `linh_tuyen_thuy` (gold-collared glass water vial w/ tassel), `dia_hoa_tinh` (chunky molten orange-red crag in volcanic rock).

| # | Icon Key | Name | Element (§7.5 Hue) | Rarity / Kind | Primary Silhouette | Key Contrast Anchor |
|---|---|---|---|---|---|---|
| 1 | `material_huyen_thiet` | Huyền Thiết | `kim` (silver-white edge `#FFFFFF` on dark iron) | R2 / `ore` | Squat six-sided hammered billet | vs `tinh_thiet` (trapezoid), `han_thiet` (slender bar) |
| 2 | `material_han_thiet` | Hàn Thiết | `kim` (frosted silver-blue / ice-white `#C8F8FF`) | R3 / `ore` | Long slender double-tapered bar | vs `tinh_thiet`, `huyen_thiet`, `han_ngoc` |
| 3 | `material_huyen_bang_thach` | Huyền Băng Thạch | `thuy` (sapphire `#2A50E0` / glacier `#C8F8FF`) | R3 / `ore` | Wide terraced craggy rock-and-ice boulder | vs `linh_thach_khoang`, `huyen_bang_tinh` |
| 4 | `material_yeu_vuong_cot` | Yêu Vương Cốt | neutral (aged ivory / bronze / amber marrow) | R3 / `beast` | Sweeping crescent-curved horn-rib arc | vs `yeu_cot` (straight femur shaft) |
| 5 | `material_thien_hoa_tinh` | Thiên Hỏa Tinh | `hoa` (white-gold core to vermilion `#FF7A1A`) | R4 / `special` | Floating multi-pointed starburst prism | vs `dia_hoa_tinh` (rock-anchored lava crag) |
| 6 | `material_thien_thuy_ngoc` | Thiên Thủy Ngọc | `thuy` (azure-celadon / cerulean `#2A50E0`) | R4 / `special` | Smooth upright teardrop cabochon | vs `han_ngoc` (white block), `linh_tuyen_thuy` (vial) |
| 7 | `material_cuu_u_hoang_thach` | Cửu U Hoàng Thạch | `tho` (dark umber / ochre `#B47A40` & gold) | R4 / `ore` | Heavy uncarved stepped monolith slab | vs `huyen_hoang_thach` (carved yellow oval), `hau_tho_tinh` |
| 8 | `material_hoa_hinh_yeu_dan` | Hóa Hình Yêu Đan | neutral (iridescent jade / opal / crimson) | R4 / `beast` | Levitating orb w/ two tilted spirit rings | vs `yeu_dan` (clawed red orb), `yeu_dan_kim` (bare gold) |
| 9 | `material_yeu_dan_kim` | Kim Yêu Đan | neutral (burnished metallic gold / amber) | R3 / `beast` | Pure unadorned golden sphere | vs `yeu_dan` (red + claws), `hoa_hinh_yeu_dan` (ringed) |
| 10 | `material_yeu_hon_tinh` | Yêu Hồn Tinh | neutral (ghostly indigo `#8A3AB8` / soul `#CFC4FF`) | R4 / `beast` | Asymmetric twin-spire dagger shards | vs `loi_kich_moc`, `huyen_bang_tinh`, `thien_hoa_tinh` |
| 11 | `material_huyen_bang_tinh` | Huyền Băng Tinh | `thuy` (sapphire `#2A50E0` to frost `#C8F8FF`) | R4 / `special` | Symmetrical blooming diamond-lotus cluster | vs `huyen_bang_thach` (rock ore), `thien_thuy_ngoc` |
| 12 | `material_hau_tho_tinh` | Hậu Thổ Tinh | `tho` (amber-ochre `#B47A40` / honey-topaz) | R4 / `ore` | Three staggered flat-capped hexagonal pillars | vs `cuu_u_hoang_thach` (monolith), `dia_hoa_tinh` |

---

## Engineered Prompts (12/12)

### 1. `material_huyen_thiet` — Huyền Thiết
- **Data**: `id: huyen_thiet` | `element: kim` | `rarity: 2` | `resource_kind: ore` | `base_value: 35`
- **Lore**: Heavy dark iron tempered in deep veins. (Unblocks Tier 1 Metal custom forging and R2 Metal `earth_fire_furnace`.)
- **Contrast Note**: Squat, thick charcoal-black hexagonal hammered billet with bright gunmetal-silver specular bevels — contrasts with `tinh_thiet` (smooth pale-grey diagonal trapezoidal ingot), `xich_dong` (concave fiery-red boat ingot), and `han_thiet` (long slender frosted silver-blue tapered bar). Bright beveled top ridges ensure >= 7:1 local contrast against the dark warm-brown ground at 48 px.
- **Imagined *(review only, not sent)***: Resting heavily on the dark lacquer appraisal tray, this squat six-sided billet of meteorite-dark iron absorbs the lamplight across its dimpled charcoal flanks while its chiseled top bevels catch a crisp, cold steel glint. It feels impossibly dense for its palm-sized bulk, like a forged core pulled straight from an abyssal vein.
- **Subject *(53 words)***:
  > a squat, heavy hexagonal billet of forged meteorite-dark iron standing slightly angled, its dense charcoal-black surface covered in shallow hammered facets and rough cast texture, with sharp beveled top ridges catching crisp bright gunmetal-silver specular highlights under upper-left light and a faint cool steel sheen separating its dark mass cleanly from the background
- **Full Prompt (`STYLE % subject`)**:
  > A single inventory item icon for a historical grand-strategy RPG set in an original Chinese cultivation (xianxia) world: a squat, heavy hexagonal billet of forged meteorite-dark iron standing slightly angled, its dense charcoal-black surface covered in shallow hammered facets and rough cast texture, with sharp beveled top ridges catching crisp bright gunmetal-silver specular highlights under upper-left light and a faint cool steel sheen separating its dark mass cleanly from the background. The object alone, centred and filling about 80 % of the square, three-quarter view, on a plain very dark warm-brown background with a soft vignette. Refined semi-realistic painting, crisp edges and strong contrast so it reads at 48 pixels, gentle light from the upper left, a faint glow of spiritual energy where it suits. No text, no letters, no characters, no frame, no border, no watermark.

---

### 2. `material_han_thiet` — Hàn Thiết
- **Data**: `id: han_thiet` | `element: kim` | `rarity: 3` | `resource_kind: ore` | `base_value: 65`
- **Lore**: Cold-vein spirit iron prized for Core Formation treasures. (Unblocks Tier 2 Metal custom forging.)
- **Contrast Note**: Long, slender diamond-sectioned double-tapered frosted silver-blue bar with icy veins and hoarfrost — contrasts with `tinh_thiet` (thick smooth grey trapezoid), `huyen_thiet` (squat charcoal hexagon), and `han_ngoc` (chunky matte white jade block).
- **Imagined *(review only, not sent)***: Laid diagonally across the lacquer tray, this slender tapered bar of spirit iron gleams like polished winter silver under the lamp, with crisp glacial veins threading its length. Fine needles of white hoarfrost cling to its beveled edges, sending a pale blue chill over the tray's dark wood.
- **Subject *(51 words)***:
  > a long, slender, double-tapered bar of forged cold-vein spirit iron tilted diagonally, shaped with a crisp diamond cross-section in gleaming frosted silver-blue metal, laced along its length with luminous pale ice-white crystalline mineral veins and rimmed along its sharp metallic chamfers with delicate crisp hoarfrost needles and a faint icy-white glint
- **Full Prompt (`STYLE % subject`)**:
  > A single inventory item icon for a historical grand-strategy RPG set in an original Chinese cultivation (xianxia) world: a long, slender, double-tapered bar of forged cold-vein spirit iron tilted diagonally, shaped with a crisp diamond cross-section in gleaming frosted silver-blue metal, laced along its length with luminous pale ice-white crystalline mineral veins and rimmed along its sharp metallic chamfers with delicate crisp hoarfrost needles and a faint icy-white glint. The object alone, centred and filling about 80 % of the square, three-quarter view, on a plain very dark warm-brown background with a soft vignette. Refined semi-realistic painting, crisp edges and strong contrast so it reads at 48 pixels, gentle light from the upper left, a faint glow of spiritual energy where it suits. No text, no letters, no characters, no frame, no border, no watermark.

---

### 3. `material_huyen_bang_thach` — Huyền Băng Thạch
- **Data**: `id: huyen_bang_thach` | `element: thuy` | `rarity: 3` | `resource_kind: ore` | `base_value: 65`
- **Lore**: Dense glacial ore infused with chill water qi. (Unblocks Tier 2 Water/Ice custom forging.)
- **Contrast Note**: Wide, craggy horizontally terraced dark slate-indigo ore boulder laced with sapphire/glacier-cyan ice strata — contrasts with `linh_thach_khoang` (upright teardrop grey boulder with bright electric-blue core), `han_ngoc` (cut white jade block), and `huyen_bang_tinh` (pure symmetrical sapphire-cyan lotus crystal cluster with zero rock).
- **Imagined *(review only, not sent)***: Crouched like a broken cliff ledge on the appraisal tray, this heavy chunk of dark slate-indigo glacial ore shows raw horizontal layers of translucent deep-sapphire ice locked inside stone. Under the lamp, frosty vapour drifts thinly from its jagged lower fissures.
- **Subject *(55 words)***:
  > a wide, jagged chunk of raw glacial ore cleaved in terraced horizontal stone ledges of dark slate-indigo rock, deeply threaded with thick translucent mineral strata of rich sapphire-blue and pale glacier-cyan ice catching bright upper-left highlights, dusted with crisp white frost along its rough upper ridges and faint pale chill mist curling from its crevices
- **Full Prompt (`STYLE % subject`)**:
  > A single inventory item icon for a historical grand-strategy RPG set in an original Chinese cultivation (xianxia) world: a wide, jagged chunk of raw glacial ore cleaved in terraced horizontal stone ledges of dark slate-indigo rock, deeply threaded with thick translucent mineral strata of rich sapphire-blue and pale glacier-cyan ice catching bright upper-left highlights, dusted with crisp white frost along its rough upper ridges and faint pale chill mist curling from its crevices. The object alone, centred and filling about 80 % of the square, three-quarter view, on a plain very dark warm-brown background with a soft vignette. Refined semi-realistic painting, crisp edges and strong contrast so it reads at 48 pixels, gentle light from the upper left, a faint glow of spiritual energy where it suits. No text, no letters, no characters, no frame, no border, no watermark.

---

### 4. `material_yeu_vuong_cot` — Yêu Vương Cốt
- **Data**: `id: yeu_vuong_cot` | `element: ""` (neutral) | `rarity: 3` | `resource_kind: beast` | `base_value: 70`
- **Lore**: Dense bone harvested from a demon-beast lord. (Opens `beast2` economy tier; unblocks Tier 2 Beast-class custom forging.)
- **Contrast Note**: Bold sweeping crescent-curved ancient rib-horn bone with spiral ridges, bronze patina, and warm amber hollow marrow glow — contrasts sharply with `yeu_cot` (straight diagonal pale femur shaft with spiked socket).
- **Imagined *(review only, not sent)***: Arching boldly across the dark lacquer tray, this monumental curved segment of a demon-beast lord's ancient horn-rib carries deep natural spiral ridges stained with antique bronze patina over dense ivory. From its broken hollow base, a dim amber-gold marrow light still smolders softly.
- **Subject *(54 words)***:
  > a massive, sweeping crescent-curved ancient rib-horn bone from a demon-beast lord, formed of dense weathered warm-ivory bone with burnished bronze-tinged patina and deep sculpted natural spiral ridges running along its monumental arc, catching bright ivory highlights along its upper curve while a faint warm golden-amber marrow glow radiates softly from its fractured hollow base
- **Full Prompt (`STYLE % subject`)**:
  > A single inventory item icon for a historical grand-strategy RPG set in an original Chinese cultivation (xianxia) world: a massive, sweeping crescent-curved ancient rib-horn bone from a demon-beast lord, formed of dense weathered warm-ivory bone with burnished bronze-tinged patina and deep sculpted natural spiral ridges running along its monumental arc, catching bright ivory highlights along its upper curve while a faint warm golden-amber marrow glow radiates softly from its fractured hollow base. The object alone, centred and filling about 80 % of the square, three-quarter view, on a plain very dark warm-brown background with a soft vignette. Refined semi-realistic painting, crisp edges and strong contrast so it reads at 48 pixels, gentle light from the upper left, a faint glow of spiritual energy where it suits. No text, no letters, no characters, no frame, no border, no watermark.

---

### 5. `material_thien_hoa_tinh` — Thiên Hỏa Tinh
- **Data**: `id: thien_hoa_tinh` | `element: hoa` | `rarity: 4` | `resource_kind: special` | `base_value: 220`
- **Lore**: Crystallized heavenly fire essence condensed in deep lava vents. (Unblocks Tier 3–4 Fire/Light/Thunder custom forging and Fire/Lightning beast & insect advancement.)
- **Contrast Note**: Ethereal floating multi-pointed starburst prism of pure incandescent white-gold and vermilion-orange flame crystal with zero rock — contrasts with `dia_hoa_tinh` (chunky single molten orange-red crag embedded in dark volcanic rock) and `hau_tho_tinh` (solid hexagonal ochre-topaz pillars in dark basalt).
- **Imagined *(review only, not sent)***: Hovering just above the lacquer tray with weightless purity, this sharp multi-pointed crystal starburst blazes with an incandescent white-gold heart that melts outward into clean vermilion-orange facets. Crisp wisps of pure solar flame curl off its pristine tips, entirely free of earthly slag or ash.
- **Subject *(51 words)***:
  > an ethereal floating multi-pointed celestial star-prism crystal cluster of pure heavenly fire essence, composed of razor-sharp translucent faceted needles radiating outward from a blindingly bright incandescent white-gold core into luminous vermilion-orange flame crystal tips, completely free of rock or stone, wreathed in crisp delicate curling wisps of pure golden-white solar fire
- **Full Prompt (`STYLE % subject`)**:
  > A single inventory item icon for a historical grand-strategy RPG set in an original Chinese cultivation (xianxia) world: an ethereal floating multi-pointed celestial star-prism crystal cluster of pure heavenly fire essence, composed of razor-sharp translucent faceted needles radiating outward from a blindingly bright incandescent white-gold core into luminous vermilion-orange flame crystal tips, completely free of rock or stone, wreathed in crisp delicate curling wisps of pure golden-white solar fire. The object alone, centred and filling about 80 % of the square, three-quarter view, on a plain very dark warm-brown background with a soft vignette. Refined semi-realistic painting, crisp edges and strong contrast so it reads at 48 pixels, gentle light from the upper left, a faint glow of spiritual energy where it suits. No text, no letters, no characters, no frame, no border, no watermark.

---

### 6. `material_thien_thuy_ngoc` — Thiên Thủy Ngọc
- **Data**: `id: thien_thuy_ngoc` | `element: thuy` | `rarity: 4` | `resource_kind: special` | `base_value: 160`
- **Lore**: Pure celestial water jade formed in ancient spirit springs. (Unblocks Tier 3–4 Water/Ice/Darkness custom forging.)
- **Contrast Note**: Smooth, glossy upright teardrop cabochon of translucent azure-celadon jade with internal concentric water ripples and no metal — contrasts with `han_ngoc` (chunky opaque white jade block), `linh_tuyen_thuy` (gold-necked glass vial with tassel), and `huyen_bang_tinh` (sharp jagged sapphire-cyan crystal lotus).
- **Imagined *(review only, not sent)***: Centered upright on the dark lacquer tray, this flawlessly polished teardrop cabochon of celestial water jade glows from within like a captured drop of high mountain sky. Concentric luminous ripples hang motionless inside its glassy azure-celadon body under a soft sky-blue sheen.
- **Subject *(52 words)***:
  > a smooth, lustrous upright teardrop-shaped cabochon gemstone of pure translucent azure-celadon and deep cerulean celestial spirit jade, flawlessly polished without any metal setting, containing delicate concentric glowing water ripples suspended inside its crystal-clear liquid heart, catching a crisp bright white upper-left specular reflection and surrounded by a soft luminous sky-blue water-qi halo
- **Full Prompt (`STYLE % subject`)**:
  > A single inventory item icon for a historical grand-strategy RPG set in an original Chinese cultivation (xianxia) world: a smooth, lustrous upright teardrop-shaped cabochon gemstone of pure translucent azure-celadon and deep cerulean celestial spirit jade, flawlessly polished without any metal setting, containing delicate concentric glowing water ripples suspended inside its crystal-clear liquid heart, catching a crisp bright white upper-left specular reflection and surrounded by a soft luminous sky-blue water-qi halo. The object alone, centred and filling about 80 % of the square, three-quarter view, on a plain very dark warm-brown background with a soft vignette. Refined semi-realistic painting, crisp edges and strong contrast so it reads at 48 pixels, gentle light from the upper left, a faint glow of spiritual energy where it suits. No text, no letters, no characters, no frame, no border, no watermark.

---

### 7. `material_cuu_u_hoang_thach` — Cửu U Hoàng Thạch
- **Data**: `id: cuu_u_hoang_thach` | `element: tho` | `rarity: 4` | `resource_kind: ore` | `base_value: 160`
- **Lore**: Abyssal yellow-earth stone dense enough to anchor high-tier treasures. (Unblocks Tier 3–4 Earth/Darkness custom forging.)
- **Contrast Note**: Heavy uncarved stepped monolith slab of dark umber iron-earth stone with crisp antique-gold mineral veins and low smoky-ochre base qi — contrasts with `huyen_hoang_thach` (bright yellow ovoid carved with geometric formation lines) and `hau_tho_tinh` (glowing amber-topaz hexagonal crystal pillars).
- **Imagined *(review only, not sent)***: Sitting with immovable weight on the appraisal tray, this uncarved stepped monolith of dense dark-umber abyssal earth stone feels like a mountain shrunk to palm size. Natural hairline veins of antique gold gleam across its stark flat cleavage planes as a low smoky-ochre haze settles around its base.
- **Subject *(55 words)***:
  > a heavy, uncarved stepped monolith block of dense abyssal earth stone with stark angular natural cleavage ledges and broad flat shoulders, coloured in rich dark umber and weathered iron-brown rock threaded with crisp gleaming antique-gold and warm-ochre mineral veins, catching warm upper-left rim light while subtle low smoky-ochre earth qi settles heavily around its base
- **Full Prompt (`STYLE % subject`)**:
  > A single inventory item icon for a historical grand-strategy RPG set in an original Chinese cultivation (xianxia) world: a heavy, uncarved stepped monolith block of dense abyssal earth stone with stark angular natural cleavage ledges and broad flat shoulders, coloured in rich dark umber and weathered iron-brown rock threaded with crisp gleaming antique-gold and warm-ochre mineral veins, catching warm upper-left rim light while subtle low smoky-ochre earth qi settles heavily around its base. The object alone, centred and filling about 80 % of the square, three-quarter view, on a plain very dark warm-brown background with a soft vignette. Refined semi-realistic painting, crisp edges and strong contrast so it reads at 48 pixels, gentle light from the upper left, a faint glow of spiritual energy where it suits. No text, no letters, no characters, no frame, no border, no watermark.

---

### 8. `material_hoa_hinh_yeu_dan` — Hóa Hình Yêu Đan
- **Data**: `id: hoa_hinh_yeu_dan` | `element: ""` (neutral) | `rarity: 4` | `resource_kind: beast` | `base_value: 160`
- **Lore**: Core of a shape-transforming demon beast. (Joins `beast2`; unblocks Tier 3–4 Beast-class custom forging.)
- **Contrast Note**: Floating iridescent pearlescent jade-and-crimson orb with a misty shifting spirit silhouette inside and two tilted glowing outer spirit rings — contrasts with `yeu_dan` (deep-red pearl gripped in dark spiky claws) and `yeu_dan_kim` (bare unadorned solid burnished-gold sphere).
- **Imagined *(review only, not sent)***: Suspended slightly above the dark lacquer tray, this pearlescent jade-and-crimson core shimmers like oil on moonlit water as a ghostly shifting beast silhouette coils inside its misty heart. Two gossamer rings of pale luminous spirit light orbit it at a slant, catching the lamp's warm beam.
- **Subject *(49 words)***:
  > an unmounted levitating iridescent demon beast core orb shifting across lustrous pearlescent celadon-jade, moonlit opal, and deep rose-crimson sheen, its semi-translucent swirling mist interior hinting at a faint shifting spirit silhouette within, encircled at a crisp diagonal tilt by two slender luminous spirit-qi rings with bright specular upper-left highlights
- **Full Prompt (`STYLE % subject`)**:
  > A single inventory item icon for a historical grand-strategy RPG set in an original Chinese cultivation (xianxia) world: an unmounted levitating iridescent demon beast core orb shifting across lustrous pearlescent celadon-jade, moonlit opal, and deep rose-crimson sheen, its semi-translucent swirling mist interior hinting at a faint shifting spirit silhouette within, encircled at a crisp diagonal tilt by two slender luminous spirit-qi rings with bright specular upper-left highlights. The object alone, centred and filling about 80 % of the square, three-quarter view, on a plain very dark warm-brown background with a soft vignette. Refined semi-realistic painting, crisp edges and strong contrast so it reads at 48 pixels, gentle light from the upper left, a faint glow of spiritual energy where it suits. No text, no letters, no characters, no frame, no border, no watermark.

---

### 9. `material_yeu_dan_kim` — Kim Yêu Đan
- **Data**: `id: yeu_dan_kim` | `element: ""` (neutral) | `rarity: 3` | `resource_kind: beast` | `base_value: 160`
- **Lore**: Golden demon beast core prized for beast advancement and insect evolution. (Produced at `beast_lair` and dropped by Core Formation+ wild demon beasts.)
- **Contrast Note**: Pure, unadorned burnished-gold metallic-luster sphere with glowing honey-amber core filaments — contrasts with `yeu_dan` (crimson pearl in spiky bronze claws) and `hoa_hinh_yeu_dan` (iridescent pearl-jade-crimson orb encircled by diagonal halo rings).
- **Imagined *(review only, not sent)***: Resting cleanly in the center of the lacquer tray without mount or claw, this perfectly round golden beast core shines like a freshly burnished imperial bronze-gold mirror. Beneath its glossy metallic skin, fine coiled threads of warm honey-amber qi swirl softly toward a radiant heart.
- **Subject *(52 words)***:
  > a perfectly round, unadorned burnished-gold demon beast core sphere with mirror-smooth metallic-luster surface and rich warm antique-gold tone, glowing from within with intense honey-amber internal radiance and fine natural golden spirit filaments swirling visibly beneath its translucent glossy outer shell, accented by a crisp bright white-gold crescent highlight on its upper-left curve
- **Full Prompt (`STYLE % subject`)**:
  > A single inventory item icon for a historical grand-strategy RPG set in an original Chinese cultivation (xianxia) world: a perfectly round, unadorned burnished-gold demon beast core sphere with mirror-smooth metallic-luster surface and rich warm antique-gold tone, glowing from within with intense honey-amber internal radiance and fine natural golden spirit filaments swirling visibly beneath its translucent glossy outer shell, accented by a crisp bright white-gold crescent highlight on its upper-left curve. The object alone, centred and filling about 80 % of the square, three-quarter view, on a plain very dark warm-brown background with a soft vignette. Refined semi-realistic painting, crisp edges and strong contrast so it reads at 48 pixels, gentle light from the upper left, a faint glow of spiritual energy where it suits. No text, no letters, no characters, no frame, no border, no watermark.

---

### 10. `material_yeu_hon_tinh` — Yêu Hồn Tinh
- **Data**: `id: yeu_hon_tinh` | `element: ""` (neutral) | `rarity: 4` | `resource_kind: beast` | `base_value: 180`
- **Lore**: Crystallized demon-beast soul essence condensed from ancient lairs. (High-tier beast advancement catalyst and Nascent Soul+ wild beast drop.)
- **Contrast Note**: Asymmetric upright twin-spire dagger shards of translucent ghostly indigo-violet spirit glass trapping a bright pale silver-cyan soul wisp — unique indigo-violet crystal silhouette among all 25 materials, clearly distinct from `loi_kich_moc` (forked dark branch), `huyen_bang_tinh` (symmetrical sapphire-cyan lotus), and `thien_hoa_tinh` (floating orange-gold starburst).
- **Imagined *(review only, not sent)***: Standing sharp and tilted on the dark lacquer tray, these jagged twin blades of translucent ghostly indigo-violet crystal look brittle as chilled spirit glass. Trapped deep inside the taller spire, a pale silver-cyan wisp of condensed beast soul flickers with eerie cold luminance.
- **Subject *(51 words)***:
  > an asymmetric upright cluster of razor-sharp jagged twin-spire dagger crystal shards formed of translucent ghostly deep-indigo and spectral amethyst-violet spirit glass, leaning gently to the right, with crisp icy-lavender faceted edges catching upper-left light and a bright flickering wisp of pale silver-cyan soul-light visibly trapped glowing inside the taller central shard
- **Full Prompt (`STYLE % subject`)**:
  > A single inventory item icon for a historical grand-strategy RPG set in an original Chinese cultivation (xianxia) world: an asymmetric upright cluster of razor-sharp jagged twin-spire dagger crystal shards formed of translucent ghostly deep-indigo and spectral amethyst-violet spirit glass, leaning gently to the right, with crisp icy-lavender faceted edges catching upper-left light and a bright flickering wisp of pale silver-cyan soul-light visibly trapped glowing inside the taller central shard. The object alone, centred and filling about 80 % of the square, three-quarter view, on a plain very dark warm-brown background with a soft vignette. Refined semi-realistic painting, crisp edges and strong contrast so it reads at 48 pixels, gentle light from the upper left, a faint glow of spiritual energy where it suits. No text, no letters, no characters, no frame, no border, no watermark.

---

### 11. `material_huyen_bang_tinh` — Huyền Băng Tinh
- **Data**: `id: huyen_bang_tinh` | `element: thuy` | `rarity: 4` | `resource_kind: special` | `base_value: 200`
- **Lore**: Profound glacial essence crystallized at deep spirit springs. (Produced via `hot_spring` `site_split`; used for Water/Ice beast advancement and Frost-Silk Worm / Spirit-Siphon Cicada / Shadow-Veil Moth evolution.)
- **Contrast Note**: Symmetrical blooming diamond-lotus cluster of pure translucent deep sapphire-blue and frost-cyan ice facets with zero rock — contrasts with rough rocky `huyen_bang_thach` ore, blocky white `han_ngoc`, smooth teardrop `thien_thuy_ngoc`, and asymmetric indigo-violet twin-shard `yeu_hon_tinh`.
- **Imagined *(review only, not sent)***: Blooming upward on the dark lacquer tray like a frozen jewel flower, this pure diamond-cut cluster of eternal ice facets shifts from deep sapphire at its heart to crisp frost-cyan along every razor ridge. Zero rock mars its translucent petals, and faint curls of frozen vapour drift off its sharpest points.
- **Subject *(52 words)***:
  > a pure, symmetrical blooming lotus-crown cluster of sharp diamond-faceted eternal ice crystals with zero rock base, featuring a central upright faceted prism flanked by splayed translucent crystal petals in deep sapphire-blue fading to brilliant frost-cyan at the tips, gleaming with razor-crisp white specular edge highlights and faint delicate wisps of frozen vapour
- **Full Prompt (`STYLE % subject`)**:
  > A single inventory item icon for a historical grand-strategy RPG set in an original Chinese cultivation (xianxia) world: a pure, symmetrical blooming lotus-crown cluster of sharp diamond-faceted eternal ice crystals with zero rock base, featuring a central upright faceted prism flanked by splayed translucent crystal petals in deep sapphire-blue fading to brilliant frost-cyan at the tips, gleaming with razor-crisp white specular edge highlights and faint delicate wisps of frozen vapour. The object alone, centred and filling about 80 % of the square, three-quarter view, on a plain very dark warm-brown background with a soft vignette. Refined semi-realistic painting, crisp edges and strong contrast so it reads at 48 pixels, gentle light from the upper left, a faint glow of spiritual energy where it suits. No text, no letters, no characters, no frame, no border, no watermark.

---

### 12. `material_hau_tho_tinh` — Hậu Thổ Tinh
- **Data**: `id: hau_tho_tinh` | `element: tho` | `rarity: 4` | `resource_kind: ore` | `base_value: 190`
- **Lore**: Dense primeval earth crystal drawn from ancient yellow-stone veins. (Produced via Earth `mine` `site_split`; used for Earth beast advancement and Venom-Jade Scarab / Shadow-Veil Moth evolution.)
- **Contrast Note**: Sturdy geometric trio of flat-capped hexagonal amber-ochre and honey-topaz crystal pillars anchored in dark basalt — contrasts with carved bright-yellow ovoid `huyen_hoang_thach`, dark uncarved monolith `cuu_u_hoang_thach`, molten red-orange crag `dia_hoa_tinh`, and floating starburst `thien_hoa_tinh`.
- **Imagined *(review only, not sent)***: Anchored solidly on the dark lacquer tray in a small collar of black basalt, three stout six-sided crystal pillars of warm amber-ochre and honey-topaz rise in staggered steps. The upper-left lamp sets their beveled geometric caps gleaming while steady golden-brown primeval earth light glows warmly from their dense core.
- **Subject *(54 words)***:
  > a sturdy geometric cluster of three staggered thick hexagonal prism crystal pillars with flat beveled six-sided caps, coloured in rich translucent warm amber-ochre and glowing honey-topaz primeval earth crystal, firmly rooted at the bottom in a small rough dark charcoal-basalt rock bed, shining with bright warm golden-amber inner radiance and crisp upper-left facet highlights
- **Full Prompt (`STYLE % subject`)**:
  > A single inventory item icon for a historical grand-strategy RPG set in an original Chinese cultivation (xianxia) world: a sturdy geometric cluster of three staggered thick hexagonal prism crystal pillars with flat beveled six-sided caps, coloured in rich translucent warm amber-ochre and glowing honey-topaz primeval earth crystal, firmly rooted at the bottom in a small rough dark charcoal-basalt rock bed, shining with bright warm golden-amber inner radiance and crisp upper-left facet highlights. The object alone, centred and filling about 80 % of the square, three-quarter view, on a plain very dark warm-brown background with a soft vignette. Refined semi-realistic painting, crisp edges and strong contrast so it reads at 48 pixels, gentle light from the upper left, a faint glow of spiritual energy where it suits. No text, no letters, no characters, no frame, no border, no watermark.

---

## Verification & Generation Commands

Dry-run verification (no OpenAI API calls):

```powershell
python -I tools/asset-pipeline/icons/gen_item_icons.py --only material_huyen_thiet,material_han_thiet,material_huyen_bang_thach,material_yeu_vuong_cot,material_thien_hoa_tinh,material_thien_thuy_ngoc,material_cuu_u_hoang_thach,material_hoa_hinh_yeu_dan,material_yeu_dan_kim,material_yeu_hon_tinh,material_huyen_bang_tinh,material_hau_tho_tinh --dry
```

Generation (after prompt review):

```powershell
python -I tools/asset-pipeline/icons/gen_item_icons.py --only material_huyen_thiet,material_han_thiet,material_huyen_bang_thach,material_yeu_vuong_cot,material_thien_hoa_tinh,material_thien_thuy_ngoc,material_cuu_u_hoang_thach,material_hoa_hinh_yeu_dan,material_yeu_dan_kim,material_yeu_hon_tinh,material_huyen_bang_tinh,material_hau_tho_tinh
```
