/**
 * Disk-verified painted asset URL resolvers for shared Rosewood components and windows.
 *
 * Every returned `/assets/...` URL points to a real file confirmed present on disk
 * under `assets/` (zero speculative filenames, zero HTTP 404s, zero raw `#hex`).
 * Supports deterministic fallback pools, `icons/symbols/elem_*_cb.png` colourblind
 * variants, and optional runtime manifest hydration for `portraits.json`.
 */

import { useSyncExternalStore } from "react";
import {
  REALM_FRAME_APERTURES,
  getCachedPortraitManifest,
  resolveCharacterPortraitUrl,
  type CharacterPortraitInput,
  type PortraitManifest,
} from "../windows/character/portrait_resolver.js";

export { REALM_FRAME_APERTURES };

/** FNV-1a 32-bit deterministic string hash for stable visual mapping across renders. */
export function stableAssetHash(input: string): number {
  let h = 2166136261;
  for (let i = 0; i < input.length; i += 1) {
    h ^= input.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}

function normSlug(raw: string | null | undefined): string {
  if (raw === null || raw === undefined) return "";
  return raw
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[đĐ]/g, "d")
    .toLowerCase()
    .trim()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "");
}

/** Preserves hyphens when matching bespoke `assets/icons/items/named_*.png` stems (`W21-03-03`). */
function normNamedSlug(raw: string | null | undefined): string {
  if (raw === null || raw === undefined) return "";
  return raw
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[đĐ]/g, "d")
    .toLowerCase()
    .trim()
    .replace(/^item:/, "")
    .replace(/^named[_-]/, "")
    .replace(/[^a-z0-9_-]+/g, "-")
    .replace(/^[-_]+|[-_]+$/g, "");
}

/** Exact verified count of contiguous `assets/art/places/1.webp`..`1494.webp` plates. */
export const PLACE_ART_COUNT = 1494;

/** Exact verified `assets/ui/ornaments/watermark_bagua.png` overlay path. */
export const WATERMARK_BAGUA_URL = "/assets/ui/ornaments/watermark_bagua.png";

/** Exact verified `assets/ui/ornaments/rarity_ribbon_mask.png` kit piece path. */
export const RARITY_RIBBON_URL = "/assets/ui/ornaments/rarity_ribbon_mask.png";

/** Returns inset CSS percentages clipping a portrait strictly inside the realm frame's inner aperture. */
export function realmApertureInsetStyle(realmIndex: number): {
  readonly position: "absolute";
  readonly left: string;
  readonly top: string;
  readonly right: string;
  readonly bottom: string;
  readonly overflow: "hidden";
} {
  const idx = Math.max(0, Math.min(REALM_FRAME_APERTURES.length - 1, Math.trunc(realmIndex)));
  const [l, t, r, b] = REALM_FRAME_APERTURES[idx] ?? REALM_FRAME_APERTURES[0] ?? ([0.05, 0.04, 0.95, 0.96] as const);
  return {
    position: "absolute",
    left: `${(l * 100).toFixed(2)}%`,
    top: `${(t * 100).toFixed(2)}%`,
    right: `${((1 - r) * 100).toFixed(2)}%`,
    bottom: `${((1 - b) * 100).toFixed(2)}%`,
    overflow: "hidden",
  };
}

const TRADE_GOOD_SET: ReadonlySet<string> = new Set(
  [
    "anh_tam_lien bach_kim_hoa bang_tam_thao class_beast1 class_beast2 class_herb1 class_herb2 class_herb3 class_ore1 class_ore2 class_special1 class_special2 cuu_u_hoang_thach dia_hoa_tinh dia_nhu_sam han_ngoc han_suong_lien han_thiet hau_tho_linh_sam hau_tho_tinh",
    "hoa_hinh_yeu_dan hoa_linh_chi hoa_than_qua hoang_tinh_sam hon_nguyen_dao_chi hu_khong_hoa huyen_bang_thach huyen_bang_tinh huyen_hoang_qua huyen_hoang_thach huyen_thiet huyet_ngoc_qua kim_tuy_qua linh_moc_tam linh_thach_khoang linh_tuyen_thuy loi_kich_moc",
    "ngoc_tuy_chi ngung_khi_thao thai_duong_qua thanh_lo_truc thanh_phong_diep thanh_tam_lien thien_ha_ngoc_lien thien_hoa_tinh thien_thuy_ngoc thiet_tuyen_thao thuy_nguyet_lan tinh_thiet tu_kim_sa tu_loi_truc u_minh_chi van_nien_moc_linh xich_dong xich_huyet_dang",
    "xich_tinh_linh_chi yeu_cot yeu_dan yeu_dan_kim yeu_hon_tinh yeu_thu_bi yeu_vuong_cot",
  ]
    .join(" ")
    .split(" "),
);

const ITEM_FILE_SET: ReadonlySet<string> = new Set(
  [
    "artifact_an artifact_ban_tinh artifact_bua_ren artifact_but_long artifact_cam artifact_cham artifact_chuong artifact_chuong_rong artifact_co artifact_con artifact_cung artifact_dang artifact_dao_bao artifact_giap artifact_ho_lo artifact_huong_lo",
    "artifact_keo_cat artifact_kinh artifact_ky artifact_lac_thiet artifact_loi_truong artifact_mao artifact_ngoc_boi artifact_nhan artifact_phi_kiem artifact_phien artifact_phu artifact_quat_so artifact_sao_do artifact_thuan artifact_thuong artifact_tien_tieu",
    "cong_phap_hoa cong_phap_kim cong_phap_moc cong_phap_tho cong_phap_thuy diagram_manual herb_anh_tam_lien herb_bach_kim_hoa herb_bang_tam_thao herb_dia_nhu_sam herb_han_suong_lien herb_hau_tho_linh_sam herb_hoa_linh_chi herb_hoa_than_qua herb_hoang_tinh_sam",
    "herb_hon_nguyen_dao_chi herb_hu_khong_hoa herb_huyen_hoang_qua herb_huyet_ngoc_qua herb_kim_tuy_qua herb_ngoc_tuy_chi herb_ngung_khi_thao herb_thai_duong_qua herb_thanh_lo_truc herb_thanh_phong_diep herb_thanh_tam_lien herb_thien_ha_ngoc_lien",
    "herb_thiet_tuyen_thao herb_thuy_nguyet_lan herb_tu_loi_truc herb_u_minh_chi herb_van_nien_moc_linh herb_xich_huyet_dang herb_xich_tinh_linh_chi material_cuu_u_hoang_thach material_dia_hoa_tinh material_han_ngoc material_han_thiet material_hau_tho_tinh",
    "material_hoa_hinh_yeu_dan material_huyen_bang_thach material_huyen_bang_tinh material_huyen_hoang_thach material_huyen_thiet material_linh_moc_tam material_linh_thach_khoang material_linh_tuyen_thuy material_loi_kich_moc material_thien_hoa_tinh",
    "material_thien_thuy_ngoc material_tinh_thiet material_tu_kim_sa material_xich_dong material_yeu_cot material_yeu_dan material_yeu_dan_kim material_yeu_hon_tinh material_yeu_thu_bi material_yeu_vuong_cot pill_bang_tam_ngung_than_dan pill_canh_kim_tinh_can_dan",
    "pill_dien_tho_dan pill_duong_hon_dan pill_hau_tho_tinh_can_dan pill_hoa_anh_dan pill_hoa_than_dan pill_hoang_long_dan pill_hoi_xuan_dan pill_huyen_thuy_tinh_can_dan pill_huyet_khi_dan pill_huyet_sat_dan pill_khai_ngo_dan pill_kien_tam_dan pill_lieu_nguyen_dan",
    "pill_ngoc_tuy_dan pill_ngung_nguyen_dan pill_phan_thien_dao_dan pill_sinh_co_tao_hoa_dan pill_tay_mach_dan pill_tay_tuy_dan pill_thai_thanh_hoa_dan pill_thanh_doc_dan pill_thanh_hu_tinh_tran_dan pill_thanh_lo_nguyen_dan pill_thanh_moc_tinh_can_dan",
    "pill_thien_hoa_nguyen_dan pill_thien_nguyen_tho_dan pill_tinh_tam_dan pill_truc_co_dan pill_tu_khi_dan pill_tu_van_dan pill_tuyet_lien_giai_doc_dan pill_xich_diem_dan pill_xich_diem_tinh_can_dan talisman_an_than talisman_canh_kim_phu talisman_doc_sat_phu",
    "talisman_hoa_cau talisman_huyen_thuan_phu talisman_kim_cuong talisman_liet_hoa_phu talisman_pha_canh talisman_phu_bao talisman_suc_dia talisman_than_hanh talisman_thanh_tam talisman_thiet_cot_phu treasure_bat_tu_thanh_moc_tam treasure_cuu_chuyen_dinh_hon_chau",
    "treasure_dao_an treasure_dao_slip treasure_dia_mach_linh_tam treasure_han_bang_linh_phach treasure_linh_can_qua treasure_ngo_dao_co_tra treasure_ngu_sac_linh_lo treasure_tay_tran_linh_tuyen treasure_thai_at_tinh_can_lien treasure_thai_hu_khong_tinh",
    "treasure_thien_cong_dao_tinh treasure_thien_loi_dao_tuy",
  ]
    .join(" ")
    .split(" "),
);

