/**
 * Verified v1 Wiki category tabs, exact `entry.category` + slug-set classification,
 * v1 term-priority sorting, and painted entry icon resolver across all icon directories.
 *
 * Strictly zero raw `#hex` literals — references CSS custom properties from `wiki.css`.
 */

import type { CSSProperties } from "react";
import type { WikiEntryDto } from "@ttd/bridge-types";
import { trUiText } from "../../../l10n/ui_text.js";
import type { UiLang } from "../../components/panel_styles.js";
import { getWindowL10n } from "../../components/window_runtime.js";
import {
  isDocumentColorblind,
  resolveElementIcon,
  resolveItemIcon,
  stableAssetHash,
} from "../../components/asset_resolvers.js";
import {
  V1_GUIDE_ART_PATHS,
  V1_TERM_ART_PATHS,
  WIKI_TERMS_PRIORITY_ORDER,
} from "./wiki_art_maps.js";

export type WikiTabId =
  | "terms"
  | "traits"
  | "realms"
  | "elements"
  | "ties"
  | "artifacts"
  | "arts"
  | "formations"
  | "effects"
  | "guides"
  | "dao_nodes"
  | "dao_ways"
  | "sects";

export type WikiBackendCategory =
  | "glossary"
  | "trait"
  | "realm"
  | "element"
  | "tie"
  | "item"
  | "art"
  | "formation"
  | "effect"
  | "dao_node"
  | "dao_way"
  | "sect"
  | "guide";

export const WIKI_BACKEND_CATEGORIES: readonly WikiBackendCategory[] = [
  "glossary",
  "trait",
  "realm",
  "element",
  "tie",
  "item",
  "art",
  "formation",
  "effect",
  "dao_node",
  "dao_way",
  "sect",
  "guide",
];

export interface WikiTabSpec {
  readonly id: WikiTabId;
  readonly backendCategory: WikiBackendCategory;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly icon: string;
}

/** Exact Wiki tabs mapped directly to all 13 canonical backend categories. */
export const WIKI_TABS: readonly WikiTabSpec[] = [
  { id: "terms", backendCategory: "glossary", en: "Terms", vi: "Thuật ngữ", zh: "术语", icon: "/assets/icons/ui/win_wiki.png" },
  { id: "traits", backendCategory: "trait", en: "Traits", vi: "Đặc tính", zh: "特质", icon: "/assets/icons/traits/calm.png" },
  { id: "realms", backendCategory: "realm", en: "Realms", vi: "Cảnh giới", zh: "境界", icon: "/assets/icons/symbols/realm_truc_co.png" },
  { id: "elements", backendCategory: "element", en: "Elements", vi: "Ngũ hành", zh: "五行", icon: "/assets/icons/symbols/elem_hoa.png" },
  { id: "ties", backendCategory: "tie", en: "Ties", vi: "Nhân duyên", zh: "羁绊", icon: "/assets/icons/ui/win_relationships.png" },
  { id: "artifacts", backendCategory: "item", en: "Artifacts", vi: "Pháp bảo", zh: "法宝", icon: "/assets/icons/items/artifact_phi_kiem.png" },
  { id: "arts", backendCategory: "art", en: "Arts", vi: "Pháp thuật", zh: "法术", icon: "/assets/icons/arts/art_blade_sword_rain.png" },
  { id: "formations", backendCategory: "formation", en: "Formations", vi: "Trận đồ", zh: "阵图", icon: "/assets/icons/items/diagram_manual.png" },
  { id: "effects", backendCategory: "effect", en: "Effects", vi: "Hiệu ứng", zh: "效果", icon: "/assets/icons/ui/badge_star_dao.png" },
  { id: "guides", backendCategory: "guide", en: "Guides", vi: "Hướng dẫn", zh: "指南", icon: "/assets/icons/buildings/scripture_pavilion.png" },
  { id: "dao_nodes", backendCategory: "dao_node", en: "Dao Nodes", vi: "Đạo Đồ", zh: "道图节点", icon: "/assets/icons/ui/seal_way_keystoned.png" },
  { id: "dao_ways", backendCategory: "dao_way", en: "Dao Ways", vi: "Đạo Lộ", zh: "道途", icon: "/assets/icons/ui/seal_way_mastered.png" },
  { id: "sects", backendCategory: "sect", en: "Sects", vi: "Tông môn", zh: "宗门", icon: "/assets/icons/ui/win_sect.png" },
];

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

