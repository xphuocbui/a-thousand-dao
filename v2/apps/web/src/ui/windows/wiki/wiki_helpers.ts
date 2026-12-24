/**
 * Verified v1 Wiki category tabs, real painted entry icon resolver across all 12+
 * icon directories (`arts/`, `dao_do/`, `insects/`, `techniques/`, `trade_goods/`,
 * `items/`, `buildings/`, `wards/`, `traits/`, `ties/`, `symbols/`, `hud/`, `ui/`),
 * and slug-to-tab classification (`07_wiki.png` parity).
 *
 * Strictly zero raw `#hex` literals — references CSS custom properties from `rosewood.css`.
 */

import type { CSSProperties } from "react";
import type { WikiEntryDto } from "@ttd/bridge-types";
import {
  isDocumentColorblind,
  resolveElementIcon,
  resolveItemIcon,
  stableAssetHash,
} from "../../components/asset_resolvers.js";

export type WikiTabId =
  | "terms"
  | "traits"
  | "realms"
  | "elements"
  | "ties"
  | "artifacts"
  | "formations"
  | "guides";

export interface WikiTabSpec {
  readonly id: WikiTabId;
  readonly en: string;
  readonly vi: string;
  readonly icon: string;
}

/** The exact 8 v1 Wiki category tabs with verified real painted icons. */
export const WIKI_TABS: readonly WikiTabSpec[] = [
  { id: "terms", en: "Terms", vi: "Thuật ngữ", icon: "/assets/icons/ui/win_wiki.png" },
  { id: "traits", en: "Traits", vi: "Đặc tính", icon: "/assets/icons/traits/calm.png" },
  { id: "realms", en: "Realms", vi: "Cảnh giới", icon: "/assets/icons/symbols/realm_truc_co.png" },
  { id: "elements", en: "Elements", vi: "Ngũ hành", icon: "/assets/icons/symbols/elem_hoa.png" },
  { id: "ties", en: "Ties", vi: "Nhân duyên", icon: "/assets/icons/ui/win_relationships.png" },
  { id: "artifacts", en: "Artifacts", vi: "Pháp bảo", icon: "/assets/icons/items/artifact_phi_kiem.png" },
  { id: "formations", en: "Formations", vi: "Trận pháp", icon: "/assets/icons/items/diagram_manual.png" },
  { id: "guides", en: "Guides", vi: "Hướng dẫn", icon: "/assets/icons/buildings/scripture_pavilion.png" },
];

const TERM_ICON_BY_SLUG: Readonly<Record<string, string>> = {
  linh_thach: "/assets/icons/hud/res_linh_thach.png",
  spirit_stones: "/assets/icons/hud/res_linh_thach.png",
  linh_khi: "/assets/icons/buildings/qi_channel.png",
  spiritual_qi: "/assets/icons/buildings/qi_channel.png",
  tu_vi: "/assets/icons/hud/res_cultivation.png",
  tho_nguyen: "/assets/icons/hud/res_lifespan.png",
  dot_pha: "/assets/icons/items/pill_truc_co_dan.png",
  binh_canh: "/assets/icons/ui/badge_lock_brass.png",
  dong_phu: "/assets/icons/ui/win_abode.png",
  mua: "/assets/icons/hud/season_spring.png",
  combat_belt_pills: "/assets/icons/items/pill_tu_khi_dan.png",
  tay_mach: "/assets/icons/items/pill_tay_tuy_dan.png",
  linh_dien: "/assets/icons/buildings/spirit_fields.png",
  closed_door_stepper: "/assets/icons/buildings/meditation_chamber.png",
  cultivator_aging: "/assets/icons/hud/res_lifespan.png",
  dao_do: "/assets/icons/dao_do/_src/start_hon_don.webp",
  the_way: "/assets/icons/dao_do/_src/idea_five_phases_cycle.webp",
  thien_thu: "/assets/icons/ui/win_codex.png",
  van_dinh_bang: "/assets/icons/ui/win_rankings.png",
  tooltip_pinning: "/assets/icons/ui/win_wiki.png",
  thien_nguyen: "/assets/icons/ui/win_provinces.png",
  thien_nguyen_calendar: "/assets/icons/hud/season_autumn.png",
  bac_than_uoc: "/assets/icons/ui/sect_founded.png",
  sect: "/assets/icons/ui/win_sect.png",
};