/** Exact disk-verified set of all 731 bespoke `assets/icons/items/named_*.png` stems (`W21-03-03`). */
export const NAMED_ITEM_ICON_SET: ReadonlySet<string> = new Set(
  [
    "blade-edge-hiding-robe blade-mirror-trace-sword blade-rain-calling-sword blade-sword-intent-jade blade-sword-nest-flag blade-thousand-cut-sword blade-thread-edge-sword blade-tortoise-edge-armour blade-twin-edge-sword blade-unbroken-edge-ring blade-whetted-ring body-bone-cleaver body-echo-skin-drum body-first-stand-pendant body-flesh-seal body-iron-gate-armour body-iron-skin-ring body-mountain-gate-shield body-mountain-hide-armour body-mountain-splitting-axe body-pledge-anchor body-stone-answer-ring body-stone-marrow-pendant body-tempered-marrow-ring body-vajra-hide-armour bt-black-backed-mirror bt-clear-heart-mirror bt-coast-wine-gourd bt-fisher-sword bt-frost-lotus-banner bt-frost-star-ring bt-glacier-bastion-plate bt-glazed-frost-sword bt-ice-hole-blade bt-ice-knot-needle bt-ink-frost-robe bt-jade-vessel bt-last-order-seal bt-locust-lid-shield bt-locust-shade-seal bt-pavilion-frost-seal bt-plum-father-cape bt-red-plum bt-river-ice-gourd",
    "bt-seal-oil-coat bt-snow-step-sword bt-white-plum bt-winter-robe bth-claw-king-shell bth-crossing-lamp bth-ferry-token-ring bth-following-wind-fan bth-phieu-bong-tide-mirror bth-shell-gatherer-robe bth-strait-crossing-coat bvc-blue-luan-whistle bvc-moulted-feather-fan bvc-ninety-nine-feather-fan cc-crane-down-robe cc-green-field-bell cc-winter-terrace-cloak chc-first-weave-robe chc-red-cloud-shuttle chc-season-woven-robe ck-counterweight-coin ck-hallmark-seal ck-house-weight ck-hundred-fold-crucible ck-refiner-robe cl-captains-ring cl-east-pillar-shield cl-fathers-rope-knot cl-first-sheaf-bell cl-flood-year-coat cl-golden-reeling-needle cl-granary-seal cl-keystone-toll-seal cl-locust-dye-robe cl-misty-wave-mirror cl-mulberry-thimble cl-old-locust-seal cl-returning-ink-pendant cl-seed-store-gourd cl-swallow-hall-fan cl-ta-hall-seal cl-white-sand-robe ct-armillary-ring ct-dipper-array-flag ct-ecliptic-flag ct-prioress-robe ct-star-lake-mirror",
    "cv-abbess-rain-robe cv-rain-calling-banner cv-season-seal cv-seed-rice-gourd dm-bitter-well-gourd dm-black-wind-sabre dm-blood-red-robe dm-blood-seal dm-borrowed-wick-lamp dm-cave-orchid-pendant dm-cracked-bell dm-ink-grinder-robe dm-ink-needle dm-karst-lamp dm-pedlar-robe dm-sons-lamp dq-felt-rider-coat dq-gamblers-ember-ring dq-lost-silver-tally dq-night-glow-cup dq-night-sabre dq-red-feather-sabre earth-boulder-ring-mail earth-boundary-flag earth-clay-seal-ring earth-deep-carrier-ring earth-dust-veil-robe earth-mountain-mooring-anchor earth-mountain-pressing-seal earth-quarryman-pick earth-remembering-stone-pendant earth-slow-sand-needle earth-stone-debt-necklace earth-unmoving-gate-shield fire-ashen-phoenix-fan fire-blood-kindling-ring fire-cinder-ring fire-cinder-steel-mail fire-ember-fan fire-furnace-mouth-gourd fire-hearth-ember-ring fire-hearth-keeper-pendant fire-long-ember-censer fire-phoenix-plume-armour fire-red-sun-seal",
    "fire-smouldering-robe fire-undying-ember-lantern force-chaos-ash-to-void-pendant force-chaos-drain-signet force-chaos-foreclosure-seal force-chaos-hollow-bell force-chaos-hollow-ring force-chaos-hollow-robe force-chaos-last-bargain-locket force-chaos-ledger-branding-iron force-chaos-ledger-murmur-pendant force-chaos-ledger-seal force-chaos-null-plate force-chaos-open-vein-ring force-chaos-primordial-mirror force-chaos-shock-zither general-bulwark-shield general-five-phase-flag general-heaven-purchasing-coin general-hundred-patch-armour general-long-road-robe general-mirror-of-second-seat general-pilgrim-sword general-seekers-pendant general-stitchwind-needles general-talisman-bearer-ring general-waking-lantern general-wayfarer-ring hc-canopy-furnace hc-cinnabar-robe hc-fume-censer hc-nine-cycle-gourd hc-sulphur-fan hd-gracious-door-fan hd-longing-gourd hd-phi-hong hd-red-bean-robe hd-second-cup-pot hd-toadwood-ring hd-trellis-needles",
    "hlm-asking-axe hlm-first-light-heart hlm-lead-raft-banner hlm-white-wax-robe hlo-coal-carrier-ring hlo-first-snow-jacket hlo-nine-year-ember hlo-snow-melt-gourd hlo-steam-censer hlo-whale-road-spear hn-frost-lotus-pin hn-moon-fish-lantern hn-nacre-robe hn-tuyet-loc-fist-pearl hs-between-the-notes-flute hs-blazing-sun-fan hs-blunt-back-iron-blade hs-cracked-sorghum-gourd hs-crane-bone-pendant hs-fifth-month-plum hs-lone-crane hs-mirror-of-seas-and-fields hs-north-wind-breath hs-pool-bell hs-purple-smoke-furnace hs-quy-khu-vase hs-rain-weathered-bamboo-hat hs-scorched-robe hs-threadbare-robe hs-unmoving-hour-bead ht-dipper-talisman-seal ht-rainfast-ink-gourd ht-silver-candle ice-black-ledger-mirror ice-deep-freeze-ring ice-glacier-plate ice-hoarfrost-fan ice-hoarfrost-needle ice-hoarfrost-tide-shield ice-moonrime-sword ice-rimed-band ice-sleeping-marrow-pendant ice-stilled-thread-needle ice-winter-toll-seal ld-ferry-master-oilskin",
    "ld-first-fleet-anchor ld-last-white-sail ld-nine-bend-toll-seal lg-ice-hook lg-old-sitter-gourd lg-river-bottom-stone lg-sitting-robe lg-snow-cape lh-bolt-ice-bell lh-cloud-bridge-flags lh-cold-geese-sword lh-crane-shoal-seal lh-dao-sa-ferry-coat lh-dao-sa-nail-needles lh-eight-marks-robe lh-empty-frost-scabbard lh-evening-glow-brush lh-evening-market-fan lh-fathers-copper lh-geese-hall-war-coat lh-gorge-anchor-seal lh-grey-felt-watch-coat lh-grey-sisters-beads lh-grey-walk-sword lh-last-ferry-anchor lh-lone-duck-ring lh-miasma-edge-veil lh-miasma-watch-lantern lh-miners-gate-coat lh-pear-branch-sword lh-red-maple-gourd lh-ruin-warden-anchor lh-scribes-reed-brush lh-shell-coin-ring lh-snow-veil-robe lh-stern-lamp lh-sunset-cloud-robe lh-sunset-cloud-seal lh-thanh-suong lh-treasury-wall-armour lh-tu-dien lh-van-gian-miner-lamp lh-vo-dinh-tally ln-bark-hide-vest ln-ember-pendant ln-frost-digger-coat ln-lock-breaker-seal ln-lynx-bone-axe",
    "ln-lynx-pelt-armour ln-old-bronze-lamp ln-pine-felling-axe ln-robber-ring ln-thawing-brazier ls-arrow-scarred-armour ls-black-wind-hook ls-door-shield ls-false-cloud-seal ls-ferry-anchor ls-folded-map-robe ls-miasma-veil-robe ls-snare-wire-coins ls-thu-am-goat-bell ls-thunder-pendant ls-thuy-khau-stern-lamp ls-unlit-sail ls-white-wind-hook ltp-cellar-leather ltp-cut-wine-cask ltp-hundred-jar-seal ltp-red-dawn-robe ltp-sweet-dew-needles ltp-sweet-spring-cup metal-armoury-banner metal-black-nail-needle metal-blood-seasoned-whetstone metal-bronze-peal-bell metal-clear-mind-jade metal-copper-sling-coin metal-earthbind-anchor metal-giantfall-ring metal-heaven-minted-coin metal-hundred-edge-flying-sword metal-iron-temper-ring metal-ironwall-plate metal-ninth-bell-ring metal-ring-of-returning-edge metal-tortoise-scale-armour metal-whetstone-jade-pendant metal-woodsplitter-axe mf-apricot-gourd mf-azure-ring mf-carried-array-flag mf-clinic-pendant",
    "mf-fog-bell mf-golden-valley-coin mf-golden-valley-seal mf-green-pearl mf-hull-armour mf-listening-bronze-mirror mf-loom-of-letters-seal mf-losing-hand-ring mf-paid-shield mf-peach-spring-painting mf-pigment-gourd mf-pledge-coin mf-scorched-cloud-seal mf-sea-crossing-anchor mf-second-spring-needles mf-surety-jade mf-tu-house-ring mf-tu-house-robe mf-vault-robe mf-vermilion-azure-censer mf-way-out-knot ml-answering-bell ml-jade-pendants ml-lam-ngoc-chip ml-luan-bell ml-ringing-rite-robe ml-winter-crack mv-cloud-herding-lance mv-dap-van-bridle-ring mv-herder-felt-armour mv-ram-horn-pennant mv-well-digger-plumb mv-whirlwind-abbey-habit ngt-han-mai-snow-cloak ngt-plum-in-snow-sword ngt-thach-khau-tiger-hide nhat_nguyet_thuc_kinh nhat_thuc_thien_quang_kiem np-dawn-cloud-brush np-dusk-rain-seal np-maple-scholar-robe np-mulberry-hemp-robe np-painted-beam-banner np-southern-cloud-seal nt-breath-cloth nt-first-file-banner nt-lake-drum nt-point-felt-coat",
    "nt-point-sword nt-rear-guard-shield nv-cloud-washing-brush nv-mothers-portrait-brush nv-one-cloud-robe nv-plain-silk-scroll nv-pool-house-mirror nv-upside-down-sky-scroll pm-ash-seat-censer pm-chrysanthemum-fan pm-cuc-vien-leather pm-dan-huynh-pendant pm-dawn-call-pipe pm-dawn-jade pm-dawn-plume-fan pm-first-silk-robe pm-five-colour-robe pm-left-wing-fan pm-morning-light-robe pm-morning-sun-fan pm-nest-lattice-seal pm-nest-thread-banner pm-remnant-score-zither pm-right-wing-fan pm-righteous-hall-mail pm-rites-drum pm-score-archive-robe pm-siege-line-fan pm-tieu-thieu-quan pm-tower-rain-chain-sword pm-vent-ash-robe pm-virtue-hall-robe pm-writ-bird-banner pm-wutong-leaf-robe pm-wutong-seal pm-wutong-twig-ring pvd-cinder-knuckle-ring pvd-cradle-feather pvd-moving-fire-hide pvd-sitting-stone-mail pvd-weiqi-board-shield pvd-xich-ha-ky py-contract-blade py-contract-seal py-grey-sleeve py-sleeve-token s2a-a1-pear-blossom-frost-veil",
    "s2a-a10-furnace-ash-veil-armour s2a-a11-blood-debt-shroud s2a-a12-sun-stele-sanctuary-shield s2a-a13-grave-omen-veil-robe s2a-a14-storm-screen-armour s2a-a15-white-sail-wind-veil s2a-a2-simmer-lid-wood-ward s2a-a3-counter-thorns-ward s2a-a4-cornerstone-anchor-ward s2a-a5-dipper-metal-parry-ward s2a-a6-spirit-parasol-canopy-ward s2a-a7-glacier-lock-reserve s2a-a8-hundred-bell-eaves-reserve s2a-a9-silence-cadence-robe s2c-d1-black-lacquer-skiff-lantern s2c-d1-dipper-law-starlight-sword s2c-d1-falling-petal-sunset-blade s2c-d1-hao-nguyet-silver-mirror s2c-d1-hollow-rib-cipher-needles s2c-d1-napping-abbot-tavern-fan s2c-d1-soaring-crimson-vault-sword s2c-d1-vermilion-luan-shao-fan s2c-d10-iron-verdict-seal s2c-d10-iron-verdict-touchstone s2c-d10-star-plumb-jade s2c-d10-star-plumb-line s2c-d11-ferry-current-cloak s2c-d11-ferry-current-pole s2c-d11-rain-screen-blade s2c-d11-rain-screen-pendant s2c-d12-hidden-string-bell s2c-d12-hidden-string-pick",
    "s2c-d12-jade-reed-chime s2c-d12-jade-reed-robe s2c-d12-sulphur-plume-fan s2c-d12-sulphur-plume-mantle s2c-d14-ash-sealed-cooling-poultice s2c-d14-cinnabar-furnace-gourd s2c-d14-clear-spirit-dew-phial s2c-d14-green-dew-herb-satchel s2c-d14-iron-marrow-bone-balm s2c-d14-nine-turn-brass-pill-box s2c-d14-smoke-woven-apothecary-belt s2c-d14-venom-tasters-jade-vial s2c-d2-bitter-pine-flute-pendant s2c-d2-brook-clear-abacus s2c-d2-celadon-steam-bowl s2c-d2-crimson-oasis-bell s2c-d2-duckweed-lotus-blade s2c-d2-dusk-marker-blade s2c-d2-eclipse-bronze-shard s2c-d2-glacier-snow-zither s2c-d2-lingzhi-butterfly-gourd s2c-d2-orchid-sanctuary-bell s2c-d2-shadow-ledger-brush s2c-d2-spirit-peach-censer s2c-d2-tide-jasper-pearl-spear s2c-d2-wreck-oil-ferry-lantern s3-d8-apothecarys-mortar-charm s3-d8-cinnabar-brush-rest s3-d8-current-riders-mile-boots s3-d8-pill-fire-tempered-ring s3-d8-spirit-dew-trowel s3-d8-surveyors-array-compass soul-song-seal-clear-mind-robe",
    "soul-song-seal-echoing-ring soul-song-seal-hushed-vigil-cuirass soul-song-seal-ledger-seal soul-song-seal-mourning-robe soul-song-seal-muffled-temple-bell soul-song-seal-ninth-vigil-heart-lamp soul-song-seal-quiet-mind-ring soul-song-seal-rain-listening-zither soul-song-seal-sandalwood-censer soul-song-seal-seal-bearers-ring soul-song-seal-thousand-string-zither soul-song-seal-toll-counting-needle soul-song-seal-waking-soul-jade st-cold-night-lantern st-hundred-wards-flag st-lantern-maker-brush ta-canglang-harpoon ta-goose-bone-beads ta-sworn-ice-ring ta-white-whale-coat tb-crucible-lid tb-furnace-apron tb-grown-red-pearl tb-land-riches-seal tb-red-gold-furnace-sword tb-third-price-mirror tc-cinder-censer tc-grain-rain-fan tc-purple-lingzhi-gourd tc-terrace-bell td-bridge-cutter td-broken-ice-flags td-clear-sound-zither td-coiled-root-banner td-drowned-abbey-habit td-ferry-rope-needles td-ferryman-gourd td-ford-governor-coat",
    "td-ford-governor-lantern td-ford-governor-seal td-hall-of-voices-robe td-keel-board-shield td-last-bridge-knot td-listening-robe td-moon-lake-mirror td-nine-bend-ring td-pine-heart-censer td-pine-needle-tuning-pendant td-pine-rain-fan td-pine-wave-seal td-quy-dieu-pearl td-startled-goose-pin td-still-water-lamp td-twelfth-song-robe td-wandering-dragon-sash td-ward-song-seal td-white-wolf-fang tht-coal-black-apron tht-quench-robe tht-river-tongs tht-star-brand tht-three-years-tax thunder-forked-light-sword thunder-heartbeat-of-heaven-drum thunder-lightning-step-charm thunder-ninth-tribulation-seal thunder-peal-heart-pendant thunder-spark-needle thunder-static-band thunder-stormcaller-drum thunder-stormcloud-armour thunder-stormveil-robe thunder-thunderclap-bell thunder-tribulation-rod thunder-winnings-band tk-asking-blade tk-evening-sword tk-map-coat tp-autumn-grave-bell tp-barred-door-robe tp-grave-drum tp-lined-winter-robe tp-nine-graves-zither",
    "tp-resentment-jade-seal ts-caravan-shield ts-lone-smoke-sabre ts-quench-hammer ttg-caravan-bell ttg-three-nights-coat ttg-wolf-winter-bow ttv-fisher-oilskin ttv-flood-terrace-fan ttv-flowering-bell ttv-rain-measure-gourd ttv-seed-picker-ring ttv-seed-warming-censer tv-charcoal-clamp-robe tv-cliff-bark-shield tv-cove-wind-fan tv-dong-lam-spear tv-emerald-haze-seal tv-empty-green-robe tv-founders-seed-gourd tv-foundling-cloth tv-green-furnace tv-green-moss-mirror tv-hundred-herb-gourd tv-lime-kiln-jacket tv-lone-cypress-banner tv-metal-wind-coat tv-polygala-needle tv-poria-gourd tv-pulse-needle tv-punt-pole tv-quay-lamp tv-ridge-jade-buckler tv-root-splitting-axe tv-salt-chest-lock tv-salt-crust-robe tv-salt-marsh-cape tv-weeping-willow-robe tv-well-field-seal tv-white-cloud-whisk tv-winter-quay-coat tvl-amethyst-rod tvl-apricot-rain-sword tvl-charcoal-sword tvl-cone-ash-ring tvl-eaves-listening-bell tvl-echo-hall-mirror tvl-founders-rain-chain",
    "tvl-gate-drumstick tvl-glass-flying-sword tvl-glass-thread-robe tvl-gold-sand-sword tvl-innkeeper-robe tvl-iron-rain-bell tvl-kinh-dien-mail tvl-market-night-bell tvl-miners-drum tvl-night-far-gone tvl-night-market-abacus tvl-night-rain-seal tvl-peach-lightning-sword tvl-snuffing-shears tvl-soul-vault-lamp tvl-storm-forge-hammer tvl-truce-jade tvl-tuong-phi-tan tvl-umbrella-bearer-sword tvl-vein-keeper-brand tvl-washers-leather tx-archive-key tx-archive-robe tx-bac-than-an tx-breaker-scale-coat tx-bridge-court-jade tx-bridge-court-robe tx-compact-inkstone tx-copyist-robe tx-copyist-seal tx-dao-quang-war-flag tx-dawn-charioteer tx-dawn-flag tx-envoy-jade-tally tx-envoy-robe tx-heavenly-weight tx-hidden-string-zither tx-iron-horse-banner tx-iron-horse-tally tx-level-of-the-seat tx-marshal-spear tx-miasma-root-charm tx-needle-fan tx-pha-quan-spear tx-plumb-line-sword tx-seven-star-flag tx-seventh-star-drum tx-square-and-compass tx-steward-armour",
    "tx-touchstone tx-waiting-stone va-bobtail-axe va-milestone-flag va-mist-lock-lantern vh-held-rest-beads vh-ravine-wind-robe vh-stringless-zither vh-tung-phong-cam vk-cloud-mother-mirror vk-empty-hall-bell vk-hundred-echo-seal vk-mica-reader-robe vk-rising-cloud-robe vk-thoi-censer vl-casters-apron vl-clear-bell vl-last-blue-lamp vl-root-line-banner vtd-breakwater-seal vtd-jetty-stone vtd-kim-sa-seal vtd-pearl-diver-robe vtd-sea-wall-shield vtd-unsleeping-lamp water-brimming-shield water-dew-needle water-dewdrop-ring water-drowned-anchor water-mirror-of-the-drowned-moon water-moon-well-pendant water-nine-fathom-seal water-owed-water-pendant water-returning-tide-ring water-slack-tide-ring water-spring-censer water-still-pool-gourd water-tide-bell water-undertow-mail wind-cloud-veil-robe wind-cloud-walker-mantle wind-four-winds-banner wind-gale-feather-fan wind-gale-step-ring wind-heron-fan wind-hollow-echo-ring wind-scatter-gale-pendant",
    "wind-slipstream-ring wind-slow-hour-needle wind-swallow-tail-pendant wind-windbreak-shield wood-bramble-needle wood-cycle-seal wood-grave-silk-robe wood-heartwood-bulwark wood-heartwood-hatchet wood-ironbark-cuirass wood-moss-ledger-robe wood-packmate-collar wood-sap-heart-pendant wood-slow-garden-ring wood-sprout-ring wood-thorn-seeding-ring wood-thousand-roots-banner wood-venom-drinker-pendant xl-bamboo-staff xl-guide-lamp xl-pass-pendant xl-road-mother-jade xl-salt-carrier-jacket xl-straw-cape yq-camellia-seed-pendant yq-cold-furnace yq-dusk-field-robe yq-evening-glow-furnace yq-last-light-gourd yq-purple-haze-gourd",
  ]
    .join(" ")
    .split(" "),
);

