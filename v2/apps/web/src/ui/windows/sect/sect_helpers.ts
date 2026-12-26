/**
 * Accented Vietnamese sect rank formatters, Great Sects catalog (real Y200 IDs +
 * verified painted mountain banner thumbnails), and warm-parchment helpers (`05_sect.png` parity).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { trUiText } from "../../../l10n/ui_text.js";
import type { UiLang } from "../../components/panel_styles.js";
import { getWindowL10n } from "../../components/window_runtime.js";

/** Locale-aware Sect UI copy helper supporting `en`, `vi`, and `zh_CN`. */
export function trSect(lang: UiLang, en: string, vi: string, zh?: string): string {
  return trUiText(lang, en, vi, zh, getWindowL10n());
}

export interface SectVisualMeta {
  readonly hanzi: string;
  readonly sealGlyph: string;
  readonly accentVar: string;
  readonly bannerUrl: string;
  readonly alignmentLabel: string;
  readonly specialtyEn: string;
  readonly specialtyVi: string;
}

export interface GreatSectCatalogEntry {
  readonly sectId: string;
  readonly key: string;
  readonly name: string;
  readonly hanzi: string;
  readonly alignmentEn: string;
  readonly alignmentVi: string;
  readonly alignmentZh: string;
  readonly specialtyEn: string;
  readonly specialtyVi: string;
  readonly specialtyZh: string;
  readonly seatLabel: string;
  readonly bannerUrl: string;
}

/** Fallback metadata for the 7 Great Sects (live stats/member counts come from `sect_detail`). */
export const GREAT_SECTS_CATALOG: readonly GreatSectCatalogEntry[] = [
  {
    sectId: "s1",
    key: "thien_xu",
    name: "Thiên Xu Tông",
    hanzi: "天樞宗",
    alignmentEn: "Neutral",
    alignmentVi: "Trung Lập",
    alignmentZh: "中立",
    specialtyEn: "Formation Master",
    specialtyVi: "Trận Sư",
    specialtyZh: "阵修",
    seatLabel: "Thiên Xu Tông · Thiên Tuyền Nguyên",
    bannerUrl: "/assets/art/ui_banners/arena_sect_courtyard.png",
  },
  {
    sectId: "s2",
    key: "tung_dao",
    name: "Tùng Đào Cung",
    hanzi: "松濤宮",
    alignmentEn: "Righteous",
    alignmentVi: "Chính Đạo",
    alignmentZh: "正道",
    specialtyEn: "Spell Cultivator",
    specialtyVi: "Pháp Tu",
    specialtyZh: "法修",
    seatLabel: "Tùng Đào Cung · Thâm Tùng Hải",
    bannerUrl: "/assets/art/ui_banners/arena_pine_ridge.png",
  },
  {
    sectId: "s3",
    key: "lac_ha",
    name: "Lạc Hà Tông",
    hanzi: "落霞宗",
    alignmentEn: "Neutral",
    alignmentVi: "Trung Lập",
    alignmentZh: "中立",
    specialtyEn: "Spell Cultivator",
    specialtyVi: "Pháp Tu",
    specialtyZh: "法修",
    seatLabel: "Lạc Hà Tông · Lạc Hà Sơn",
    bannerUrl: "/assets/art/ui_banners/event_sect.png",
  },
  {
    sectId: "s4",
    key: "thinh_vu",
    name: "Thính Vũ Lâu",
    hanzi: "聽雨樓",
    alignmentEn: "Demonic",
    alignmentVi: "Ma Đạo",
    alignmentZh: "魔道",
    specialtyEn: "Sword Cultivator",
    specialtyVi: "Kiếm Tu",
    specialtyZh: "剑修",
    seatLabel: "Thính Vũ Lâu · Thính Vũ Lĩnh",
    bannerUrl: "/assets/art/ui_banners/arc_sect_schism.png",
  },
  {
    sectId: "s5",
    key: "bang_tam",
    name: "Băng Tâm Các",
    hanzi: "冰心閣",
    alignmentEn: "Righteous",
    alignmentVi: "Chính Đạo",
    alignmentZh: "正道",
    specialtyEn: "Sword Cultivator",
    specialtyVi: "Kiếm Tu",
    specialtyZh: "剑修",
    seatLabel: "Băng Tâm Các · Hàn Băng Cốc",
    bannerUrl: "/assets/art/ui_banners/arena_tribulation_sky.png",
  },
  {
    sectId: "s6",
    key: "thuy_vi",
    name: "Thúy Vi Tông",
    hanzi: "翠微宗",
    alignmentEn: "Righteous",
    alignmentVi: "Chính Đạo",
    alignmentZh: "正道",
    specialtyEn: "Alchemist",
    specialtyVi: "Đan Sư",
    specialtyZh: "丹修",
    seatLabel: "Thúy Vi Tông · Thúy Vi Phong",
    bannerUrl: "/assets/art/ui_banners/event_spirit_vein.png",
  },
  {
    sectId: "s7",
    key: "phuong_minh",
    name: "Phượng Minh Cung",
    hanzi: "鳳鳴宮",
    alignmentEn: "Righteous",
    alignmentVi: "Chính Đạo",
    alignmentZh: "正道",
    specialtyEn: "Spell Cultivator",
    specialtyVi: "Pháp Tu",
    specialtyZh: "法修",
    seatLabel: "Phượng Minh Cung · Phượng Minh Cốc",
    bannerUrl: "/assets/art/ui_banners/event_hermitage.png",
  },
];

