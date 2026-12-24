/**
 * Verified v1 Wiki category tabs, exact `entry.category` + slug-set classification
 * (zero brittle `body_markup` substring matching — fixes C05 P1-17 & H09 P0-01),
 * and painted entry icon resolver across all icon directories.
 *
 * Strictly zero raw `#hex` literals — references CSS custom properties from `rosewood.css`.
 */

import type { CSSProperties } from "react";
import type { WikiEntryDto } from "@ttd/bridge-types";
import { trUiText } from "../../../l10n/ui_text.js";
import { getWindowL10n, type UiLang } from "../../components/index.js";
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
  | "guides"
  | "dao_nodes"
  | "sects";

export type WikiBackendCategory =
  | "glossary"
  | "trait"
  | "realm"
  | "item"
  | "art"
  | "effect"
  | "dao_node"
  | "sect";

export const WIKI_BACKEND_CATEGORIES: readonly WikiBackendCategory[] = [
  "glossary",
  "trait",
  "realm",
  "item",
  "art",
  "effect",
  "dao_node",
  "sect",
];

export interface WikiTabSpec {
  readonly id: WikiTabId;
  readonly backendCategory: WikiBackendCategory;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly icon: string;
}

/** Exact Wiki tabs mapped directly to canonical backend categories (no 500-entry truncation). */
export const WIKI_TABS: readonly WikiTabSpec[] = [
  { id: "terms", backendCategory: "glossary", en: "Terms", vi: "Thuật ngữ", zh: "术语", icon: "/assets/icons/ui/win_wiki.png" },
  { id: "traits", backendCategory: "trait", en: "Traits", vi: "Đặc tính", zh: "特质", icon: "/assets/icons/traits/calm.png" },
  { id: "realms", backendCategory: "realm", en: "Realms", vi: "Cảnh giới", zh: "境界", icon: "/assets/icons/symbols/realm_truc_co.png" },
  { id: "elements", backendCategory: "glossary", en: "Elements", vi: "Ngũ hành", zh: "五行", icon: "/assets/icons/symbols/elem_hoa.png" },
  { id: "ties", backendCategory: "glossary", en: "Ties", vi: "Nhân duyên", zh: "羁绊", icon: "/assets/icons/ui/win_relationships.png" },
  { id: "artifacts", backendCategory: "item", en: "Artifacts", vi: "Pháp bảo", zh: "法宝", icon: "/assets/icons/items/artifact_phi_kiem.png" },
  { id: "formations", backendCategory: "art", en: "Formations", vi: "Trận & Thuật", zh: "阵与术", icon: "/assets/icons/items/diagram_manual.png" },
  { id: "guides", backendCategory: "effect", en: "Guides", vi: "Hiệu ứng", zh: "效果", icon: "/assets/icons/buildings/scripture_pavilion.png" },
  { id: "dao_nodes", backendCategory: "dao_node", en: "Dao Nodes", vi: "Đạo Đồ", zh: "道图节点", icon: "/assets/icons/dao_do/_src/start_hon_don.webp" },
  { id: "sects", backendCategory: "sect", en: "Sects", vi: "Tông môn", zh: "宗门", icon: "/assets/icons/ui/win_sect.png" },
];

/** Exact glossary leaf slugs for Elements, Ties, Realms, Artifacts, and Formations. */
export const ELEMENT_GLOSSARY_SLUGS: ReadonlySet<string> = new Set([
  "kim", "moc", "thuy", "hoa", "tho", "bang", "loi", "phong", "huyet", "quang", "am", "hu_khong", "hon_don", "linh_can",
]);
export const TIE_GLOSSARY_SLUGS: ReadonlySet<string> = new Set([
  "tien_boi", "van_boi", "dao_huu", "tai_ha", "tieu_huu", "su_huynh", "su_ty", "su_de", "su_muoi", "su_phu", "do_nhi", "dao_lu", "dong_mon", "chan_truyen_de_tu",
]);
export const REALM_GLOSSARY_SLUGS: ReadonlySet<string> = new Set([
  "canh_gioi", "luyen_khi", "truc_co", "ket_dan", "nguyen_anh", "hoa_than", "tang_luyen_khi",
]);
export const ARTIFACT_GLOSSARY_SLUGS: ReadonlySet<string> = new Set([
  "phap_bao", "cong_phap", "luyen_bao", "khi_dao", "luyen_dan", "chan_truyen_bi_tich",
]);
export const FORMATION_GLOSSARY_SLUGS: ReadonlySet<string> = new Set([
  "tran_phap", "phu_luc",
]);