const INSECT_SET: ReadonlySet<string> = new Set([
  "bich_doc", "han_tam", "huyet_sat", "loi_cham", "thiet_khai", "thon_linh", "u_anh", "xich_diem",
]);

const BEAST_PORTRAIT_SET: ReadonlySet<string> = new Set([
  "bach_ho_vuong", "bich_lam_dieu", "family_cattle_turtle", "family_crane_raptor",
  "family_lynx_tiger", "family_sable_marten", "family_seal_aquatic", "family_spirit_bird",
  "family_spirit_steed", "family_wolf_hound", "han_suong_lang", "huyen_bang_quy",
  "loi_van_ky", "thanh_phong_bang", "thuong_hai_giao", "xich_diem_loan",
]);

const BUILDING_SET: ReadonlySet<string> = new Set([
  "alchemy_hall", "artifact_forge", "caravan_post", "formation_hall", "gathering_array",
  "granary", "hunting_lodge", "landing", "market_hall", "meditation_chamber",
  "mine_works", "qi_channel", "recruitment_hall", "road", "scripture_pavilion",
  "spirit_fields", "spirit_grove", "storehouse", "talisman_hall", "vein_dressing", "warding_wall",
]);

const TIE_SET: ReadonlySet<string> = new Set([
  "companion", "dao_lu", "debt", "disciple", "enmity", "feud", "friend",
  "ket_nghia", "kin", "master", "rival",
]);