const RANK_LABELS_VI: Readonly<Record<string, string>> = {
  tong_chu: "Tông Chủ",
  pho_tong_chu: "Phó Tông Chủ",
  thai_thuong: "Thái Thượng Trưởng Lão",
  retired_head: "Tông Chủ Thoái Vị",
  dai_truong_lao: "Đại Trưởng Lão",
  truong_lao: "Trưởng Lão",
  khach_khanh: "Khách Khanh",
  ho_phap: "Hộ Pháp",
  phong_chu: "Phong Chủ",
  chan_truyen: "Chân Truyền",
  chap_su: "Chấp Sự",
  noi_mon: "Nội Môn",
  ngoai_mon: "Ngoại Môn",
  de_tu: "Đệ Tử",
  tap_dich: "Tạp Dịch",
  tan_tu: "Tán Tu",
};

const RANK_LABELS_EN: Readonly<Record<string, string>> = {
  tong_chu: "Sect Head",
  pho_tong_chu: "Vice Head",
  thai_thuong: "Supreme Elder",
  retired_head: "Retired Head",
  dai_truong_lao: "Grand Elder",
  truong_lao: "Elder",
  khach_khanh: "Guest Elder",
  ho_phap: "Guardian",
  phong_chu: "Peak Lord",
  chan_truyen: "Core Disciple",
  chap_su: "Steward",
  noi_mon: "Inner Disciple",
  ngoai_mon: "Outer Disciple",
  de_tu: "Disciple",
  tap_dich: "Servant",
  tan_tu: "Rogue Cultivator",
};

const RANK_LABELS_ZH: Readonly<Record<string, string>> = {
  tong_chu: "宗主",
  pho_tong_chu: "副宗主",
  thai_thuong: "太上长老",
  retired_head: "退位宗主",
  dai_truong_lao: "大长老",
  truong_lao: "长老",
  khach_khanh: "客卿",
  ho_phap: "护法",
  phong_chu: "峰主",
  chan_truyen: "真传弟子",
  chap_su: "执事",
  noi_mon: "内门弟子",
  ngoai_mon: "外门弟子",
  de_tu: "弟子",
  tap_dich: "杂役",
  tan_tu: "散修",
};