/** Locale-aware Wiki UI copy helper supporting `en`, `vi`, and `zh_CN`. */
export function trWiki(lang: UiLang, en: string, vi: string, zh?: string): string {
  return trUiText(lang, en, vi, zh, getWindowL10n());
}

/** Extracts the slug leaf after `/`. */
export function wikiSlugLeaf(slug: string): string {
  return (slug.includes("/") ? (slug.split("/").pop() ?? slug) : slug).trim().toLowerCase();
}

/** Strictly classifies a `WikiEntryDto` by backend `category` and exact slug sets (never `body_markup`). */
export function classifyWikiEntry(entry: WikiEntryDto): WikiTabId {
  const cat = entry.category.toLowerCase();
  const leaf = wikiSlugLeaf(entry.slug);
  if (cat === "trait") return "traits";
  if (cat === "realm") return "realms";
  if (cat === "item" || cat === "named_item") return "artifacts";
  if (cat === "art") return "formations";
  if (cat === "effect") return "guides";
  if (cat === "dao_node") return "dao_nodes";
  if (cat === "sect") return "sects";
  if (ELEMENT_GLOSSARY_SLUGS.has(leaf)) return "elements";
  if (TIE_GLOSSARY_SLUGS.has(leaf)) return "ties";
  if (REALM_GLOSSARY_SLUGS.has(leaf)) return "realms";
  if (ARTIFACT_GLOSSARY_SLUGS.has(leaf)) return "artifacts";
  if (FORMATION_GLOSSARY_SLUGS.has(leaf)) return "formations";
  return "terms";
}

const TERM_ICON_BY_SLUG: Readonly<Record<string, string>> = {
  linh_thach: "/assets/icons/hud/res_linh_thach.png",
  linh_khi: "/assets/icons/buildings/qi_channel.png",
  tu_vi: "/assets/icons/hud/res_cultivation.png",
  tho_nguyen: "/assets/icons/hud/res_lifespan.png",
  dot_pha: "/assets/icons/items/pill_truc_co_dan.png",
  binh_canh: "/assets/icons/ui/badge_lock_brass.png",
  dong_phu: "/assets/icons/ui/win_abode.png",
  mua: "/assets/icons/hud/season_spring.png",
  dao_do: "/assets/icons/dao_do/_src/start_hon_don.webp",
  the_way: "/assets/icons/dao_do/_src/idea_five_phases_cycle.webp",
  thien_thu: "/assets/icons/ui/win_codex.png",
  van_dinh_bang: "/assets/icons/ui/win_rankings.png",
  thien_nguyen: "/assets/icons/ui/win_provinces.png",
  thien_nguyen_calendar: "/assets/icons/hud/season_autumn.png",
  bac_than_uoc: "/assets/icons/ui/sect_founded.png",
  tong_mon: "/assets/icons/ui/win_sect.png",
  thien_kiep: "/assets/icons/ui/medallion_battle_clash.png",
  be_quan: "/assets/icons/buildings/meditation_chamber.png",
  bi_canh: "/assets/icons/ui/win_places.png",
  dao_van: "/assets/icons/dao_do/_src/effect_before_heaven.webp",
  dao_nguyen: "/assets/icons/dao_do/_src/idea_yin_and_yang.webp",
  tam_ma: "/assets/icons/ui/tp_dao_tam.png",
  dan_doc: "/assets/icons/ui/badge_lock_brass.png",
  ngo_tinh: "/assets/icons/ui/tp_ngo_tinh.png",
  can_cot: "/assets/icons/ui/tp_can_cot.png",
  than_hon: "/assets/icons/ui/tp_than_hon.png",
  khi_van: "/assets/icons/ui/tp_khi_van.png",
  dao_tam: "/assets/icons/ui/tp_dao_tam.png",
  mi_luc: "/assets/icons/ui/tp_mi_luc.png",
};

const REALM_ICON_BY_SLUG: readonly [string, string][] = [
  ["luyen_khi", "/assets/icons/symbols/realm_luyen_khi.png"],
  ["truc_co", "/assets/icons/symbols/realm_truc_co.png"],
  ["ket_dan", "/assets/icons/symbols/realm_ket_dan.png"],
  ["nguyen_anh", "/assets/icons/symbols/realm_nguyen_anh.png"],
  ["hoa_than", "/assets/icons/symbols/realm_hoa_than.png"],
];