const BANNER_SET: ReadonlySet<string> = new Set([
  "arc_blood_vendetta", "arc_fallen_sect_revival", "arc_forbidden_bond", "arc_hermit_inheritance",
  "arc_mentor_betrayal", "arc_prodigy_rivalry", "arc_relic_scramble", "arc_sect_schism",
  "arena_pine_ridge", "arena_sect_courtyard", "arena_tribulation_sky",
  "event_alchemy", "event_ambush", "event_hermitage", "event_market", "event_road",
  "event_ruin", "event_sect", "event_spirit_vein",
  "observer_chronicle_header", "observer_economy_header", "observer_war_header",
  "thien_dao_header", "tribulation_storm",
]);

const GREAT_PROJECT_MAX_STAGE: Readonly<Record<string, number>> = {
  dan_lo: 3, hai_de: 4, ho_thanh_dai_tran: 4, linh_dien: 3, linh_mach_cu: 3,
  tang_kinh_cac: 3, thien_the: 4, thuong_hoi_quan: 4, tinh_that: 2, tu_linh_dai_tran: 5,
};

const ELEM_BASE_SET: ReadonlySet<string> = new Set([
  "am", "bang", "hoa", "hon_don", "hu_khong", "huyet",
  "kim", "loi", "moc", "phong", "quang", "tho", "thuy",
]);