const RANK_ALIAS_TO_SLUG: Readonly<Record<string, string>> = {
  tong_chu: "tong_chu",
  tongchu: "tong_chu",
  leader: "tong_chu",
  sect_head: "tong_chu",
  sect_leader: "tong_chu",
  master: "tong_chu",
  head: "tong_chu",
  "宗主": "tong_chu",
  pho_tong_chu: "pho_tong_chu",
  photongchu: "pho_tong_chu",
  vice_head: "pho_tong_chu",
  deputy_head: "pho_tong_chu",
  vice_leader: "pho_tong_chu",
  "副宗主": "pho_tong_chu",
  thai_thuong: "thai_thuong",
  thaithuong: "thai_thuong",
  thai_thuong_truong_lao: "thai_thuong",
  thaithuongtruonglao: "thai_thuong",
  supreme_elder: "thai_thuong",
  grand_ancestor: "thai_thuong",
  "太上": "thai_thuong",
  "太上长老": "thai_thuong",
  retired_head: "retired_head",
  retiredhead: "retired_head",
  tong_chu_thoai_vi: "retired_head",
  tongchuthoaivi: "retired_head",
  former_head: "retired_head",
  "退位宗主": "retired_head",
  dai_truong_lao: "dai_truong_lao",
  daitruonglao: "dai_truong_lao",
  grand_elder: "dai_truong_lao",
  "大长老": "dai_truong_lao",
  truong_lao: "truong_lao",
  truonglao: "truong_lao",
  elder: "truong_lao",
  "长老": "truong_lao",
  khach_khanh: "khach_khanh",
  khachkhanh: "khach_khanh",
  guest_elder: "khach_khanh",
  "客卿": "khach_khanh",
  ho_phap: "ho_phap",
  hophap: "ho_phap",
  guardian: "ho_phap",
  protector: "ho_phap",
  phong_chu: "phong_chu",
  phongchu: "phong_chu",
  peak_lord: "phong_chu",
  chan_truyen: "chan_truyen",
  chantruyen: "chan_truyen",
  core: "chan_truyen",
  core_disciple: "chan_truyen",
  chap_su: "chap_su",
  chapsu: "chap_su",
  steward: "chap_su",
  "执事": "chap_su",
  noi_mon: "noi_mon",
  noimon: "noi_mon",
  inner: "noi_mon",
  inner_disciple: "noi_mon",
  ngoai_mon: "ngoai_mon",
  ngoaimon: "ngoai_mon",
  outer: "ngoai_mon",
  outer_disciple: "ngoai_mon",
  de_tu: "de_tu",
  detu: "de_tu",
  disciple: "de_tu",
  tap_dich: "tap_dich",
  tapdich: "tap_dich",
  servant: "tap_dich",
  tan_tu: "tan_tu",
  tantu: "tan_tu",
  rogue: "tan_tu",
};

