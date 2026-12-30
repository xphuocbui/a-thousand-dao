/**
 * Verified painted chapter/entry icon resolvers, canonical Eleven Scrolls catalog,
 * and per-book `Effect:` descriptions for Heavenly Codex (`codex/`).
 *
 * Strictly zero raw `#hex` literals, zero excluded `dao_do/_src` URLs.
 */

import type { CodexEntryDto } from "@ttd/bridge-types";
import {
  humanizeSlug,
  resolveBannerArt,
  resolveBeastIcon,
  resolveBuildingIcon,
  resolveItemIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";

export const CODEX_ICON_URL = "/assets/icons/ui/win_codex.png";
export const CODEX_EARNED_ICON = "/assets/icons/ui/achievement_earned.png";
export const CODEX_MEMORIAL_ICON = "/assets/icons/ui/badge_memorial_tablet.png";
export const CODEX_BANNER_PROJECT_URL = "/assets/illustrations/great_projects/ho_thanh_dai_tran.png";
export const CODEX_SEAL_JADE_ICON = "/assets/ui/ornaments/seal_jade.png";
export const CODEX_SEAL_VERMILION_ICON = "/assets/ui/ornaments/seal_vermilion.png";

export interface CodexScrollMeta {
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly effectEn: string;
  readonly effectVi: string;
  readonly effectZh: string;
}

/** Canonical v1 Eleven Scrolls order (`codex_window.gd:325-389`). */
export const CODEX_ELEVEN_SCROLLS: readonly CodexScrollMeta[] = [
  {
    id: "recipes",
    en: "Recipes",
    vi: "Đan phương",
    zh: "丹方",
    effectEn: "Known recipes appear in the craft list from day one; seen recipes record ingredients without unlocking the craft.",
    effectVi: "Đan phương đã biết hiện sẵn trong danh sách luyện; đan phương đã thấy chỉ ghi nhận nguyên liệu.",
    effectZh: "已习得丹方可自开局直接炼制；已见丹方仅记录药材线索。",
  },
  {
    id: "variants",
    en: "Spirit Roots",
    vi: "Biến dị linh căn",
    zh: "变异灵根",
    effectEn: "Records awakened mutated and rare spirit roots discovered across playthroughs.",
    effectVi: "Ghi chép các biến dị linh căn hiếm từng khai mở qua các kiếp.",
    effectZh: "记录历世所见的变异与稀有灵根。",
  },
  {
    id: "secrets",
    en: "Secrets",
    vi: "Bí ẩn",
    zh: "秘闻",
    effectEn: "Chronicles hidden ruins, forbidden realms, and veiled rumours uncovered in exploration.",
    effectVi: "Ghi chép bí cảnh, di tích cổ và truyền ngôn ẩn giấu tìm được khi du ngoạn.",
    effectZh: "记载游历中探明的隐秘遗迹与古老传闻。",
  },
  {
    id: "cast",
    en: "Notable Figures",
    vi: "Nhân vật",
    zh: "人物志",
    effectEn: "Remembers notable cultivators and legendary figures encountered across lifetimes.",
    effectVi: "Lưu danh những cao thủ và nhân vật kỳ tài từng gặp qua các đời.",
    effectZh: "铭记历世结识的名宿与天骄人物。",
  },
  {
    id: "history",
    en: "World History",
    vi: "Sử ký",
    zh: "史记",
    effectEn: "Preserves era transitions, major wars, and continental turning points witnessed.",
    effectVi: "Lưu giữ các thời đại, đại chiến và bước ngoặt đại lục từng chứng kiến.",
    effectZh: "保存亲历的纪元更迭、大战与天下转折。",
  },
  {
    id: "techniques",
    en: "Techniques",
    vi: "Công pháp",
    zh: "功法",
    effectEn: "Catalogues cultivation manuals and combat arts studied or witnessed in battle.",
    effectVi: "Tổng hợp công pháp tu luyện và bí kỹ từng học hoặc chứng kiến.",
    effectZh: "收录曾修习或目睹的修炼功法与神通秘术。",
  },
  {
    id: "items",
    en: "Artifacts & Items",
    vi: "Pháp bảo",
    zh: "法宝",
    effectEn: "Logs spirit weapons, robes, talismans, and ancient relics handled or appraised.",
    effectVi: "Ghi nhận pháp bảo, đạo bào, phù lục và cổ vật từng sở hữu hoặc giám định.",
    effectZh: "记载经手或鉴定的法宝、道袍、符箓与古物。",
  },
  {
    id: "beasts",
    en: "Spirit Beasts",
    vi: "Linh thú",
    zh: "灵兽",
    effectEn: "Records spirit beasts and insect colonies tamed, fought, or spotted in the wild.",
    effectVi: "Ghi chép linh thú và trùng đàn từng thu phục, giao chiến hoặc gặp ngoài hoang dã.",
    effectZh: "收录曾驯服、交战或目击的灵兽与虫群。",
  },
  {
    id: "herbs",
    en: "Spirit Flora",
    vi: "Linh thảo",
    zh: "灵草",
    effectEn: "Tracks spiritual herbs, minerals, and rare crafting materials harvested or traded.",
    effectVi: "Theo dõi linh thảo, khoáng thạch và kỳ trân từng thu hái hoặc giao dịch.",
    effectZh: "记录采集或交易过的灵草、矿石与奇珍。",
  },
  {
    id: "lives",
    en: "Past Lives",
    vi: "Tiền kiếp",
    zh: "前世",
    effectEn: "A memorial ledger of past cultivators, peak realms reached, and how each life ended.",
    effectVi: "Bia ký ghi lại các kiếp trước, cảnh giới đỉnh cao và kết cục từng đời.",
    effectZh: "铭刻历世修士的最高境界与最终结局。",
  },
  {
    id: "achievements",
    en: "Achievements",
    vi: "Thành tựu",
    zh: "成就",
    effectEn: "Profile-wide milestones and unlocked starting origins earned across playthroughs.",
    effectVi: "Các cột mốc toàn hồ sơ và xuất thân đã mở khóa qua nhiều lượt chơi.",
    effectZh: "跨周目累积的档案里程碑与已解锁出身。",
  },
];

/** Resolves a scroll metadata record (localized title + v1 `Effect:` text) for any book slug. */
export function resolveCodexScrollMeta(book: string): CodexScrollMeta {
  const low = book.trim().toLowerCase();
  const hit = CODEX_ELEVEN_SCROLLS.find((s) => s.id === low);
  if (hit !== undefined) return hit;
  const label = humanizeSlug(book);
  return {
    id: low,
    en: label,
    vi: label,
    zh: label,
    effectEn: "Profile knowledge recorded across playthroughs.",
    effectVi: "Tri thức hồ sơ được lưu giữ qua các lượt chơi.",
    effectZh: "跨周目保存的档案见闻。",
  };
}

/** Resolves a verified painted chapter icon for all 10 canonical codex books (+ Achievements). */
export function resolveCodexBookIcon(book: string): string {
  const b = book.toLowerCase();
  if (b === "recipes" || b.includes("pill") || b.includes("alch") || b.includes("dan")) {
    return "/assets/icons/items/pill_tu_khi_dan.png";
  }
  if (b === "variants" || b.includes("root")) {
    return "/assets/icons/symbols/elem_hon_don.png";
  }
  if (b === "secrets" || b.includes("secret") || b.includes("ruin")) {
    return "/assets/icons/ui/bubble_explore.png";
  }
  if (b === "cast" || b.includes("people") || b.includes("person")) {
    return "/assets/icons/ui/win_character.png";
  }
  if (b === "history" || b.includes("legend") || b.includes("era")) {
    return "/assets/icons/ui/badge_world_legends.png";
  }
  if (b === "techniques" || b.includes("tech") || b.includes("manual") || b.includes("art")) {
    return "/assets/icons/items/cong_phap_kim.png";
  }
  if (b === "items" || b.includes("artifact") || b.includes("relic")) {
    return "/assets/icons/items/artifact_phi_kiem.png";
  }
  if (b === "beasts" || b.includes("creature")) {
    return resolveBeastIcon("spirit_bird");
  }
  if (b === "herbs" || b.includes("flora") || b.includes("plant")) {
    return "/assets/icons/items/herb_ngung_khi_thao.png";
  }
  if (b === "lives" || b.includes("life") || b.includes("memorial")) {
    return "/assets/icons/ui/badge_memorial_tablet.png";
  }
  if (b === "achievements" || b.includes("achiev")) {
    return "/assets/icons/ui/achievement_earned.png";
  }
  if (b.includes("realm") || b.includes("cultiv")) return "/assets/icons/hud/res_cultivation.png";
  if (b.includes("talisman") || b.includes("seal")) return "/assets/icons/items/talisman_phu_bao.png";
  if (b.includes("insect")) return "/assets/icons/insects/bich_doc.png";
  if (b.includes("formation") || b.includes("abode") || b.includes("place")) return "/assets/icons/ui/bubble_abode.png";
  if (b.includes("building") || b.includes("project") || b.includes("wonder")) return resolveBuildingIcon("artifact_forge");
  if (b.includes("treasure") || b.includes("dao")) return "/assets/icons/items/treasure_dao_an.png";
  return "/assets/icons/ui/win_wiki.png";
}

/** Resolves a verified painted thumbnail for an individual codex entry row. */
export function resolveCodexEntryIcon(entry: Pick<CodexEntryDto, "entry_id" | "book" | "title">): string {
  const b = entry.book.toLowerCase();
  if (b.includes("beast")) return resolveBeastIcon(entry.entry_id);
  if (b.includes("place") || b.includes("formation") || b.includes("project")) {
    return resolveCodexBookIcon(entry.book);
  }
  if (b === "history" || b.includes("legend") || b.includes("era")) {
    return resolveCodexBookIcon(entry.book);
  }
  return resolveItemIcon(entry.entry_id, entry.book);
}

/** Resolves a verified origin banner illustration URL for canonical Rust & legacy origin IDs. */
export function resolveOriginBanner(originId: string, idx: number): string {
  const o = originId.toLowerCase();
  if (o === "tan_tu" || o.includes("wander") || o.includes("rogue") || o.includes("hermit") || o.includes("ruin")) {
    return resolveBannerArt("event_hermitage");
  }
  if (o === "tong_mon" || o.includes("sect")) {
    return resolveBannerArt("event_sect");
  }
  if (o === "gia_toc" || o.includes("clan") || o.includes("noble") || o.includes("family")) {
    return resolveBannerArt("arc_prodigy_rivalry");
  }
  if (o.includes("alch") || o.includes("pill")) return resolveBannerArt("event_alchemy");
  if (o.includes("market") || o.includes("merchant")) return resolveBannerArt("event_market");
  const pool = ["arc_hermit_inheritance", "arc_prodigy_rivalry", "arc_relic_scramble", "event_spirit_vein"] as const;
  return resolveBannerArt(pool[idx % pool.length]);
}

const ORIGIN_TITLES: Readonly<Record<string, { readonly en: string; readonly vi: string; readonly zh: string }>> = {
  tan_tu: { en: "Rogue Cultivator (Tán Tu)", vi: "Tán Tu", zh: "散修（Tán Tu）" },
  tong_mon: { en: "Sect Disciple (Tông Môn)", vi: "Tông Môn", zh: "宗门弟子（Tông Môn）" },
  gia_toc: { en: "Clan Heir (Gia Tộc)", vi: "Gia Tộc", zh: "世家子弟（Gia Tộc）" },
  hoang_toc: { en: "Imperial Lineage (Hoàng Tộc)", vi: "Hoàng Tộc", zh: "皇族（Hoàng Tộc）" },
  ma_dao: { en: "Demonic Path (Ma Đạo)", vi: "Ma Đạo", zh: "魔道（Ma Đạo）" },
  yeu_toc: { en: "Spirit Beast Kin (Yêu Tộc)", vi: "Yêu Tộc", zh: "妖族（Yêu Tộc）" },
  an_tu: { en: "Reclusive Hermit (Ẩn Tu)", vi: "Ẩn Tu", zh: "隐修（Ẩn Tu）" },
  thuong_gia: { en: "Merchant Guild (Thương Gia)", vi: "Thương Gia", zh: "商贾（Thương Gia）" },
};

/** Formats canonical Codex origin slugs with proper Vietnamese diacritics (`RC17-8C-06`). */
export function formatCodexOriginTitle(originId: string, lang: UiLang = "en"): string {
  const key = originId.trim().toLowerCase();
  const hit = ORIGIN_TITLES[key];
  if (hit !== undefined) return uiText(lang, hit.en, hit.vi, hit.zh);
  return humanizeSlug(originId);
}

/** True for ANY Codex entry whose fog-of-war state is `"unknown"` across all books. */
export function isUnknownCodexEntry(entry: Pick<CodexEntryDto, "state">): boolean {
  return entry.state.trim().toLowerCase() === "unknown";
}

/** Clean display title for discovered vs fog-masked unknown entries across all Codex books. */
export function formatCodexEntryDisplayTitle(
  entry: Pick<CodexEntryDto, "state" | "book" | "title">,
  lang: UiLang,
): string {
  if (!isUnknownCodexEntry(entry)) return formatCodexEntryTitle(entry, lang);
  if (entry.book.trim().toLowerCase() === "secrets") {
    return uiText(lang, "Undiscovered Secret", "Bí ẩn chưa khai mở", "未探明秘闻");
  }
  const cleanTitle = entry.title.trim();
  if (cleanTitle.length > 0 && cleanTitle !== "???") return cleanTitle;
  return uiText(lang, "Undiscovered Entry", "Ghi chép chưa khai mở", "尚未收录");
}

/** Clean preview copy for fog-masked unknown entries across all books. */
export function formatCodexEntryPreviewMarkup(
  entry: Pick<CodexEntryDto, "state" | "book" | "summary">,
  lang: UiLang,
): string {
  if (isUnknownCodexEntry(entry)) {
    if (entry.book.trim().toLowerCase() === "secrets") {
      return uiText(
        lang,
        "This chronicle secret has not been discovered yet. Explore the realm to reveal it.",
        "Bí mật này vẫn đang phong ấn. Hãy du ngoạn thế gian để khám phá.",
        "此卷秘闻尚未开启，请游历天下以探明。",
      );
    }
    return uiText(
      lang,
      "Undiscovered chronicle — explore the world and cultivate to unlock this entry.",
      "Ghi chép chưa khai mở — hãy du ngoạn thế gian và tu luyện để mở khóa mục này.",
      "尚未收录——游历天下与潜心修炼即可解锁此条目。",
    );
  }
  return entry.summary.trim().length > 0
    ? entry.summary
    : uiText(lang, "Recorded in the Heavenly Codex.", "Đã ghi chép trong Thiên Thư.", "已载入天书。");
}

const HISTORY_TITLE = /^Y(-?\d+): (\S+)$/;

/** Localized names for the `world_history.json` kinds that recur; rarer kinds keep only their year in vi/zh. */
const HISTORY_KINDS: Readonly<Record<string, readonly [vi: string, zh: string]>> = {
  tale: ["Truyền thuyết", "传说"],
  settlement: ["Lập ấp", "定居"],
  sect_founded: ["Lập tông", "立宗"],
  death: ["Vẫn lạc", "陨落"],
  disaster: ["Thiên tai", "灾劫"],
  trade: ["Giao thương", "商贸"],
  city_founded: ["Lập thành", "建城"],
  headship: ["Chưởng môn", "掌门更替"],
  city_abandoned: ["Bỏ thành", "弃城"],
  omen: ["Điềm báo", "异兆"],
  discovery: ["Phát hiện", "发现"],
  mine: ["Khoáng mạch", "矿脉"],
  siege: ["Vây thành", "围城"],
  beast: ["Yêu thú", "妖兽"],
  birth: ["Giáng sinh", "降生"],
  war_start: ["Khai chiến", "开战"],
  raid: ["Đột kích", "突袭"],
  war_end: ["Đình chiến", "休战"],
  item_made: ["Luyện bảo", "炼宝"],
  hidden: ["Bí sử", "秘史"],
  secret: ["Bí mật", "秘密"],
};

/** Display title of a discovered entry: the host titles World History `Y<year>: <kind slug>`. */
export function formatCodexEntryTitle(entry: Pick<CodexEntryDto, "book" | "title">, lang: UiLang): string {
  const hit = entry.book === "history" ? HISTORY_TITLE.exec(entry.title) : null;
  const [, year, slug] = hit ?? [];
  if (year === undefined || slug === undefined) return entry.title;
  const kind = HISTORY_KINDS[slug];
  const enKind = slug === "hidden" ? "Secret History" : humanizeSlug(slug);
  const suffix = (name: string | undefined): string => (name === undefined ? "" : ` · ${name}`);
  return uiText(lang, `Year ${year} · ${enKind}`, `Năm ${year}${suffix(kind?.[0])}`, `${year}年${suffix(kind?.[1])}`);
}