const ELEM_CB_SET: ReadonlySet<string> = new Set([
  "am", "bang", "hoa", "hon_don", "kim", "loi", "moc", "phong", "quang", "tho", "thuy",
]);

const VERIFIED_ART_POOL: readonly string[] = [
  "art_blade_sword_rain", "art_feed_the_fire", "art_black_frost_seal", "art_lotus_seal_ground",
  "art_earth_mooring_drop", "art_rolling_thunder", "art_ash_feather_gale", "art_shadow_erosion_cut",
  "art_binding_seal", "art_laid_ward", "art_answering_palm", "art_iron_fist",
  "art_bell_of_waking", "art_soul_ledger_chime", "art_north_star_writ",
].map((s) => `/assets/icons/arts/${s}.png`);

const VERIFIED_TECH_POOL: readonly string[] = [
  "tech_afterimage_sword_canon", "tech_fire_in_the_thread", "tech_clear_frost_breath",
  "tech_still_water_mirror_canon", "tech_bellows_and_hearth_breath", "tech_anvil_thunder_canon",
  "tech_gale_courier_scripture", "tech_armillary_array_canon", "tech_frost_pine_ward_canon",
  "tech_cloud_mother_seal", "tech_bowing_stars_canon", "tech_satchel_hall_healing_canon",
].map((s) => `/assets/icons/techniques/${s}.png`);

const ELEM_ALIAS: Readonly<Record<string, string>> = {
  metal: "kim", gold: "kim", kim: "kim", wood: "moc", moc: "moc", water: "thuy", thuy: "thuy",
  fire: "hoa", hoa: "hoa", earth: "tho", tho: "tho", ice: "bang", frost: "bang", bang: "bang",
  lightning: "loi", thunder: "loi", loi: "loi", wind: "phong", gale: "phong", phong: "phong",
  light: "quang", quang: "quang", dark: "am", shadow: "am", darkness: "am", am: "am",
  chaos: "hon_don", hon_don: "hon_don", void: "hu_khong", hu_khong: "hu_khong", blood: "huyet", huyet: "huyet",
};

function normalizeElementSlug(raw: string | null | undefined): string {
  const s = normSlug(raw);
  if (ELEM_ALIAS[s] !== undefined) return ELEM_ALIAS[s];
  if (ELEM_BASE_SET.has(s)) return s;
  for (const [k, v] of Object.entries(ELEM_ALIAS)) {
    if (s.includes(k)) return v;
  }
  return "kim";
}