const SECT_META_BY_KEY: Readonly<Record<string, Omit<SectVisualMeta, "alignmentLabel">>> = {
  thien_xu: {
    hanzi: "天樞宗",
    sealGlyph: "樞",
    accentVar: "var(--ttd-ink-gilt)",
    bannerUrl: "/assets/art/ui_banners/arena_sect_courtyard.png",
    specialtyEn: "Formation Master",
    specialtyVi: "Trận Sư",
  },
  tung_dao: {
    hanzi: "松濤宮",
    sealGlyph: "濤",
    accentVar: "var(--ttd-delta-pos)",
    bannerUrl: "/assets/art/ui_banners/arena_pine_ridge.png",
    specialtyEn: "Spell Cultivator",
    specialtyVi: "Pháp Tu",
  },
  lac_ha: {
    hanzi: "落霞宗",
    sealGlyph: "霞",
    accentVar: "var(--ttd-foe-paper)",
    bannerUrl: "/assets/art/ui_banners/event_sect.png",
    specialtyEn: "Spell Cultivator",
    specialtyVi: "Pháp Tu",
  },
  thinh_vu: {
    hanzi: "聽雨樓",
    sealGlyph: "雨",
    accentVar: "var(--ttd-delta-neg)",
    bannerUrl: "/assets/art/ui_banners/arc_sect_schism.png",
    specialtyEn: "Sword Cultivator",
    specialtyVi: "Kiếm Tu",
  },
  bang_tam: {
    hanzi: "冰心閣",
    sealGlyph: "冰",
    accentVar: "var(--ttd-player-paper)",
    bannerUrl: "/assets/art/ui_banners/arena_tribulation_sky.png",
    specialtyEn: "Sword Cultivator",
    specialtyVi: "Kiếm Tu",
  },
  thuy_vi: {
    hanzi: "翠微宗",
    sealGlyph: "翠",
    accentVar: "var(--ttd-delta-pos)",
    bannerUrl: "/assets/art/ui_banners/event_spirit_vein.png",
    specialtyEn: "Alchemist",
    specialtyVi: "Đan Sư",
  },
  phuong_minh: {
    hanzi: "鳳鳴宮",
    sealGlyph: "鳳",
    accentVar: "var(--ttd-ink-gilt)",
    bannerUrl: "/assets/art/ui_banners/event_hermitage.png",
    specialtyEn: "Spell Cultivator",
    specialtyVi: "Pháp Tu",
  },
};

const ALIGNMENT_LABELS: Readonly<Record<string, string>> = {
  chinh: "Chính Đạo",
  righteous: "Chính Đạo",
  trung: "Trung Lập",
  neutral: "Trung Lập",
  ma: "Ma Đạo",
  demonic: "Ma Đạo",
};

function foldRankKey(raw: string): string {
  return raw
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[đĐ]/g, "d")
    .toLowerCase()
    .trim()
    .replace(/[\s.-]+/g, "_");
}

/** Normalizes canonical slugs or localized Vietnamese/English/Chinese sect titles into a canonical slug. */
export function normalizeSectRankId(rawRank: string | null | undefined): string {
  if (rawRank === null || rawRank === undefined) return "";
  const trimmed = rawRank.trim();
  if (trimmed.length === 0 || trimmed.toLowerCase() === "none") return "";
  const directZh = RANK_ALIAS_TO_SLUG[trimmed];
  if (directZh !== undefined) return directZh;
  const folded = foldRankKey(trimmed);
  const compact = folded.replace(/_/g, "");
  return RANK_ALIAS_TO_SLUG[folded] ?? RANK_ALIAS_TO_SLUG[compact] ?? folded;
}

const SECT_LEAD_SLUGS: ReadonlySet<string> = new Set([
  "tong_chu",
  "truong_lao",
  "thai_thuong",
  "retired_head",
]);

const SECT_GP_LEADER_SLUGS: ReadonlySet<string> = new Set([
  "tong_chu",
  "pho_tong_chu",
  "thai_thuong",
  "truong_lao",
]);

/** Canonical ladder rank matching Rust `sects_politics.rs:25-32` (`RC15-8C-P1-04`). */
export function canonicalSectLadderRank(rawRank: string | null | undefined, rankId?: string | null): string {
  const slug = normalizeSectRankId(rankId) || normalizeSectRankId(rawRank);
  if (slug === "thai_thuong" || slug === "retired_head" || slug === "khach_khanh") return "truong_lao";
  if (slug === "chan_truyen" || slug === "chap_su") return "noi_mon";
  if (slug === "tap_dich") return "ngoai_mon";
  return slug;
}

/** True for ranks accepted by sect lever handlers (`world_misc_sect.rs:286,376`). */
export function isSectLeadRank(rawRank: string | null | undefined, rankId?: string | null): boolean {
  const idSlug = normalizeSectRankId(rankId);
  if (idSlug.length > 0 && SECT_LEAD_SLUGS.has(idSlug)) return true;
  return SECT_LEAD_SLUGS.has(normalizeSectRankId(rawRank));
}