/** Pins v1's 11 core glossary terms first when browsing `Terms` without an active search query (`DATA-02`). */
export function sortTermsByV1Priority(entries: readonly WikiEntryDto[]): WikiEntryDto[] {
  const rank = new Map<string, number>();
  WIKI_TERMS_PRIORITY_ORDER.forEach((slug, idx) => rank.set(slug, idx));
  return [...entries].sort((a, b) => {
    const ra = rank.get(wikiSlugLeaf(a.slug)) ?? 999;
    const rb = rank.get(wikiSlugLeaf(b.slug)) ?? 999;
    return ra - rb;
  });
}

/** Normalizes legacy Wiki deep-link prefixes (e.g. `dao_do/node_42` -> `dao_node/42`). */
export function normalizeWikiSubject(subject: string): string {
  const trimmed = subject.trim();
  const daoNodeMatch = /^dao_do\/node_(\d+)$/i.exec(trimmed);
  if (daoNodeMatch !== null) {
    return `dao_node/${daoNodeMatch[1]}`;
  }
  return trimmed;
}

/** Resolves a deep-link slug prefix into a backend category. */
export function resolveDeepLinkCategory(subject: string): WikiBackendCategory | null {
  const normalized = normalizeWikiSubject(subject);
  if (!normalized.includes("/")) return null;
  const prefix = (normalized.split("/")[0] ?? "").trim().toLowerCase();
  if (
    prefix === "herb" ||
    prefix === "material" ||
    prefix === "named_item" ||
    prefix === "item" ||
    prefix === "items" ||
    prefix === "recipe" ||
    prefix === "talisman" ||
    prefix === "treasure" ||
    prefix === "artifact_base"
  ) {
    return "item";
  }
  if (prefix === "term" || prefix === "terms" || prefix === "glossary") return "glossary";
  if (prefix === "realm" || prefix === "realms") return "realm";
  if (prefix === "trait" || prefix === "traits") return "trait";
  if (prefix === "element" || prefix === "elements") return "element";
  if (prefix === "tie" || prefix === "ties") return "tie";
  if (prefix === "art" || prefix === "arts") return "art";
  if (prefix === "formation" || prefix === "formations") return "formation";
  if (prefix === "effect" || prefix === "effects") return "effect";
  if (prefix === "guide" || prefix === "guides") return "guide";
  if (prefix === "dao_node" || prefix === "dao_nodes" || prefix === "dao_do") return "dao_node";
  if (prefix === "dao_way" || prefix === "dao_ways" || prefix === "ways") return "dao_way";
  if (prefix === "sect" || prefix === "sects") return "sect";
  return null;
}

/** Strictly classifies a `WikiEntryDto` by all 13 canonical backend categories (never `body_markup`). */
export function classifyWikiEntry(entry: WikiEntryDto): WikiTabId {
  const cat = entry.category.toLowerCase();
  const leaf = wikiSlugLeaf(entry.slug);
  if (cat === "trait") return "traits";
  if (cat === "realm") return "realms";
  if (cat === "element") return "elements";
  if (cat === "tie") return "ties";
  if (cat === "item" || cat === "named_item") return "artifacts";
  if (cat === "art") return "arts";
  if (cat === "formation") return "formations";
  if (cat === "effect") return "effects";
  if (cat === "guide") return "guides";
  if (cat === "dao_node") return "dao_nodes";
  if (cat === "dao_way") return "dao_ways";
  if (cat === "sect") return "sects";
  if (ELEMENT_GLOSSARY_SLUGS.has(leaf)) return "elements";
  if (TIE_GLOSSARY_SLUGS.has(leaf)) return "ties";
  if (REALM_GLOSSARY_SLUGS.has(leaf)) return "realms";
  if (ARTIFACT_GLOSSARY_SLUGS.has(leaf)) return "artifacts";
  if (FORMATION_GLOSSARY_SLUGS.has(leaf)) return "formations";
  return "terms";
}