function resolveCongPhapByElement(element: string | null | undefined): string {
  const el = normalizeElementSlug(element);
  if (el === "hoa") return "/assets/icons/items/cong_phap_hoa.png";
  if (el === "moc") return "/assets/icons/items/cong_phap_moc.png";
  if (el === "thuy" || el === "bang") return "/assets/icons/items/cong_phap_thuy.png";
  if (el === "tho") return "/assets/icons/items/cong_phap_tho.png";
  return "/assets/icons/items/cong_phap_kim.png";
}

const WORD_TRAN_RE = /(?:^|_)tran(?:$|_)/;
const WORD_ART_RE = /(?:^|_)art(?:s)?(?:$|_)/;
const WORD_DAN_RE = /(?:^|_)dan(?:$|_)/;
const WORD_HO_RE = /(?:^|_)ho(?:$|_)/;

/** Resolves a guaranteed-existing painted icon URL for any item, good, art, technique, or insect (`RC8A-P2-20`). */
export function resolveItemIcon(
  itemId: string | null | undefined,
  kind?: string | null,
  element?: string | null,
  rarity?: number | null,
): string {
  const namedRaw = normNamedSlug(itemId);
  if (namedRaw.length > 0) {
    if (NAMED_ITEM_ICON_SET.has(namedRaw)) {
      return `/assets/icons/items/named_${namedRaw}.png`;
    }
    const hyphenated = namedRaw.replace(/_/g, "-");
    if (NAMED_ITEM_ICON_SET.has(hyphenated)) {
      return `/assets/icons/items/named_${hyphenated}.png`;
    }
    const underscored = namedRaw.replace(/-/g, "_");
    if (NAMED_ITEM_ICON_SET.has(underscored)) {
      return `/assets/icons/items/named_${underscored}.png`;
    }
  }

  const idSlug = normSlug(itemId);
  const kindSlug = normSlug(kind);

  if (idSlug.length > 0) {
    if (ITEM_FILE_SET.has(idSlug)) return `/assets/icons/items/${idSlug}.png`;
    if (TRADE_GOOD_SET.has(idSlug)) return `/assets/icons/trade_goods/${idSlug}.png`;
    if (INSECT_SET.has(idSlug)) return `/assets/icons/insects/${idSlug}.png`;
    for (const pref of ["artifact", "pill", "herb", "material", "talisman", "treasure"]) {
      const candidate = `${pref}_${idSlug}`;
      if (ITEM_FILE_SET.has(candidate)) return `/assets/icons/items/${candidate}.png`;
    }
  }

  // Evaluate authoritative `kindSlug` first before falling back to `idSlug` substrings (`RC8A-P2-20`).
  const matchSlug = (slug: string): string | null => {
    if (slug.length === 0) return null;
    if (slug.includes("insect") || slug.includes("co_trung")) {
      const keys = [...INSECT_SET];
      return `/assets/icons/insects/${keys[stableAssetHash(idSlug || kindSlug) % keys.length] ?? "bich_doc"}.png`;
    }
    if (slug.includes("diagram") || slug.includes("formation") || WORD_TRAN_RE.test(slug)) {
      return "/assets/icons/items/diagram_manual.png";
    }
    if (slug.includes("cong_phap") || slug.includes("manual")) {
      return resolveCongPhapByElement(element);
    }
    if (slug.includes("technique") || slug.includes("tech")) {
      return VERIFIED_TECH_POOL[stableAssetHash(idSlug || element || "t") % VERIFIED_TECH_POOL.length] ?? VERIFIED_TECH_POOL[0]!;
    }
    if (WORD_ART_RE.test(slug) && !slug.includes("artifact")) {
      return VERIFIED_ART_POOL[stableAssetHash(idSlug || element || "a") % VERIFIED_ART_POOL.length] ?? VERIFIED_ART_POOL[0]!;
    }
    if (slug.includes("pill") || WORD_DAN_RE.test(slug)) {
      return (rarity ?? 0) >= 3
        ? "/assets/icons/items/pill_hoa_than_dan.png"
        : (rarity ?? 0) >= 1
          ? "/assets/icons/items/pill_truc_co_dan.png"
          : "/assets/icons/items/pill_tu_khi_dan.png";
    }
    if (slug.includes("talisman") || slug.includes("phu_bao") || slug.includes("phu_luc")) {
      if (slug.includes("phu_bao")) return "/assets/icons/items/talisman_phu_bao.png";
      if (slug.includes("an_than")) return "/assets/icons/items/talisman_an_than.png";
      if (slug.includes("suc_dia")) return "/assets/icons/items/talisman_suc_dia.png";
      return "/assets/icons/items/talisman_pha_canh.png";
    }
    if (slug.includes("herb") || slug.includes("thao") || slug.includes("sam") || slug.includes("lien")) {
      return "/assets/icons/items/herb_ngung_khi_thao.png";
    }
    if (slug.includes("treasure") || slug.includes("bao_vat") || slug.includes("relic")) {
      return "/assets/icons/items/treasure_dao_an.png";
    }
    if (slug.includes("material") || slug.includes("ore") || slug.includes("thiet") || slug.includes("thach")) {
      return "/assets/icons/items/material_tinh_thiet.png";
    }
    if (slug.includes("beast") || slug.includes("yeu_")) return "/assets/icons/trade_goods/class_beast1.png";
    return null;
  };

  const isArtifactLike =
    kindSlug.includes("artifact") ||
    kindSlug.includes("weapon") ||
    kindSlug.includes("armor") ||
    kindSlug.includes("robe") ||
    kindSlug.includes("accessory") ||
    kindSlug.includes("storage");
  const fromKind = matchSlug(kindSlug);
  if (fromKind !== null) return fromKind;
  if (!isArtifactLike) {
    const fromId = matchSlug(idSlug);
    if (fromId !== null) return fromId;
  }

  const hay = `${kindSlug} ${idSlug}`;
  if (!isArtifactLike && hay.includes("phu") && !hay.includes("axe")) {
    if (hay.includes("an_than")) return "/assets/icons/items/talisman_an_than.png";
    if (hay.includes("suc_dia")) return "/assets/icons/items/talisman_suc_dia.png";
    return "/assets/icons/items/talisman_pha_canh.png";
  }
  if (hay.includes("huong_lo") || hay.includes("censer") || hay.includes("burner") || hay.includes("furnace") || hay.includes("cauldron")) {
    return "/assets/icons/items/artifact_huong_lo.png";
  }
  if (hay.includes("ho_lo") || hay.includes("gourd")) return "/assets/icons/items/artifact_ho_lo.png";
  if (hay.includes("ban_tinh") || hay.includes("abacus")) return "/assets/icons/items/artifact_ban_tinh.png";
  if (hay.includes("but_long") || hay.includes("brush") || /(?:^|[\s_])but(?:$|[\s_])/.test(hay)) return "/assets/icons/items/artifact_but_long.png";
  if (hay.includes("keo_cat") || hay.includes("shears")) return "/assets/icons/items/artifact_keo_cat.png";
  if (hay.includes("lac_thiet")) return "/assets/icons/items/artifact_lac_thiet.png";
  if (hay.includes("sao_do")) return "/assets/icons/items/artifact_sao_do.png";
  if (hay.includes("chuong_rong")) return "/assets/icons/items/artifact_chuong_rong.png";
  if (hay.includes("thuan") || hay.includes("shield")) return "/assets/icons/items/artifact_thuan.png";
  if (hay.includes("hairpin") || /(?:^|[\s_])(?:cham|tram)(?:$|[\s_])/.test(hay)) return "/assets/icons/items/artifact_cham.png";
  if (hay.includes("kinh") || hay.includes("mirror")) return "/assets/icons/items/artifact_kinh.png";
  if (/(?:^|[\s_])cam(?:$|[\s_])/.test(hay) || hay.includes("zither")) return "/assets/icons/items/artifact_cam.png";
  if (hay.includes("bua") || hay.includes("hammer")) return "/assets/icons/items/artifact_bua_ren.png";
  if (hay.includes("truong") || hay.includes("staff")) return "/assets/icons/items/artifact_loi_truong.png";
  if (hay.includes("axe") || (isArtifactLike && /(?:^|_)phu(?:$|_)/.test(idSlug))) return "/assets/icons/items/artifact_phu.png";
  if (hay.includes("spear") || hay.includes("lance") || hay.includes("thuong")) return "/assets/icons/items/artifact_thuong.png";
  if (hay.includes("bow") || /(?:^|[\s_])cung(?:$|[\s_])/.test(hay)) return "/assets/icons/items/artifact_cung.png";
  if (hay.includes("phi_kiem") || hay.includes("sword") || /(?:^|[\s_])kiem(?:$|[\s_])/.test(hay)) return "/assets/icons/items/artifact_phi_kiem.png";
  if (hay.includes("phien")) return "/assets/icons/items/artifact_phien.png";
  if (hay.includes("quat")) return "/assets/icons/items/artifact_quat_so.png";
  if (hay.includes("giap")) return "/assets/icons/items/artifact_giap.png";
  if (hay.includes("dao_bao")) return "/assets/icons/items/artifact_dao_bao.png";
  if (hay.includes("ring") || hay.includes("nhan") || hay.includes("storage") || /(?:^|[\s_])gioi(?:$|[\s_])/.test(hay)) {
    return "/assets/icons/items/artifact_nhan.png";
  }
  if (hay.includes("jade") || hay.includes("ngoc") || hay.includes("boi")) return "/assets/icons/items/artifact_ngoc_boi.png";
  if (hay.includes("bell") || hay.includes("chuong")) return "/assets/icons/items/artifact_chuong.png";
  if (hay.includes("flute") || hay.includes("tieu")) return "/assets/icons/items/artifact_tien_tieu.png";
  if (hay.includes("fan")) return "/assets/icons/items/artifact_quat_so.png";
  if (hay.includes("lantern") || hay.includes("lamp") || /(?:^|[\s_])dang(?:$|[\s_])/.test(hay)) return "/assets/icons/items/artifact_dang.png";
  if (hay.includes("anchor") || hay.includes("halberd") || /(?:^|[\s_])mao(?:$|[\s_])/.test(hay)) return "/assets/icons/items/artifact_mao.png";
  if (hay.includes("cudgel") || /(?:^|[\s_])con(?:$|[\s_])/.test(hay)) return "/assets/icons/items/artifact_con.png";
  if (hay.includes("flag") || hay.includes("banner") || /(?:^|[\s_])ky(?:$|[\s_])/.test(hay)) return "/assets/icons/items/artifact_ky.png";
  if (hay.includes("drum") || /(?:^|[\s_])co(?:$|[\s_])/.test(hay)) return "/assets/icons/items/artifact_co.png";
  if (hay.includes("robe") || hay.includes("armor") || /(?:^|[\s_])bao(?:$|[\s_])/.test(hay)) {
    return "/assets/icons/items/artifact_dao_bao.png";
  }
  if (hay.includes("seal") || /(?:^|[\s_])an(?:$|[\s_])/.test(hay)) return "/assets/icons/items/artifact_an.png";
  return "/assets/icons/items/artifact_phi_kiem.png";
}