/** True for ranks allowed to toggle Great Project access (`world_misc_travel.rs:404-420`, `RC15-8C-P1-05`). */
export function isSectGreatProjectLeaderRank(rawRank: string | null | undefined, rankId?: string | null): boolean {
  const idSlug = normalizeSectRankId(rankId);
  if (idSlug.length > 0 && SECT_GP_LEADER_SLUGS.has(idSlug)) return true;
  return SECT_GP_LEADER_SLUGS.has(normalizeSectRankId(rawRank));
}

/** True strictly for the Sect Head (`tong_chu`), required by `pin_sovereign_priority`. */
export function isSectHeadRank(rawRank: string | null | undefined, rankId?: string | null): boolean {
  const idSlug = normalizeSectRankId(rankId);
  if (idSlug.length > 0) return idSlug === "tong_chu";
  return normalizeSectRankId(rawRank) === "tong_chu";
}

/** True for ranks allowed to conduct full diplomacy (`sects_politics.rs`: canonical `truong_lao` | `tong_chu`). */
export function isSectDiplomacyRank(rawRank: string | null | undefined, rankId?: string | null): boolean {
  const canon = canonicalSectLadderRank(rawRank, rankId);
  return canon === "tong_chu" || canon === "truong_lao";
}

/** True for ranks allowed to Rally War Banner (`sects_politics.rs`: canonical `noi_mon` | `truong_lao` | `tong_chu`). */
export function isSectRallyBannerRank(rawRank: string | null | undefined, rankId?: string | null): boolean {
  const canon = canonicalSectLadderRank(rawRank, rankId);
  return canon === "tong_chu" || canon === "truong_lao" || canon === "noi_mon";
}

/** True ONLY for strict Elder rank (`truong_lao`) required by `challenge_sect_head` and `claim_sect_succession` (`RC8C-P1-11`). */
export function isStrictElderRank(rawRank: string | null | undefined, rankId?: string | null): boolean {
  const idSlug = normalizeSectRankId(rankId);
  if (idSlug.length > 0) return idSlug === "truong_lao";
  return normalizeSectRankId(rawRank) === "truong_lao";
}

const SECT_RANK_ORDER: Readonly<Record<string, number>> = {
  tan_tu: 0,
  tap_dich: 0,
  de_tu: 1,
  ngoai_mon: 1,
  noi_mon: 2,
  chap_su: 2,
  chan_truyen: 3,
  ho_phap: 4,
  phong_chu: 4,
  truong_lao: 5,
  khach_khanh: 5,
  dai_truong_lao: 6,
  pho_tong_chu: 6,
  thai_thuong: 7,
  retired_head: 7,
  tong_chu: 8,
};

/** Default Scripture Pavilion tier contribution floors (`sects_members.json` `pavilion.contrib_by_tier`). */
export const DEFAULT_PAVILION_CONTRIB_BY_TIER = [80, 220, 600, 1500, 3500] as const;
/** Default Cong Phap tier base values (`items_cong_phap.json` `tiers[].value`). */
export const DEFAULT_CONG_PHAP_TIER_VALUES = [30, 200, 1500, 12000, 60000] as const;
/** Default value-to-contribution multiplier (`sects_members.json` `pavilion.value_to_contrib_ratio`). */
export const DEFAULT_PAVILION_VALUE_RATIO = 0.4;
/** Default Scripture Pavilion standing floors by required rank (`sects_members.json` `pavilion.standing_by_rank`). */
export const DEFAULT_PAVILION_STANDING_BY_RANK: Readonly<Record<string, number>> = {
  ngoai_mon: 0,
  noi_mon: 15,
  truong_lao: 40,
  tong_chu: 60,
};