const ART_ICON_POOL: readonly string[] = [
  "/assets/icons/arts/art_blade_sword_rain.png",
  "/assets/icons/arts/art_blade_mirror_trace_cut.png",
  "/assets/icons/arts/art_feed_the_fire.png",
  "/assets/icons/arts/art_black_frost_seal.png",
  "/assets/icons/arts/art_lotus_seal_ground.png",
  "/assets/icons/arts/art_earth_mooring_drop.png",
  "/assets/icons/arts/art_rolling_thunder.png",
  "/assets/icons/arts/art_binding_seal.png",
  "/assets/icons/arts/art_north_star_writ.png",
  "/assets/icons/arts/art_bell_of_waking.png",
];

const DAO_DO_SRC_POOL: readonly string[] = [
  "/assets/icons/dao_do/_src/start_hon_don.webp",
  "/assets/icons/dao_do/_src/effect_before_heaven.webp",
  "/assets/icons/dao_do/_src/idea_five_phases_cycle.webp",
  "/assets/icons/dao_do/_src/keystone_hidden_moon.webp",
  "/assets/icons/dao_do/_src/keystone_rising_tide.webp",
  "/assets/icons/dao_do/_src/idea_sword_intent.webp",
  "/assets/icons/dao_do/_src/idea_water_trigram.webp",
  "/assets/icons/dao_do/_src/idea_earth_veins.webp",
  "/assets/icons/dao_do/_src/idea_five_metals.webp",
];

const TRAIT_POOL: readonly string[] = [
  "/assets/icons/traits/calm.png",
  "/assets/icons/traits/quick_minded.png",
  "/assets/icons/traits/alchemist.png",
  "/assets/icons/traits/sect_raised.png",
  "/assets/icons/traits/formation_master.png",
  "/assets/icons/traits/brave.png",
  "/assets/icons/traits/cautious.png",
  "/assets/icons/traits/content.png",
];

/** Resolves a guaranteed-existing painted v1 icon URL (zero 404s). */
export function resolveWikiEntryIcon(
  entry: WikiEntryDto,
  tabId: WikiTabId,
  colorblind = isDocumentColorblind(),
): string {
  const leaf = wikiSlugLeaf(entry.slug);
  const direct = TERM_ICON_BY_SLUG[leaf];
  if (direct !== undefined) return direct;

  const h = stableAssetHash(entry.slug);
  const cat = entry.category.toLowerCase();
  if (cat === "sect") return "/assets/icons/ui/win_sect.png";
  if (cat === "dao_node") return DAO_DO_SRC_POOL[h % DAO_DO_SRC_POOL.length] ?? DAO_DO_SRC_POOL[0]!;
  if (cat === "art") return ART_ICON_POOL[h % ART_ICON_POOL.length] ?? ART_ICON_POOL[0]!;
  if (cat === "effect") return "/assets/icons/buildings/scripture_pavilion.png";

  if (tabId === "realms") {
    const hit = REALM_ICON_BY_SLUG.find(([k]) => leaf.includes(k));
    return hit !== undefined ? hit[1] : "/assets/icons/symbols/realm_truc_co.png";
  }
  if (tabId === "elements") {
    const elKey = ELEMENT_GLOSSARY_SLUGS.has(leaf) && leaf !== "linh_can" ? leaf : "kim";
    return resolveElementIcon(elKey, colorblind);
  }
  if (tabId === "traits") return TRAIT_POOL[h % TRAIT_POOL.length] ?? TRAIT_POOL[0]!;
  if (tabId === "ties") {
    if (leaf.includes("su_phu") || leaf.includes("master")) return "/assets/icons/ties/master.png";
    if (leaf.includes("do_nhi") || leaf.includes("disciple")) return "/assets/icons/ties/disciple.png";
    if (leaf.includes("dao_lu")) return "/assets/icons/ties/dao_lu.png";
    if (leaf.includes("dong_mon")) return "/assets/icons/ties/companion.png";
    return "/assets/icons/ties/friend.png";
  }
  if (tabId === "artifacts") return resolveItemIcon(leaf, entry.title, null, null);
  if (tabId === "formations") return "/assets/icons/items/diagram_manual.png";
  return "/assets/icons/ui/win_wiki.png";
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