/** Deterministic verified `/assets/art/places/1..1494.webp` resolver for any place/kind/terrain. */
export function resolvePlaceArt(
  placeId: string | null | undefined,
  kind?: string | null,
  terrain?: string | null,
): string {
  const raw = (placeId ?? "").trim();
  const numMatch = /(\d+)/.exec(raw);
  if (numMatch !== null) {
    const n = Number.parseInt(numMatch[1] ?? "1", 10);
    if (Number.isFinite(n) && n >= 1) {
      const idx = ((n - 1) % PLACE_ART_COUNT) + 1;
      return `/assets/art/places/${idx}.webp`;
    }
  }
  const h = stableAssetHash(`${raw}|${kind ?? ""}|${terrain ?? ""}`);
  return `/assets/art/places/${(h % PLACE_ART_COUNT) + 1}.webp`;
}

/** Resolves a verified `/assets/art/ui_banners/*.png` banner URL with safe fallback. */
export function resolveBannerArt(bannerId: string | null | undefined): string {
  const s = normSlug(bannerId);
  if (BANNER_SET.has(s)) return `/assets/art/ui_banners/${s}.png`;
  if (s.includes("tribulation") || s.includes("storm") || s.includes("kiep")) {
    return "/assets/art/ui_banners/tribulation_storm.png";
  }
  if (s.includes("market") || s.includes("trade") || s.includes("economy")) {
    return "/assets/art/ui_banners/event_market.png";
  }
  if (s.includes("war") || s.includes("battle") || s.includes("ambush")) {
    return "/assets/art/ui_banners/observer_war_header.png";
  }
  if (s.includes("chronicle") || s.includes("legend") || s.includes("history")) {
    return "/assets/art/ui_banners/observer_chronicle_header.png";
  }
  if (s.includes("sect")) return "/assets/art/ui_banners/event_sect.png";
  if (s.includes("alchemy") || s.includes("pill") || s.includes("refine")) {
    return "/assets/art/ui_banners/event_alchemy.png";
  }
  if (s.includes("ruin")) return "/assets/art/ui_banners/event_ruin.png";
  if (s.includes("hermit")) return "/assets/art/ui_banners/event_hermitage.png";
  if (s.includes("vein") || s.includes("qi")) return "/assets/art/ui_banners/event_spirit_vein.png";
  if (s.includes("event") || s.includes("road")) return "/assets/art/ui_banners/event_road.png";
  return "/assets/art/ui_banners/thien_dao_header.png";
}

/** Resolves an element symbol PNG, switching to `elem_*_cb.png` when colourblind mode is enabled. */
export function resolveElementIcon(
  element: string | null | undefined,
  colorblind = false,
): string {
  const el = normalizeElementSlug(element);
  if (colorblind && ELEM_CB_SET.has(el)) {
    return `/assets/icons/symbols/elem_${el}_cb.png`;
  }
  if (ELEM_BASE_SET.has(el)) {
    return `/assets/icons/symbols/elem_${el}.png`;
  }
  return colorblind
    ? "/assets/icons/symbols/elem_kim_cb.png"
    : "/assets/icons/symbols/elem_kim.png";
}

/**
 * Returns true when `colorblind` is enabled for an element lacking a dedicated `*_cb.png`
 * asset (`hu_khong`, `huyet`), so callers can apply a high-contrast ring distinction (`W21-03-06`).
 */