/**
 * Computes the authoritative Scripture Pavilion manual contribution quote and standing gate
 * matching Rust `sim_world::sects::members_pavilion::pavilion_manual_terms` (`IC-W14-M2-04`, `RC8C-P1-07`).
 */
export function computePavilionManualQuote(params: {
  readonly tier: number;
  readonly reqRank: string;
  readonly contribOverride?: number | null;
  readonly standingOverride?: number | null;
  readonly contribByTier?: readonly number[];
  readonly tierValues?: readonly number[];
  readonly valueToContribRatio?: number;
  readonly standingByRank?: Readonly<Record<string, number>>;
}): { readonly contribCost: number; readonly reqStanding: number } {
  const safeTier = Math.max(0, Math.trunc(Number.isFinite(params.tier) ? params.tier : 0));
  const contribTable =
    params.contribByTier !== undefined && params.contribByTier.length > 0
      ? params.contribByTier
      : DEFAULT_PAVILION_CONTRIB_BY_TIER;
  const valTable =
    params.tierValues !== undefined && params.tierValues.length > 0
      ? params.tierValues
      : DEFAULT_CONG_PHAP_TIER_VALUES;
  const tierFloor = contribTable[Math.min(contribTable.length - 1, safeTier)] ?? 80;
  const tierVal = valTable[Math.min(valTable.length - 1, safeTier)] ?? 30;
  const ratio =
    typeof params.valueToContribRatio === "number" && Number.isFinite(params.valueToContribRatio)
      ? params.valueToContribRatio
      : DEFAULT_PAVILION_VALUE_RATIO;
  const contribCost =
    typeof params.contribOverride === "number" && Number.isFinite(params.contribOverride)
      ? Math.round(params.contribOverride)
      : Math.max(tierFloor, Math.round(tierVal * ratio));
  const normRank = normalizeSectRankId(params.reqRank) || "ngoai_mon";
  const reqStanding =
    typeof params.standingOverride === "number" && Number.isFinite(params.standingOverride)
      ? params.standingOverride
      : (params.standingByRank?.[normRank] ?? DEFAULT_PAVILION_STANDING_BY_RANK[normRank] ?? 0);
  return { contribCost, reqStanding };
}

/** Evaluates whether a sect member satisfies HQ, rank, contribution, standing, realm, and skill gates (`RC8C-P1-07`, `RC15-8C-P1-04`). */
export function evaluatePavilionManualEligibility(params: {
  readonly isMember: boolean;
  readonly atSectHq?: boolean;
  readonly atSectSeat?: boolean;
  readonly playerRank?: string | null;
  readonly playerRankId?: string | null;
  readonly playerContrib?: number | null;
  readonly playerStanding?: number | null;
  readonly playerRealmIndex?: number | null;
  readonly playerSkillLevel?: number | null;
  readonly reqRank: string;
  readonly reqContrib: number;
  readonly reqStanding: number;
  readonly minRealm?: number;
  readonly minSkill?: number;
}): {
  readonly allowed: boolean;
  readonly reason: "not_member" | "not_at_seat" | "rank_too_low" | "insufficient_contrib" | "insufficient_standing" | "realm_too_low" | "skill_too_low" | null;
} {
  if (!params.isMember) return { allowed: false, reason: "not_member" };
  const atHq = params.atSectHq ?? params.atSectSeat ?? false;
  if (!atHq) return { allowed: false, reason: "not_at_seat" };
  const playerSlug = normalizeSectRankId(params.playerRankId) || normalizeSectRankId(params.playerRank);
  const reqSlug = normalizeSectRankId(params.reqRank) || "ngoai_mon";
  if (playerSlug.length > 0) {
    const pOrd = SECT_RANK_ORDER[playerSlug] ?? 0;
    const rOrd = SECT_RANK_ORDER[reqSlug] ?? 1;
    if (pOrd < rOrd) return { allowed: false, reason: "rank_too_low" };
  }
  if (typeof params.playerContrib === "number" && Number.isFinite(params.playerContrib) && params.playerContrib + 1e-9 < params.reqContrib) {
    return { allowed: false, reason: "insufficient_contrib" };
  }
  if (typeof params.playerStanding === "number" && Number.isFinite(params.playerStanding) && params.playerStanding + 1e-9 < params.reqStanding) {
    return { allowed: false, reason: "insufficient_standing" };
  }
  if (typeof params.minRealm === "number" && params.minRealm > 0 && typeof params.playerRealmIndex === "number" && params.playerRealmIndex < params.minRealm) {
    return { allowed: false, reason: "realm_too_low" };
  }
  if (typeof params.minSkill === "number" && params.minSkill > 0 && typeof params.playerSkillLevel === "number" && params.playerSkillLevel < params.minSkill) {
    return { allowed: false, reason: "skill_too_low" };
  }
  return { allowed: true, reason: null };
}

