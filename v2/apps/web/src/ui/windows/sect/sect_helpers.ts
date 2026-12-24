/**
 * Accented Vietnamese sect rank formatters, Great Sects catalog (real Y200 IDs +
 * verified painted mountain banner thumbnails), and warm-parchment helpers (`05_sect.png` parity).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { trUiText } from "../../../l10n/ui_text.js";
import { getWindowL10n, type UiLang } from "../../components/index.js";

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

const RANK_LABELS: Readonly<Record<string, string>> = {
  tong_chu: "Tông Chủ",
  tongchu: "Tông Chủ",
  leader: "Tông Chủ",
  sect_head: "Tông Chủ",
  sect_leader: "Tông Chủ",
  master: "Tông Chủ",
  head: "Tông Chủ",
  dai_truong_lao: "Đại Trưởng Lão",
  daitruonglao: "Đại Trưởng Lão",
  grand_elder: "Đại Trưởng Lão",
  truong_lao: "Trưởng Lão",
  truonglao: "Trưởng Lão",
  elder: "Trưởng Lão",
  ho_phap: "Hộ Pháp",
  hophap: "Hộ Pháp",
  guardian: "Hộ Pháp",
  protector: "Hộ Pháp",
  phong_chu: "Phong Chủ",
  phongchu: "Phong Chủ",
  peak_lord: "Phong Chủ",
  chan_truyen: "Chân Truyền",
  chantruyen: "Chân Truyền",
  core: "Chân Truyền",
  core_disciple: "Chân Truyền",
  noi_mon: "Nội Môn",
  noimon: "Nội Môn",
  inner: "Nội Môn",
  inner_disciple: "Nội Môn",
  ngoai_mon: "Ngoại Môn",
  ngoaimon: "Ngoại Môn",
  outer: "Ngoại Môn",
  outer_disciple: "Ngoại Môn",
  de_tu: "Đệ Tử",
  detu: "Đệ Tử",
  disciple: "Đệ Tử",
  tap_dich: "Tạp Dịch",
  tapdich: "Tạp Dịch",
  servant: "Tạp Dịch",
  tan_tu: "Tán Tu",
  tantu: "Tán Tu",
  rogue: "Tán Tu",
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

/** Formats raw or ASCII-stripped sect ranks with crisp Vietnamese diacritics. */
export function formatSectRank(rawRank: string | null | undefined): string {
  if (rawRank === null || rawRank === undefined) return "Đệ Tử";
  const trimmed = rawRank.trim();
  if (trimmed.length === 0 || trimmed === "none") return "Tán Tu";
  const folded = foldRankKey(trimmed);
  const compact = folded.replace(/_/g, "");
  const matched = RANK_LABELS[folded] ?? RANK_LABELS[compact];
  if (matched !== undefined) return matched;
  return trimmed
    .replace(/[_.-]+/g, " ")
    .replace(/\b\w/g, (ch) => ch.toUpperCase());
}

/** Formats sect alignment codes (`chinh` / `trung` / `ma`) into crisp display labels. */
export function formatSectAlignment(raw: string | null | undefined): string {
  const key = (raw ?? "neutral").trim().toLowerCase();
  return ALIGNMENT_LABELS[key] ?? "Trung Lập";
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
    alignmentLabel: formatSectAlignment(alignment),
    specialtyEn: matched?.specialtyEn ?? "Cultivation Sect",
    specialtyVi: matched?.specialtyVi ?? "Tông Môn Tu Luyện",
  };
}
