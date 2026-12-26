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
  const [l, t, r, b] = REALM_FRAME_APERTURES[idx] ?? [0.066, 0.047, 0.931, 0.948];
  return {
    position: "absolute",
    left: `${(l * 100).toFixed(2)}%`,
    top: `${(t * 100).toFixed(2)}%`,
    right: `${((1 - r) * 100).toFixed(2)}%`,
    bottom: `${((1 - b) * 100).toFixed(2)}%`,
    overflow: "hidden",
  };
}

const TRADE_GOOD_SET: ReadonlySet<string> = new Set([
  "anh_tam_lien", "bach_kim_hoa", "bang_tam_thao", "class_beast1", "class_beast2",
  "class_herb1", "class_herb2", "class_herb3", "class_ore1", "class_ore2",
  "class_special1", "class_special2", "cuu_u_hoang_thach", "dia_hoa_tinh",
  "dia_nhu_sam", "han_ngoc", "han_suong_lien", "han_thiet", "hau_tho_linh_sam",
  "hau_tho_tinh", "hoa_hinh_yeu_dan", "hoa_linh_chi", "hoa_than_qua",
  "hoang_tinh_sam", "hon_nguyen_dao_chi", "hu_khong_hoa", "huyen_bang_thach",
  "huyen_bang_tinh", "huyen_hoang_qua", "huyen_hoang_thach", "huyen_thiet",
  "huyet_ngoc_qua", "kim_tuy_qua", "linh_moc_tam", "linh_thach_khoang",
  "linh_tuyen_thuy", "loi_kich_moc", "ngoc_tuy_chi", "ngung_khi_thao",
  "thai_duong_qua", "thanh_lo_truc", "thanh_phong_diep", "thanh_tam_lien",
  "thien_ha_ngoc_lien", "thien_hoa_tinh", "thien_thuy_ngoc", "thiet_tuyen_thao",
  "thuy_nguyet_lan", "tinh_thiet", "tu_kim_sa", "tu_loi_truc", "u_minh_chi",
  "van_nien_moc_linh", "xich_dong", "xich_huyet_dang", "xich_tinh_linh_chi",
  "yeu_cot", "yeu_dan", "yeu_dan_kim", "yeu_hon_tinh", "yeu_thu_bi", "yeu_vuong_cot",
]);

const ITEM_FILE_SET: ReadonlySet<string> = new Set([
  "artifact_an", "artifact_ban_tinh", "artifact_bua_ren", "artifact_but_long",
  "artifact_cam", "artifact_cham", "artifact_chuong", "artifact_chuong_rong",
  "artifact_co", "artifact_con", "artifact_cung", "artifact_dang",
  "artifact_dao_bao", "artifact_giap", "artifact_ho_lo", "artifact_huong_lo",
  "artifact_keo_cat", "artifact_kinh", "artifact_ky", "artifact_lac_thiet",
  "artifact_loi_truong", "artifact_mao", "artifact_ngoc_boi", "artifact_nhan",
  "artifact_phi_kiem", "artifact_phien", "artifact_phu", "artifact_quat_so",
  "artifact_sao_do", "artifact_thuan", "artifact_thuong", "artifact_tien_tieu",
  "cong_phap_hoa", "cong_phap_kim", "cong_phap_moc", "cong_phap_tho",
  "cong_phap_thuy", "diagram_manual",
  "herb_anh_tam_lien", "herb_bach_kim_hoa", "herb_bang_tam_thao", "herb_dia_nhu_sam",
  "herb_han_suong_lien", "herb_hau_tho_linh_sam", "herb_hoa_linh_chi", "herb_hoa_than_qua",
  "herb_hoang_tinh_sam", "herb_hon_nguyen_dao_chi", "herb_hu_khong_hoa", "herb_huyen_hoang_qua",
  "herb_huyet_ngoc_qua", "herb_kim_tuy_qua", "herb_ngoc_tuy_chi", "herb_ngung_khi_thao",
  "herb_thai_duong_qua", "herb_thanh_lo_truc", "herb_thanh_phong_diep", "herb_thanh_tam_lien",
  "herb_thien_ha_ngoc_lien", "herb_thiet_tuyen_thao", "herb_thuy_nguyet_lan", "herb_tu_loi_truc",
  "herb_u_minh_chi", "herb_van_nien_moc_linh", "herb_xich_huyet_dang", "herb_xich_tinh_linh_chi",
  "material_cuu_u_hoang_thach", "material_dia_hoa_tinh", "material_han_ngoc", "material_han_thiet",
  "material_hau_tho_tinh", "material_hoa_hinh_yeu_dan", "material_huyen_bang_thach",
  "material_huyen_bang_tinh", "material_huyen_hoang_thach", "material_huyen_thiet",
  "material_linh_moc_tam", "material_linh_thach_khoang", "material_linh_tuyen_thuy",
  "material_loi_kich_moc", "material_thien_hoa_tinh", "material_thien_thuy_ngoc",
  "material_tinh_thiet", "material_tu_kim_sa", "material_xich_dong", "material_yeu_cot",
  "material_yeu_dan", "material_yeu_dan_kim", "material_yeu_hon_tinh", "material_yeu_thu_bi",
  "material_yeu_vuong_cot",
  "pill_bang_tam_ngung_than_dan", "pill_canh_kim_tinh_can_dan", "pill_dien_tho_dan",
  "pill_duong_hon_dan", "pill_hau_tho_tinh_can_dan", "pill_hoa_anh_dan", "pill_hoa_than_dan",
  "pill_hoang_long_dan", "pill_hoi_xuan_dan", "pill_huyen_thuy_tinh_can_dan", "pill_huyet_khi_dan",
  "pill_huyet_sat_dan", "pill_khai_ngo_dan", "pill_kien_tam_dan", "pill_lieu_nguyen_dan",
  "pill_ngoc_tuy_dan", "pill_ngung_nguyen_dan", "pill_phan_thien_dao_dan",
  "pill_sinh_co_tao_hoa_dan", "pill_tay_mach_dan", "pill_tay_tuy_dan",
  "pill_thai_thanh_hoa_dan", "pill_thanh_doc_dan", "pill_thanh_hu_tinh_tran_dan",
  "pill_thanh_lo_nguyen_dan", "pill_thanh_moc_tinh_can_dan", "pill_thien_hoa_nguyen_dan",
  "pill_thien_nguyen_tho_dan", "pill_tinh_tam_dan", "pill_truc_co_dan", "pill_tu_khi_dan",
  "pill_tu_van_dan", "pill_tuyet_lien_giai_doc_dan", "pill_xich_diem_dan", "pill_xich_diem_tinh_can_dan",
  "talisman_an_than", "talisman_canh_kim_phu", "talisman_doc_sat_phu", "talisman_hoa_cau",
  "talisman_huyen_thuan_phu", "talisman_kim_cuong", "talisman_liet_hoa_phu", "talisman_pha_canh",
  "talisman_phu_bao", "talisman_suc_dia", "talisman_than_hanh", "talisman_thanh_tam",
  "talisman_thiet_cot_phu",
  "treasure_bat_tu_thanh_moc_tam", "treasure_cuu_chuyen_dinh_hon_chau", "treasure_dao_an",
  "treasure_dao_slip", "treasure_dia_mach_linh_tam", "treasure_han_bang_linh_phach",
  "treasure_linh_can_qua", "treasure_ngo_dao_co_tra", "treasure_ngu_sac_linh_lo",
  "treasure_tay_tran_linh_tuyen", "treasure_thai_at_tinh_can_lien", "treasure_thai_hu_khong_tinh",
  "treasure_thien_cong_dao_tinh", "treasure_thien_loi_dao_tuy",
]);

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
  "/assets/icons/arts/art_blade_sword_rain.png",
  "/assets/icons/arts/art_feed_the_fire.png",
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
];