/** Formats raw or ASCII-stripped sect ranks in the active UI locale. */
export function formatSectRank(rawRank: string | null | undefined, lang: UiLang = "vi"): string {
  if (rawRank === null || rawRank === undefined) return trSect(lang, "Disciple", "Đệ Tử", "弟子");
  const trimmed = rawRank.trim();
  if (trimmed.length === 0 || trimmed === "none") return trSect(lang, "Rogue Cultivator", "Tán Tu", "散修");
  const slug = normalizeSectRankId(trimmed);
  const table = lang === "en" ? RANK_LABELS_EN : lang === "zh_CN" ? RANK_LABELS_ZH : RANK_LABELS_VI;
  const matched = table[slug];
  if (matched !== undefined) return matched;
  return trimmed
    .replace(/[_.-]+/g, " ")
    .replace(/\b\w/g, (ch) => ch.toUpperCase());
}

/** Formats sect alignment codes (`chinh` / `trung` / `ma`) in the active UI locale. */
export function formatSectAlignment(raw: string | null | undefined, lang: UiLang = "vi"): string {
  const key = (raw ?? "neutral").trim().toLowerCase();
  if (key === "chinh" || key === "righteous") return trSect(lang, "Righteous", "Chính Đạo", "正道");
  if (key === "ma" || key === "demonic") return trSect(lang, "Demonic", "Ma Đạo", "魔道");
  if (ALIGNMENT_LABELS[key] !== undefined) return trSect(lang, "Neutral", "Trung Lập", "中立");
  return trSect(lang, "Neutral", "Trung Lập", "中立");
}

/** Resolves banner imagery, Hanzi title, seal glyph, and paper-ink accent token for a sect. */
export function resolveSectVisualMeta(
  sectKey: string,
  sectName: string,
  alignment: string,
): SectVisualMeta {
  const keyNorm = sectKey.trim().toLowerCase();
  const matched = SECT_META_BY_KEY[keyNorm];
  const alignNorm = alignment.trim().toLowerCase();
  const fallbackAccent =
    alignNorm === "ma" || alignNorm === "demonic"
      ? "var(--ttd-delta-neg)"
      : alignNorm === "chinh" || alignNorm === "righteous"
        ? "var(--ttd-delta-pos)"
        : "var(--ttd-ink-gilt)";
  const initialGlyph = (sectName.trim()[0] ?? "宗").toUpperCase();
  return {
    hanzi: matched?.hanzi ?? "",
    sealGlyph: matched?.sealGlyph ?? initialGlyph,
    accentVar: matched?.accentVar ?? fallbackAccent,
    bannerUrl: matched?.bannerUrl ?? "/assets/art/ui_banners/event_sect.png",
    alignmentLabel: formatSectAlignment(alignment, "vi"),
    specialtyEn: matched?.specialtyEn ?? "Cultivation Sect",
    specialtyVi: matched?.specialtyVi ?? "Tông Môn Tu Luyện",
  };
}