const TERM_ICON_BY_SLUG: Readonly<Record<string, string>> = {
  ...V1_TERM_ART_PATHS,
  thien_dinh: "/assets/icons/ui/seal_thien_dao.png",
  tu_dinh: "/assets/icons/ui/badge_watch_star_double.png",
  linh_can: "/assets/icons/symbols/elem_hon_don.png",
  phap_bao: "/assets/icons/symbols/sym_artifact.png",
  cong_phap: "/assets/icons/items/cong_phap_kim.png",
  luyen_bao: "/assets/icons/symbols/sym_forge.png",
  luyen_dan: "/assets/icons/symbols/sym_alchemy.png",
  tran_phap: "/assets/icons/symbols/sym_formation.png",
  phu_luc: "/assets/icons/symbols/sym_talisman.png",
  khi_huyet: "/assets/icons/symbols/sym_hp.png",
  linh_luc: "/assets/icons/symbols/sym_qi.png",
  than_thuc: "/assets/icons/symbols/sym_than_thuc.png",
  co_duyen: "/assets/icons/symbols/sym_karma.png",
  ky_ngo: "/assets/icons/ui/badge_star_dao.png",
  khi_dao: "/assets/icons/symbols/sym_artifact.png",
  chan_truyen_bi_tich: "/assets/icons/symbols/sym_scroll.png",
  tang_luyen_khi: "/assets/icons/symbols/realm_luyen_khi.png",
  tang_cong_phap: "/assets/icons/items/cong_phap_hoa.png",
  thien_nguyen: "/assets/icons/ui/win_provinces.png",
  thien_nguyen_calendar: "/assets/icons/hud/season_autumn.png",
  bac_than_uoc: "/assets/icons/ui/sect_founded.png",
  tong_mon: "/assets/icons/ui/win_sect.png",
  thien_kiep: "/assets/icons/ui/medallion_battle_clash.png",
  be_quan: "/assets/icons/buildings/meditation_chamber.png",
  bi_canh: "/assets/icons/ui/win_places.png",
  dao_van: "/assets/icons/ui/badge_star_dao.png",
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

const DAO_DO_ICON_POOL: readonly string[] = [
  "/assets/icons/ui/seal_way_glimpsed.png",
  "/assets/icons/ui/seal_way_keystoned.png",
  "/assets/icons/ui/seal_way_mastered.png",
  "/assets/icons/ui/badge_star_dao.png",
  "/assets/icons/ui/seal_thien_dao.png",
  "/assets/icons/symbols/elem_hon_don.png",
  "/assets/icons/symbols/elem_kim.png",
  "/assets/icons/symbols/elem_thuy.png",
  "/assets/icons/symbols/elem_tho.png",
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
  const cat = entry.category.toLowerCase();
  if (cat === "guide") {
    const guideIcon = V1_GUIDE_ART_PATHS[leaf];
    if (guideIcon !== undefined) return guideIcon;
  }
  const direct = TERM_ICON_BY_SLUG[leaf];
  if (direct !== undefined) return direct;

  const h = stableAssetHash(entry.slug);
  if (cat === "sect") return "/assets/icons/ui/win_sect.png";
  if (cat === "dao_node" || cat === "dao_way") {
    return DAO_DO_ICON_POOL[h % DAO_DO_ICON_POOL.length] ?? "/assets/icons/ui/seal_way_keystoned.png";
  }
  if (cat === "art") {
    return ART_ICON_POOL[h % ART_ICON_POOL.length] ?? "/assets/icons/arts/art_blade_sword_rain.png";
  }
  if (cat === "formation") return "/assets/icons/items/diagram_manual.png";
  if (cat === "effect" || cat === "guide") return "/assets/icons/buildings/scripture_pavilion.png";

  if (tabId === "realms") {
    const hit = REALM_ICON_BY_SLUG.find(([k]) => leaf.includes(k));
    return hit !== undefined ? hit[1] : "/assets/icons/symbols/realm_truc_co.png";
  }
  if (tabId === "elements") {
    const elKey = ELEMENT_GLOSSARY_SLUGS.has(leaf) && leaf !== "linh_can" ? leaf : "kim";
    return resolveElementIcon(elKey, colorblind);
  }
  if (tabId === "traits") {
    return TRAIT_POOL[h % TRAIT_POOL.length] ?? "/assets/icons/traits/calm.png";
  }
  if (tabId === "ties") {
    if (leaf.includes("su_phu") || leaf.includes("master") || leaf.includes("tien_boi")) return "/assets/icons/ties/master.png";
    if (leaf.includes("do_nhi") || leaf.includes("chan_truyen_de_tu") || leaf.includes("disciple") || leaf.includes("van_boi") || leaf.includes("tieu_huu")) {
      return "/assets/icons/ties/disciple.png";
    }
    if (leaf.includes("dao_lu")) return "/assets/icons/ties/dao_lu.png";
    if (leaf.includes("dong_mon")) return "/assets/icons/ties/companion.png";
    if (leaf.includes("su_huynh") || leaf.includes("su_ty") || leaf.includes("su_de") || leaf.includes("su_muoi") || leaf.includes("kin")) {
      return "/assets/icons/ties/kin.png";
    }
    if (leaf.includes("dao_huu") || leaf.includes("ket_nghia")) return "/assets/icons/ties/ket_nghia.png";
    if (leaf.includes("rival")) return "/assets/icons/ties/rival.png";
    if (leaf.includes("debt")) return "/assets/icons/ties/debt.png";
    if (leaf.includes("enmity")) return "/assets/icons/ties/enmity.png";
    if (leaf.includes("feud")) return "/assets/icons/ties/feud.png";
    return "/assets/icons/ties/friend.png";
  }
  if (tabId === "artifacts") return resolveItemIcon(leaf, entry.title, null, null);
  if (tabId === "formations") return "/assets/icons/items/diagram_manual.png";
  return "/assets/icons/ui/win_wiki.png";
}

/** Shared dark-wood brass-rimmed square icon socket matching `v1/20_wiki.png` (`44px` outer / `38px` art). */
export function wikiIconSocketStyle(size: number): CSSProperties {
  return {
    width: size,
    height: size,
    flexShrink: 0,
    borderRadius: 3,
    border: "1px solid var(--ttd-wiki-brass)",
    backgroundColor: "var(--ttd-wiki-socket-bg)",
    padding: 2,
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    overflow: "hidden",
    boxSizing: "border-box",
    boxShadow: "inset 0 1px 2px var(--ttd-wiki-shadow)",
  };
}

/** Jade-framed numeric pill badge matching `v1/20_wiki.png` header & section counts. */
export const WIKI_JADE_PILL_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 4,
  padding: "2px 8px",
  borderRadius: 3,
  border: "1px solid var(--ttd-wiki-sepia)",
  backgroundColor: "var(--ttd-wiki-tile)",
  color: "var(--ttd-wiki-ink)",
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 700,
  fontVariantNumeric: "tabular-nums",
  whiteSpace: "nowrap",
};