const REALM_ICON_BY_SLUG: readonly [string, string][] = [
  ["luyen_khi", "/assets/icons/symbols/realm_luyen_khi.png"],
  ["qi_refining", "/assets/icons/symbols/realm_luyen_khi.png"],
  ["truc_co", "/assets/icons/symbols/realm_truc_co.png"],
  ["foundation", "/assets/icons/symbols/realm_truc_co.png"],
  ["ket_dan", "/assets/icons/symbols/realm_ket_dan.png"],
  ["golden_core", "/assets/icons/symbols/realm_ket_dan.png"],
  ["nguyen_anh", "/assets/icons/symbols/realm_nguyen_anh.png"],
  ["nascent", "/assets/icons/symbols/realm_nguyen_anh.png"],
  ["hoa_than", "/assets/icons/symbols/realm_hoa_than.png"],
  ["spirit_severing", "/assets/icons/symbols/realm_hoa_than.png"],
];

/** Verified icons across `arts/`, `techniques/`, `dao_do/_src/`, `wards/`, `buildings/`. */
const FORMATION_ICONS: readonly string[] = [
  "/assets/icons/items/diagram_manual.png",
  "/assets/icons/buildings/formation_hall.png",
  "/assets/icons/buildings/gathering_array.png",
  "/assets/icons/buildings/warding_wall.png",
  "/assets/icons/wards/ward_golden_bell.png",
  "/assets/icons/wards/ward_black_tortoise_shell.png",
  "/assets/icons/wards/ward_soul_guarding_lamp.png",
  "/assets/icons/wards/ward_fire_shunning_veil.png",
  "/assets/icons/wards/ward_still_lake_aura.png",
  "/assets/icons/wards/ward_thousand_layer_cloud.png",
  "/assets/icons/arts/art_lotus_seal_ground.png",
  "/assets/icons/arts/art_binding_seal.png",
  "/assets/icons/arts/art_north_star_writ.png",
  "/assets/icons/techniques/tech_armillary_array_canon.png",
  "/assets/icons/dao_do/_src/effect_before_heaven.webp",
  "/assets/icons/dao_do/_src/idea_five_phases_cycle.webp",
];

/** Verified combat art icon pool from `assets/icons/arts/`. */
const ART_ICON_POOL: readonly string[] = [
  "/assets/icons/arts/art_blade_sword_rain.png",
  "/assets/icons/arts/art_blade_mirror_trace_cut.png",
  "/assets/icons/arts/art_feed_the_fire.png",
  "/assets/icons/arts/art_bind_the_flame.png",
  "/assets/icons/arts/art_black_frost_seal.png",
  "/assets/icons/arts/art_lotus_seal_ground.png",
  "/assets/icons/arts/art_earth_mooring_drop.png",
  "/assets/icons/arts/art_rolling_thunder.png",
  "/assets/icons/arts/art_ash_feather_gale.png",
  "/assets/icons/arts/art_shadow_erosion_cut.png",
  "/assets/icons/arts/art_binding_seal.png",
  "/assets/icons/arts/art_laid_ward.png",
  "/assets/icons/arts/art_answering_palm.png",
  "/assets/icons/arts/art_iron_fist.png",
  "/assets/icons/arts/art_bell_of_waking.png",
  "/assets/icons/arts/art_soul_ledger_chime.png",
  "/assets/icons/arts/art_north_star_writ.png",
  "/assets/icons/arts/art_ice_moon_stills_tide.png",
  "/assets/icons/arts/art_red_sun_descends.png",
  "/assets/icons/arts/art_heartwood_spear.png",
];

/** Verified technique icon pool from `assets/icons/techniques/`. */
const TECHNIQUE_ICON_POOL: readonly string[] = [
  "/assets/icons/techniques/tech_afterimage_sword_canon.png",
  "/assets/icons/techniques/tech_asking_blade_canon.png",
  "/assets/icons/techniques/tech_fire_in_the_thread.png",
  "/assets/icons/techniques/tech_black_ice_method.png",
  "/assets/icons/techniques/tech_clear_frost_breath.png",
  "/assets/icons/techniques/tech_still_water_mirror_canon.png",
  "/assets/icons/techniques/tech_bellows_and_hearth_breath.png",
  "/assets/icons/techniques/tech_anvil_thunder_canon.png",
  "/assets/icons/techniques/tech_gale_courier_scripture.png",
  "/assets/icons/techniques/tech_cloud_mother_seal.png",
  "/assets/icons/techniques/tech_frost_pine_ward_canon.png",
  "/assets/icons/techniques/tech_armillary_array_canon.png",
  "/assets/icons/techniques/tech_bowing_stars_canon.png",
  "/assets/icons/techniques/tech_moon_holding_scripture.png",
  "/assets/icons/techniques/tech_satchel_hall_healing_canon.png",
  "/assets/icons/techniques/tech_lantern_ward_art.png",
];

