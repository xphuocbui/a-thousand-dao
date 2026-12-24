/**
 * Accented Vietnamese sect rank formatters and Rosewood crest/banner metadata.
 *
 * Strictly zero raw `#hex` literals (uses CSS variables from `src/theme/rosewood.css`).
 */

export interface SectVisualMeta {
  readonly hanzi: string;
  readonly sealGlyph: string;
  readonly accentVar: string;
  readonly bannerUrl: string;
  readonly alignmentLabel: string;
}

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
    accentVar: "var(--ttd-amber-wood)",
    bannerUrl: "/assets/art/ui_banners/arena_sect_courtyard.png",
  },
  tung_dao: {
    hanzi: "松濤宮",
    sealGlyph: "濤",
    accentVar: "var(--ttd-jade)",
    bannerUrl: "/assets/art/ui_banners/arena_pine_ridge.png",
  },
  lac_ha: {
    hanzi: "落霞宗",
    sealGlyph: "霞",
    accentVar: "var(--ttd-foe-wood)",
    bannerUrl: "/assets/art/ui_banners/event_sect.png",
  },
  thinh_vu: {
    hanzi: "聽雨樓",
    sealGlyph: "雨",
    accentVar: "var(--ttd-cinnabar-light)",
    bannerUrl: "/assets/art/ui_banners/arc_sect_schism.png",
  },
  bang_tam: {
    hanzi: "冰心閣",
    sealGlyph: "冰",
    accentVar: "var(--ttd-player-wood)",
    bannerUrl: "/assets/art/ui_banners/arena_tribulation_sky.png",
  },
  thuy_vi: {
    hanzi: "翠微宗",
    sealGlyph: "翠",
    accentVar: "var(--ttd-jade)",
    bannerUrl: "/assets/art/ui_banners/event_spirit_vein.png",
  },
  phuong_minh: {
    hanzi: "鳳鳴宮",
    sealGlyph: "鳳",
    accentVar: "var(--ttd-brass)",
    bannerUrl: "/assets/art/ui_banners/event_sect.png",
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

/** Resolves banner imagery, Hanzi title, seal glyph, and Rosewood accent token for a sect. */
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
      ? "var(--ttd-cinnabar-light)"
      : alignNorm === "chinh" || alignNorm === "righteous"
        ? "var(--ttd-jade)"
        : "var(--ttd-brass)";
  const initialGlyph = (sectName.trim()[0] ?? "宗").toUpperCase();
  return {
    hanzi: matched?.hanzi ?? "",
    sealGlyph: matched?.sealGlyph ?? initialGlyph,
    accentVar: matched?.accentVar ?? fallbackAccent,
    bannerUrl: matched?.bannerUrl ?? "/assets/art/ui_banners/event_sect.png",
    alignmentLabel: formatSectAlignment(alignment),
  };
}