/** Left `CONTENTS` sidebar card matching `v1/20_wiki.png`. */
export const WIKI_CONTENTS_SIDEBAR_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 3,
  padding: 6,
  borderRadius: 2,
  border: "1px solid var(--ttd-wiki-sepia)",
  backgroundColor: "var(--ttd-wiki-ground)",
};

/** Spacious parchment term card matching `v1/20_wiki.png`. */
export const WIKI_ENTRY_PILL_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 7,
  minHeight: 54,
  padding: "4px 8px 4px 6px",
  borderRadius: 3,
  borderTop: "1px solid var(--ttd-wiki-sepia-soft)",
  borderLeft: "1px solid var(--ttd-wiki-sepia-soft)",
  borderRight: "1px solid var(--ttd-wiki-sepia-soft)",
  borderBottom: "2px solid var(--ttd-wiki-sepia-soft)",
  backgroundColor: "var(--ttd-wiki-tile)",
  color: "var(--ttd-wiki-link)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-small)",
  fontWeight: 400,
  textAlign: "left",
  cursor: "pointer",
  maxWidth: "100%",
};

export type ArtifactSubFilterId =
  | "all"
  | "gear"
  | "pills"
  | "herbs"
  | "materials"
  | "talismans"
  | "recipes"
  | "treasures";

export type TraitSubFilterId =
  | "all"
  | "innate"
  | "cultivation"
  | "combat"
  | "social"
  | "craft"
  | "other";

export interface WikiSubFilterOption<T extends string> {
  readonly id: T;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}