export function isElementColorblindFallback(
  element: string | null | undefined,
  colorblind: boolean,
): boolean {
  if (!colorblind) return false;
  const el = normalizeElementSlug(element);
  return ELEM_BASE_SET.has(el) && !ELEM_CB_SET.has(el);
}

/** Resolves a verified portrait URL via `portraits.json` manifest (or safe realm fallback icon). */
export function resolvePortraitUrl(
  person: CharacterPortraitInput,
  manifest: PortraitManifest | null = getCachedPortraitManifest(),
): string {
  const resolved = resolveCharacterPortraitUrl(person, manifest);
  if (resolved !== null) return resolved;
  return "/assets/icons/ui/win_character.png";
}

/** Resolves a verified `/assets/portraits/beasts/*.webp` portrait URL (`RC8A-P2-20`). */
export function resolveBeastIcon(beastId: string | null | undefined): string {
  const s = normSlug(beastId);
  if (BEAST_PORTRAIT_SET.has(s)) return `/assets/portraits/beasts/${s}.webp`;
  if (s.includes("steed") || s.includes("horse") || /(?:^|_)ky(?:$|_)/.test(s)) return "/assets/portraits/beasts/family_spirit_steed.webp";
  if (s.includes("wolf") || s.includes("lang") || s.includes("hound")) return "/assets/portraits/beasts/family_wolf_hound.webp";
  if (s.includes("tiger") || WORD_HO_RE.test(s) || s.includes("lynx")) return "/assets/portraits/beasts/family_lynx_tiger.webp";
  if (s.includes("turtle") || s.includes("quy") || s.includes("cattle")) return "/assets/portraits/beasts/family_cattle_turtle.webp";
  if (s.includes("crane") || s.includes("raptor") || s.includes("bang")) return "/assets/portraits/beasts/family_crane_raptor.webp";
  if (s.includes("bird") || s.includes("dieu") || s.includes("loan")) return "/assets/portraits/beasts/family_spirit_bird.webp";
  if (s.includes("sable") || s.includes("marten") || s.includes("weasel") || s.includes("ferret") || s.includes("chon")) return "/assets/portraits/beasts/family_sable_marten.webp";
  if (s.includes("seal") || s.includes("giao") || s.includes("aqua")) return "/assets/portraits/beasts/family_seal_aquatic.webp";
  return "/assets/portraits/beasts/family_spirit_bird.webp";
}

/** Resolves a verified `/assets/icons/buildings/*.png` icon URL (stripping `#idx` instance suffixes, `RC15-8A-P3-01`). */
export function resolveBuildingIcon(buildingId: string | null | undefined): string {
  const s = normSlug((buildingId ?? "").replace(/#\d+$/, ""));
  if (BUILDING_SET.has(s)) return `/assets/icons/buildings/${s}.png`;
  if (s.includes("alchemy") || s.includes("dan")) return "/assets/icons/buildings/alchemy_hall.png";
  if (s.includes("forge") || s.includes("refine")) return "/assets/icons/buildings/artifact_forge.png";
  if (s.includes("formation") || s.includes("array")) return "/assets/icons/buildings/formation_hall.png";
  if (s.includes("market") || s.includes("shop")) return "/assets/icons/buildings/market_hall.png";
  if (s.includes("talisman")) return "/assets/icons/buildings/talisman_hall.png";
  if (s.includes("mine") || s.includes("ore")) return "/assets/icons/buildings/mine_works.png";
  if (s.includes("field") || s.includes("farm") || s.includes("herb")) return "/assets/icons/buildings/spirit_fields.png";
  if (s.includes("meditat") || s.includes("cultivat")) return "/assets/icons/buildings/meditation_chamber.png";
  if (s.includes("wall") || s.includes("ward")) return "/assets/icons/buildings/warding_wall.png";
  return "/assets/icons/buildings/scripture_pavilion.png";
}

/** Resolves a verified `/assets/icons/ties/*.png` relationship icon URL. */
export function resolveTieIcon(relation: string | null | undefined): string {
  const s = normSlug(relation);
  if (TIE_SET.has(s)) return `/assets/icons/ties/${s}.png`;
  if (s.includes("dao_lu") || s.includes("spouse") || s.includes("partner")) return "/assets/icons/ties/dao_lu.png";
  if (s.includes("sworn") || s.includes("ket_nghia") || s.includes("sibling")) return "/assets/icons/ties/ket_nghia.png";
  if (s.includes("master") || s.includes("mentor")) return "/assets/icons/ties/master.png";
  if (s.includes("disciple") || s.includes("student")) return "/assets/icons/ties/disciple.png";
  if (s.includes("feud") || s.includes("vendetta")) return "/assets/icons/ties/feud.png";
  if (s.includes("enmity") || s.includes("enemy")) return "/assets/icons/ties/enmity.png";
  if (s.includes("rival")) return "/assets/icons/ties/rival.png";
  if (s.includes("debt")) return "/assets/icons/ties/debt.png";
  if (s.includes("kin") || s.includes("family")) return "/assets/icons/ties/kin.png";
  if (s.includes("companion")) return "/assets/icons/ties/companion.png";
  return "/assets/icons/ties/friend.png";
}

/** Resolves a verified `/assets/illustrations/great_projects/*.png` stage illustration URL. */
export function resolveGreatProjectArt(
  projectId: string | null | undefined,
  stage?: number | null,
): string {
  const raw = normSlug(projectId).replace(/^gp_/, "");
  const key = GREAT_PROJECT_MAX_STAGE[raw] !== undefined ? raw : "tu_linh_dai_tran";
  const maxStage = GREAT_PROJECT_MAX_STAGE[key] ?? 0;
  if (stage !== null && stage !== undefined && Number.isFinite(stage)) {
    const clamped = Math.max(0, Math.min(maxStage, Math.trunc(stage)));
    return `/assets/illustrations/great_projects/${key}_s${clamped}.png`;
  }
  return `/assets/illustrations/great_projects/${key}.png`;
}

/** Reads whether colourblind mode is currently active on the document root. */
export function isDocumentColorblind(): boolean {
  if (typeof document === "undefined") return false;
  return (
    document.documentElement.getAttribute("data-colorblind") === "true" ||
    document.querySelector('[data-colorblind="true"]') !== null
  );
}

const colorblindListeners = new Set<() => void>();
let colorblindObserver: MutationObserver | null = null;

function subscribeDocumentColorblind(listener: () => void): () => void {
  colorblindListeners.add(listener);
  if (
    colorblindObserver === null &&
    typeof document !== "undefined" &&
    typeof MutationObserver !== "undefined"
  ) {
    colorblindObserver = new MutationObserver(() => {
      for (const fn of colorblindListeners) {
        fn();
      }
    });
    colorblindObserver.observe(document.documentElement, {
      attributes: true,
      subtree: true,
      attributeFilter: ["data-colorblind"],
    });
  }
  return () => {
    colorblindListeners.delete(listener);
    if (colorblindListeners.size === 0 && colorblindObserver !== null) {
      colorblindObserver.disconnect();
      colorblindObserver = null;
    }
  };
}

/** Reactive hook tracking `data-colorblind` mutations live across overlays and item cards (`RC608-P2-15`). */
export function useDocumentColorblind(): boolean {
  return useSyncExternalStore(
    subscribeDocumentColorblind,
    isDocumentColorblind,
    () => false,
  );
}