/** Verified Dao Do medallion source icon pool from `assets/icons/dao_do/_src/`. */
const DAO_DO_SRC_POOL: readonly string[] = [
  "/assets/icons/dao_do/_src/start_hon_don.webp",
  "/assets/icons/dao_do/_src/effect_before_heaven.webp",
  "/assets/icons/dao_do/_src/idea_five_phases_cycle.webp",
  "/assets/icons/dao_do/_src/keystone_hidden_moon.webp",
  "/assets/icons/dao_do/_src/keystone_rising_tide.webp",
  "/assets/icons/dao_do/_src/cap_cap_1.webp",
  "/assets/icons/dao_do/_src/idea_sword_intent.webp",
  "/assets/icons/dao_do/_src/effect_wildfire.webp",
  "/assets/icons/dao_do/_src/idea_water_trigram.webp",
  "/assets/icons/dao_do/_src/keystone_petrified_heartwood.webp",
  "/assets/icons/dao_do/_src/idea_earth_veins.webp",
  "/assets/icons/dao_do/_src/idea_five_metals.webp",
  "/assets/icons/dao_do/_src/effect_first_thunder.webp",
  "/assets/icons/dao_do/_src/note_clear_ice.webp",
  "/assets/icons/dao_do/_src/idea_riding_the_wind.webp",
  "/assets/icons/dao_do/_src/idea_yin_and_yang.webp",
  "/assets/icons/dao_do/_src/note_fortune_charm.webp",
];

/** Exact verified set of `assets/icons/insects/*.png`. */
const INSECT_ICON_POOL: readonly string[] = [
  "/assets/icons/insects/bich_doc.png",
  "/assets/icons/insects/han_tam.png",
  "/assets/icons/insects/huyet_sat.png",
  "/assets/icons/insects/loi_cham.png",
  "/assets/icons/insects/thiet_khai.png",
  "/assets/icons/insects/thon_linh.png",
  "/assets/icons/insects/u_anh.png",
  "/assets/icons/insects/xich_diem.png",
];

/** Verified representative icons from `assets/icons/trade_goods/`. */
const TRADE_GOOD_ICON_POOL: readonly string[] = [
  "/assets/icons/trade_goods/class_herb1.png",
  "/assets/icons/trade_goods/class_ore1.png",
  "/assets/icons/trade_goods/class_beast1.png",
  "/assets/icons/trade_goods/class_special1.png",
  "/assets/icons/trade_goods/ngung_khi_thao.png",
  "/assets/icons/trade_goods/linh_thach_khoang.png",
  "/assets/icons/trade_goods/han_ngoc.png",
  "/assets/icons/trade_goods/yeu_dan.png",
];

const TERM_FALLBACK_POOL: readonly string[] = [
  "/assets/icons/hud/res_linh_thach.png",
  "/assets/icons/buildings/qi_channel.png",
  "/assets/icons/ui/win_abode.png",
  "/assets/icons/hud/res_cultivation.png",
  "/assets/icons/items/pill_truc_co_dan.png",
  "/assets/icons/ui/badge_lock_brass.png",
  "/assets/icons/symbols/realm_truc_co.png",
  "/assets/icons/symbols/realm_luyen_khi.png",
  "/assets/icons/hud/res_lifespan.png",
  "/assets/icons/hud/season_spring.png",
  "/assets/icons/dao_do/_src/note_fortune_charm.webp",
  "/assets/icons/trade_goods/class_special1.png",
];