export const ARTIFACT_SUB_FILTERS: readonly WikiSubFilterOption<ArtifactSubFilterId>[] = [
  { id: "all", en: "All", vi: "Tất cả", zh: "全部" },
  { id: "gear", en: "Gear", vi: "Pháp khí", zh: "法器" },
  { id: "pills", en: "Pills", vi: "Đan dược", zh: "丹药" },
  { id: "herbs", en: "Herbs", vi: "Linh thảo", zh: "灵草" },
  { id: "materials", en: "Materials", vi: "Vật liệu", zh: "材料" },
  { id: "talismans", en: "Talismans", vi: "Phù lục", zh: "符箓" },
  { id: "recipes", en: "Recipes", vi: "Đan phương", zh: "丹方" },
  { id: "treasures", en: "Treasures", vi: "Kỳ bảo", zh: "奇宝" },
];

export const TRAIT_SUB_FILTERS: readonly WikiSubFilterOption<TraitSubFilterId>[] = [
  { id: "all", en: "All", vi: "Tất cả", zh: "全部" },
  { id: "innate", en: "Innate", vi: "Thiên phú", zh: "天赋" },
  { id: "cultivation", en: "Cultivation", vi: "Tu luyện", zh: "修行" },
  { id: "combat", en: "Combat", vi: "Chiến đấu", zh: "斗法" },
  { id: "social", en: "Social", vi: "Giao tế", zh: "社交" },
  { id: "craft", en: "Craft", vi: "Luyện chế", zh: "百艺" },
  { id: "other", en: "Other", vi: "Khác", zh: "其他" },
];

/** Classifies an `item` / `named_item` wiki entry into an `Artifacts` sub-category filter chip (`W21-11-06`). */
export function classifyArtifactSubFilter(entry: Pick<WikiEntryDto, "slug" | "title">): Exclude<ArtifactSubFilterId, "all"> {
  const s = entry.slug.toLowerCase();
  const prefix = s.includes("/") ? (s.split("/")[0] ?? "") : "";
  const leaf = wikiSlugLeaf(entry.slug);
  if (prefix === "herb" || /_(?:thao|hoa|lien|chi|sam|qua|dang|truc|diep|lan)$/.test(leaf)) return "herbs";
  if (prefix === "recipe" || leaf.startsWith("recipe_") || leaf.includes("_recipe") || leaf.includes("phuong")) return "recipes";
  if (prefix === "talisman" || leaf.startsWith("talisman_") || leaf.includes("phu_bao") || /_phu$/.test(leaf)) return "talismans";
  if (prefix === "material" || /(?:thach|thiet|ngoc|dong|cot|bi|tinh|sa|khoang|moc)$/.test(leaf)) return "materials";
  if (leaf.startsWith("pill_") || /(?:_dan|_hoan)$/.test(leaf)) return "pills";
  if (prefix === "treasure" || leaf.includes("treasure") || leaf.includes("di_bao") || leaf.includes("co_bao") || leaf.includes("named_")) return "treasures";
  return "gear";
}

/** Classifies a `trait` wiki entry into a `Traits` sub-category filter chip (`W21-11-06`). */
export function classifyTraitSubFilter(entry: Pick<WikiEntryDto, "slug" | "title" | "body_markup">): Exclude<TraitSubFilterId, "all"> {
  const hay = `${entry.slug} ${entry.title}`.toLowerCase();
  if (/(alchem|forge|refin|craft|talisman|formation|luyen|dan|phu|tran|khi_dao)/.test(hay)) return "craft";
  if (/(brave|fierce|sword|blade|combat|duel|battle|martial|killer|war|chien|kiem|dao_khach|blood)/.test(hay)) return "combat";
  if (/(cultivat|meditat|qi|dao|mind|insight|focus|calm|scholar|quick_mind|tu_vi|ngo_tinh|linh)/.test(hay)) return "cultivation";
  if (/(social|charm|kind|generous|loyal|sect|elder|diplomat|merchant|greedy|envious|deceit|honest|giao|tinh)/.test(hay)) return "social";
  if (/(born|innate|body|root|spirit_root|physique|bloodline|talent|genie|luck|fate|thien|can_cot|khi_van)/.test(hay)) return "innate";
  return "other";
}

/** Returns true when `value` matches one of the 13 canonical `WikiTabId`s. */
export function isWikiTabId(value: string | undefined): value is WikiTabId {
  if (value === undefined) return false;
  return WIKI_TABS.some((t) => t.id === value);
}
