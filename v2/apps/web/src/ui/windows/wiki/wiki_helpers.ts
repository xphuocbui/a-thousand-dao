/**
 * Verified v1 Wiki category tabs, real painted entry icon resolver, and clean
 * slug-to-tab classification (`07_wiki.png` parity).
 *
 * Strictly zero raw `#hex` literals — references CSS custom properties from `rosewood.css`.
 */

import type { CSSProperties } from "react";
import type { WikiEntryDto } from "@ttd/bridge-types";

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
  dao_do: "/assets/icons/ui/win_dao_do.png",
  the_way: "/assets/icons/ui/win_dao_do.png",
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

const FORMATION_ICONS: readonly string[] = [
  "/assets/icons/items/diagram_manual.png",
  "/assets/icons/buildings/formation_hall.png",
  "/assets/icons/wards/ward_golden_bell.png",
  "/assets/icons/wards/ward_black_tortoise_shell.png",
  "/assets/icons/wards/ward_soul_guarding_lamp.png",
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
];

function stableHash(s: string): number {
  let h = 2166136261;
  for (let i = 0; i < s.length; i += 1) {
    h ^= s.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}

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
    hay.includes("talisman") || hay.includes("phù") || hay.includes("robe")
  ) {
    return "artifacts";
  }
  if (cat === "art" || cat === "effect") return "guides";
  return "terms";
}

/** Resolves a guaranteed-existing painted v1 icon URL for any wiki entry tile (zero 404s). */
export function resolveWikiEntryIcon(entry: WikiEntryDto, tabId: WikiTabId): string {
  const leaf = entry.slug.includes("/") ? (entry.slug.split("/").pop() ?? entry.slug) : entry.slug;
  const leafLow = leaf.toLowerCase();
  const direct = TERM_ICON_BY_SLUG[leafLow];
  if (direct !== undefined) return direct;

  if (tabId === "realms") {
    const hay = `${leafLow} ${entry.title.toLowerCase()}`;
    const hit = REALM_ICON_BY_SLUG.find(([k]) => hay.includes(k));
    return hit !== undefined ? hit[1] : "/assets/icons/symbols/realm_truc_co.png";
  }
  if (tabId === "elements") {
    const hay = `${leafLow} ${entry.title.toLowerCase()}`;
    if (hay.includes("mộc") || hay.includes("moc") || hay.includes("wood")) return "/assets/icons/symbols/elem_moc.png";
    if (hay.includes("hỏa") || hay.includes("hoa") || hay.includes("fire")) return "/assets/icons/symbols/elem_hoa.png";
    if (hay.includes("thổ") || hay.includes("tho") || hay.includes("earth")) return "/assets/icons/symbols/elem_tho.png";
    if (hay.includes("thủy") || hay.includes("thuy") || hay.includes("water")) return "/assets/icons/symbols/elem_thuy.png";
    return "/assets/icons/symbols/elem_kim.png";
  }
  if (tabId === "traits") {
    const pool = [
      "/assets/icons/traits/calm.png",
      "/assets/icons/traits/quick_minded.png",
      "/assets/icons/traits/alchemist.png",
      "/assets/icons/traits/sect_raised.png",
      "/assets/icons/traits/formation_master.png",
    ];
    return pool[stableHash(entry.slug) % pool.length] ?? "/assets/icons/traits/calm.png";
  }
  if (tabId === "ties") {
    const hay = `${leafLow} ${entry.title.toLowerCase()}`;
    if (hay.includes("feud")) return "/assets/icons/ties/feud.png";
    if (hay.includes("rival")) return "/assets/icons/ties/rival.png";
    if (hay.includes("master")) return "/assets/icons/ties/master.png";
    if (hay.includes("dao_lu")) return "/assets/icons/ties/dao_lu.png";
    return "/assets/icons/ties/friend.png";
  }
  if (tabId === "artifacts") {
    const hay = `${leafLow} ${entry.title.toLowerCase()}`;
    if (hay.includes("pill") || hay.includes("đan")) return "/assets/icons/items/pill_truc_co_dan.png";
    if (hay.includes("talisman") || hay.includes("phù")) return "/assets/icons/items/talisman_pha_canh.png";
    if (hay.includes("robe") || hay.includes("bào")) return "/assets/icons/items/artifact_dao_bao.png";
    return "/assets/icons/items/artifact_phi_kiem.png";
  }
  if (tabId === "formations") {
    return FORMATION_ICONS[stableHash(entry.slug) % FORMATION_ICONS.length] ?? "/assets/icons/items/diagram_manual.png";
  }
  if (tabId === "guides") {
    const pool = [
      "/assets/icons/buildings/scripture_pavilion.png",
      "/assets/icons/buildings/artifact_forge.png",
      "/assets/icons/buildings/alchemy_hall.png",
      "/assets/icons/buildings/market_hall.png",
      "/assets/icons/buildings/meditation_chamber.png",
      "/assets/icons/buildings/talisman_hall.png",
    ];
    return pool[stableHash(entry.slug) % pool.length] ?? "/assets/icons/buildings/scripture_pavilion.png";
  }
  return TERM_FALLBACK_POOL[stableHash(entry.slug) % TERM_FALLBACK_POOL.length] ?? "/assets/icons/ui/win_wiki.png";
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