/** Classifies a live `WikiEntryDto` into one of the 8 exact v1 chapter tabs. */
export function classifyWikiEntry(entry: WikiEntryDto): WikiTabId {
  const cat = entry.category.toLowerCase();
  const hay = `${entry.slug} ${entry.title} ${entry.body_markup}`.toLowerCase();

  if (cat === "trait") return "traits";
  if (cat === "realm") return "realms";

  if (
    hay.includes("formation") || hay.includes("trận") || hay.includes("ward") ||
    hay.includes("diagram") || hay.includes("array") || hay.includes("seal")
  ) {
    return "formations";
  }
  if (
    hay.includes("dao_lu") || hay.includes("master") || hay.includes("disciple") ||
    hay.includes("rival") || hay.includes("feud") || hay.includes("bond") ||
    hay.includes("tie") || hay.includes("duel") || hay.includes("nhân duyên")
  ) {
    return "ties";
  }
  if (
    hay.includes("kim") || hay.includes("mộc") || hay.includes("thủy") ||
    hay.includes("hỏa") || hay.includes("thổ") || hay.includes("metal") ||
    hay.includes("fire") || hay.includes("water") || hay.includes("earth") ||
    hay.includes("wood") || hay.includes("element")
  ) {
    return "elements";
  }
  if (
    hay.includes("artifact") || hay.includes("pháp bảo") || hay.includes("sword") ||
    hay.includes("kiếm") || hay.includes("pill") || hay.includes("đan") ||
    hay.includes("talisman") || hay.includes("phù") || hay.includes("robe") ||
    hay.includes("herb") || hay.includes("trade") || hay.includes("linh thảo") ||
    hay.includes("insect") || hay.includes("cổ trùng")
  ) {
    return "artifacts";
  }
  if (cat === "art" || cat === "technique" || cat === "effect") return "guides";
  return "terms";
}

