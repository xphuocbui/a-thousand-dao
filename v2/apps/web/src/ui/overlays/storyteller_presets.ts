/**
 * Single Source of Truth (SSOT) for canonical Rust Storyteller Preset IDs matching
 * `v2/crates/sim-session/src/actions/observer.rs:11-28` (`RC508-P1-10`).
 *
 * Pure helper module (NO default export so `overlay_registry.ts` skips this file).
 */

import { uiText, type UiLang } from "../components/panel_styles.js";

export interface StorytellerPresetSpec {
  readonly preset_id: "standard" | "peaceful_dao" | "turbulent_jianghu" | "cataclysmic_chaos";
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly summaryEn: string;
  readonly summaryVi: string;
  readonly summaryZh: string;
  readonly icon: string;
}

/** Exact 4 canonical presets accepted by `VALID_STORYTELLER_PRESETS` in Rust `observer.rs`. */
export const STORYTELLER_PRESETS: readonly StorytellerPresetSpec[] = [
  {
    preset_id: "standard",
    en: "Standard",
    vi: "Cổ Điển",
    zh: "标准纪元",
    summaryEn: "Balanced cultivation chronicle pace across sects and wandering heroes.",
    summaryVi: "Nhịp biên niên sử cân bằng giữa các tông môn và tán tu.",
    summaryZh: "宗门与散修节奏均衡的修仙编年史。",
    icon: "/assets/icons/ui/medallion_world_happenings.png",
  },
  {
    preset_id: "peaceful_dao",
    en: "Peaceful Dao",
    vi: "Thái Bình Đạo",
    zh: "太平道途",
    summaryEn: "Fewer wars and gentler calamities; favors long cultivation and trade.",
    summaryVi: "Ít chiến tranh và tai kiếp hơn; thuận lợi bế quan và giao thương.",
    summaryZh: "战事与劫难较少，适宜潜修与商贸。",
    icon: "/assets/icons/ui/medallion_prosperity.png",
  },
  {
    preset_id: "turbulent_jianghu",
    en: "Turbulent Jianghu",
    vi: "Giang Hồ Loạn Thế",
    zh: "动荡江湖",
    summaryEn: "Frequent feuds, rivalries, sect wars, and dramatic breakthroughs.",
    summaryVi: "Ân oán, tranh đấu tông môn và đột phá kịch tính diễn ra thường xuyên.",
    summaryZh: "恩怨纷争、宗门征伐与突破变故频发。",
    icon: "/assets/icons/ui/medallion_battle_clash.png",
  },
  {
    preset_id: "cataclysmic_chaos",
    en: "Cataclysmic Chaos",
    vi: "Đại Kiếp Hỗn Loạn",
    zh: "浩劫混沌",
    summaryEn: "Relentless upheavals, calamities, and fierce struggles for survival.",
    summaryVi: "Biến cố dữ dội, thiên kiếp dày đặc và tranh đoạt sinh tồn khốc liệt.",
    summaryZh: "大劫频至、风云骤变，生存与道争极为惨烈。",
    icon: "/assets/icons/ui/badge_war_banner.png",
  },
];

export const STORYTELLER_PRESET_IDS: readonly string[] = STORYTELLER_PRESETS.map(
  (p) => p.preset_id,
);

const VALID_CANONICAL_SET: ReadonlySet<string> = new Set(STORYTELLER_PRESET_IDS);

/** Normalizes canonical and legacy storyteller preset aliases onto canonical Rust IDs. */
export function normalizeStorytellerPresetId(raw: string | undefined | null): StorytellerPresetSpec["preset_id"] | null {
  if (raw === undefined || raw === null) return null;
  const key = raw.trim().toLowerCase();
  if (VALID_CANONICAL_SET.has(key)) {
    return key as StorytellerPresetSpec["preset_id"];
  }
  switch (key) {
    case "classic":
    case "story":
    case "balanced":
      return "standard";
    case "peaceful":
      return "peaceful_dao";
    case "turbulent":
      return "turbulent_jianghu";
    case "chaotic":
    case "chaotic_realm":
      return "cataclysmic_chaos";
    default:
      return null;
  }
}

/** Resolves a localized display label for a storyteller preset ID (including `"sandbox"`). */
export function resolveStorytellerPresetLabel(raw: string | undefined | null, lang: UiLang): string {
  const key = raw?.trim().toLowerCase() ?? "";
  if (key === "sandbox") {
    return uiText(lang, "Sandbox", "Sandbox", "沙盒");
  }
  const canonical = normalizeStorytellerPresetId(key);
  const spec = STORYTELLER_PRESETS.find((p) => p.preset_id === canonical);
  if (spec !== undefined) {
    return uiText(lang, spec.en, spec.vi, spec.zh);
  }
  return uiText(lang, "Standard", "Cổ Điển", "标准纪元");
}