const VERIFIED_TECH_POOL: readonly string[] = [
  "/assets/icons/techniques/tech_afterimage_sword_canon.png",
  "/assets/icons/techniques/tech_fire_in_the_thread.png",
  "/assets/icons/techniques/tech_clear_frost_breath.png",
  "/assets/icons/techniques/tech_still_water_mirror_canon.png",
  "/assets/icons/techniques/tech_bellows_and_hearth_breath.png",
  "/assets/icons/techniques/tech_anvil_thunder_canon.png",
  "/assets/icons/techniques/tech_gale_courier_scripture.png",
  "/assets/icons/techniques/tech_armillary_array_canon.png",
  "/assets/icons/techniques/tech_frost_pine_ward_canon.png",
  "/assets/icons/techniques/tech_cloud_mother_seal.png",
  "/assets/icons/techniques/tech_bowing_stars_canon.png",
  "/assets/icons/techniques/tech_satchel_hall_healing_canon.png",
];

const ELEM_ALIAS: Readonly<Record<string, string>> = {
  metal: "kim", gold: "kim", kim: "kim",
  wood: "moc", moc: "moc",
  water: "thuy", thuy: "thuy",
  fire: "hoa", hoa: "hoa",
  earth: "tho", tho: "tho",
  ice: "bang", frost: "bang", bang: "bang",
  lightning: "loi", thunder: "loi", loi: "loi",
  wind: "phong", gale: "phong", phong: "phong",
  light: "quang", quang: "quang",
  dark: "am", shadow: "am", darkness: "am", am: "am",
  chaos: "hon_don", hon_don: "hon_don",
  void: "hu_khong", hu_khong: "hu_khong",
  blood: "huyet", huyet: "huyet",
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

  const fromKind = matchSlug(kindSlug);
  if (fromKind !== null) return fromKind;
  const fromId = matchSlug(idSlug);
  if (fromId !== null) return fromId;

  const hay = `${kindSlug} ${idSlug}`;
  if (hay.includes("phu")) {
    if (hay.includes("an_than")) return "/assets/icons/items/talisman_an_than.png";
    if (hay.includes("suc_dia")) return "/assets/icons/items/talisman_suc_dia.png";
    return "/assets/icons/items/talisman_pha_canh.png";
  }
  if (hay.includes("robe") || hay.includes("bao") || hay.includes("giap") || hay.includes("armor")) {
    return "/assets/icons/items/artifact_dao_bao.png";
  }
  if (hay.includes("ring") || hay.includes("nhan")) return "/assets/icons/items/artifact_nhan.png";
  if (hay.includes("jade") || hay.includes("ngoc") || hay.includes("boi")) return "/assets/icons/items/artifact_ngoc_boi.png";
  if (hay.includes("bell") || hay.includes("chuong")) return "/assets/icons/items/artifact_chuong.png";
  if (hay.includes("flute") || hay.includes("tieu")) return "/assets/icons/items/artifact_tien_tieu.png";
  if (hay.includes("fan") || hay.includes("quat")) return "/assets/icons/items/artifact_quat_so.png";
  if (hay.includes("seal") || hay.includes("an")) return "/assets/icons/items/artifact_an.png";
  if (hay.includes("spear") || hay.includes("thuong")) return "/assets/icons/items/artifact_thuong.png";
  if (hay.includes("bow") || hay.includes("cung")) return "/assets/icons/items/artifact_cung.png";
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