/** Resolves a guaranteed-existing painted v1 icon URL across all 12+ icon directories (zero 404s). */
export function resolveWikiEntryIcon(
  entry: WikiEntryDto,
  tabId: WikiTabId,
  colorblind = isDocumentColorblind(),
): string {
  const leaf = entry.slug.includes("/") ? (entry.slug.split("/").pop() ?? entry.slug) : entry.slug;
  const leafLow = leaf.toLowerCase();
  const cat = entry.category.toLowerCase();
  const hay = `${leafLow} ${entry.title.toLowerCase()} ${cat}`;
  const h = stableAssetHash(entry.slug);

  const direct = TERM_ICON_BY_SLUG[leafLow];
  if (direct !== undefined) return direct;

  // Dedicated coverage for all 5 previously missing icon directories:
  if (cat === "art" || hay.startsWith("art_") || hay.includes("combat art") || hay.includes("pháp thuật")) {
    return ART_ICON_POOL[h % ART_ICON_POOL.length] ?? ART_ICON_POOL[0]!;
  }
  if (cat === "technique" || hay.startsWith("tech_") || hay.includes("công pháp") || hay.includes("manual")) {
    return TECHNIQUE_ICON_POOL[h % TECHNIQUE_ICON_POOL.length] ?? TECHNIQUE_ICON_POOL[0]!;
  }
  if (hay.includes("insect") || hay.includes("co_trung") || hay.includes("cổ trùng") || hay.includes("swarm")) {
    return INSECT_ICON_POOL[h % INSECT_ICON_POOL.length] ?? INSECT_ICON_POOL[0]!;
  }
  if (hay.includes("dao_do") || hay.includes("đạo đồ") || hay.includes("keystone") || hay.includes("the_way")) {
    if (hay.includes("moon") || hay.includes("nguyệt")) return "/assets/icons/dao_do/_src/keystone_hidden_moon.webp";
    if (hay.includes("tide") || hay.includes("triều")) return "/assets/icons/dao_do/_src/keystone_rising_tide.webp";
    if (hay.includes("bat_quai") || hay.includes("heaven")) return "/assets/icons/dao_do/_src/effect_before_heaven.webp";
    if (hay.includes("ngu_hanh") || hay.includes("five_phase")) return "/assets/icons/dao_do/_src/idea_five_phases_cycle.webp";
    return DAO_DO_SRC_POOL[h % DAO_DO_SRC_POOL.length] ?? DAO_DO_SRC_POOL[0]!;
  }
  if (hay.includes("trade") || hay.includes("good") || hay.includes("commodity") || hay.includes("market") || hay.includes("thảo dược")) {
    return TRADE_GOOD_ICON_POOL[h % TRADE_GOOD_ICON_POOL.length] ?? TRADE_GOOD_ICON_POOL[0]!;
  }

  if (tabId === "realms") {
    const hit = REALM_ICON_BY_SLUG.find(([k]) => hay.includes(k));
    return hit !== undefined ? hit[1] : "/assets/icons/symbols/realm_truc_co.png";
  }
  if (tabId === "elements") {
    if (hay.includes("băng") || hay.includes("ice") || hay.includes("frost")) return resolveElementIcon("bang", colorblind);
    if (hay.includes("lôi") || hay.includes("thunder") || hay.includes("lightning")) return resolveElementIcon("loi", colorblind);
    if (hay.includes("phong") || hay.includes("wind")) return resolveElementIcon("phong", colorblind);
    if (hay.includes("quang") || hay.includes("light")) return resolveElementIcon("quang", colorblind);
    if (hay.includes("ám") || hay.includes("dark") || hay.includes("shadow")) return resolveElementIcon("am", colorblind);
    if (hay.includes("hỗn") || hay.includes("chaos")) return resolveElementIcon("hon_don", colorblind);
    if (hay.includes("mộc") || hay.includes("moc") || hay.includes("wood")) return resolveElementIcon("moc", colorblind);
    if (hay.includes("hỏa") || hay.includes("hoa") || hay.includes("fire")) return resolveElementIcon("hoa", colorblind);
    if (hay.includes("thổ") || hay.includes("tho") || hay.includes("earth")) return resolveElementIcon("tho", colorblind);
    if (hay.includes("thủy") || hay.includes("thuy") || hay.includes("water")) return resolveElementIcon("thuy", colorblind);
    return resolveElementIcon("kim", colorblind);
  }
  if (tabId === "traits") {
    const pool = [
      "/assets/icons/traits/calm.png",
      "/assets/icons/traits/quick_minded.png",
      "/assets/icons/traits/alchemist.png",
      "/assets/icons/traits/sect_raised.png",
      "/assets/icons/traits/formation_master.png",
      "/assets/icons/traits/brave.png",
      "/assets/icons/traits/cautious.png",
      "/assets/icons/traits/content.png",
    ];
    return pool[h % pool.length] ?? "/assets/icons/traits/calm.png";
  }
  if (tabId === "ties") {
    if (hay.includes("feud")) return "/assets/icons/ties/feud.png";
    if (hay.includes("rival")) return "/assets/icons/ties/rival.png";
    if (hay.includes("master")) return "/assets/icons/ties/master.png";
    if (hay.includes("disciple")) return "/assets/icons/ties/disciple.png";
    if (hay.includes("dao_lu")) return "/assets/icons/ties/dao_lu.png";
    if (hay.includes("ket_nghia") || hay.includes("sworn")) return "/assets/icons/ties/ket_nghia.png";
    return "/assets/icons/ties/friend.png";
  }
  if (tabId === "artifacts") {
    return resolveItemIcon(leafLow, entry.title, null, null);
  }
  if (tabId === "formations") {
    if (hay.includes("bat_quai")) return "/assets/icons/dao_do/_src/effect_before_heaven.webp";
    if (hay.includes("ngu_hanh")) return "/assets/icons/dao_do/_src/idea_five_phases_cycle.webp";
    if (hay.includes("that_tinh")) return "/assets/icons/arts/art_north_star_writ.png";
    if (hay.includes("kiem")) return "/assets/icons/arts/art_blade_sword_rain.png";
    return FORMATION_ICONS[h % FORMATION_ICONS.length] ?? "/assets/icons/items/diagram_manual.png";
  }
  if (tabId === "guides") {
    const pool = [
      "/assets/icons/buildings/scripture_pavilion.png",
      "/assets/icons/buildings/artifact_forge.png",
      "/assets/icons/buildings/alchemy_hall.png",
      "/assets/icons/buildings/market_hall.png",
      "/assets/icons/buildings/meditation_chamber.png",
      "/assets/icons/buildings/talisman_hall.png",
      "/assets/icons/arts/art_bell_of_waking.png",
      "/assets/icons/techniques/tech_armillary_array_canon.png",
    ];
    return pool[h % pool.length] ?? "/assets/icons/buildings/scripture_pavilion.png";
  }
  return TERM_FALLBACK_POOL[h % TERM_FALLBACK_POOL.length] ?? "/assets/icons/ui/win_wiki.png";
}

/** Shared dark-wood brass-rimmed square icon socket matching `07_wiki.png`. */
export function wikiIconSocketStyle(size: number): CSSProperties {
  return {
    width: size,
    height: size,
    flexShrink: 0,
    borderRadius: 4,
    border: "1.5px solid var(--ttd-brass-line)",
    backgroundColor: "var(--ttd-lacquer-deep)",
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    overflow: "hidden",
    boxShadow: "inset 0 1px 2px var(--ttd-shadow)",
  };
}

/** Jade-framed numeric pill badge matching `07_wiki.png` header & section counts. */
export const WIKI_JADE_PILL_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 4,
  padding: "1px 8px",
  borderRadius: 3,
  border: "1px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-parchment-light)",
  color: "var(--ttd-ink-dark)",
  fontSize: 11.5,
  fontWeight: 700,
  fontVariantNumeric: "tabular-nums",
  whiteSpace: "nowrap",
};
