/**
 * Pure data builders and 5-tier risk / retreat-wake helpers for `FocusComparisonModal.tsx`
 * ported from v1 `src/ui/windows/focus_comparison.gd`.
 */

import type { CharacterView } from "@ttd/bridge-types";
import { uiText, type UiLang } from "../components/panel_styles.js";

export type FocusRiskTier = "safe" | "low" | "moderate" | "high" | "lethal";

export interface RetreatWakePrefSpec {
  readonly key:
    | "quest_deadline"
    | "watched_auction"
    | "upkeep_shortfall"
    | "heart_demon"
    | "open_secret_realm"
    | "ripe_herb";
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly defaultOn: boolean;
}

/** Exact v1 6-key `RETREAT_WAKE_PREF_SPECS` (`focus_comparison.gd:46-54`). */
export const RETREAT_WAKE_PREF_SPECS: readonly RetreatWakePrefSpec[] = [
  { key: "quest_deadline", en: "Quest deadlines", vi: "Hạn chót nhiệm vụ", zh: "任务截止期限", defaultOn: true },
  { key: "watched_auction", en: "Watched auctions", vi: "Đấu giá đang theo dõi", zh: "关注的拍卖会", defaultOn: true },
  { key: "upkeep_shortfall", en: "Upkeep shortfall", vi: "Thiếu phí duy trì động phủ", zh: "洞府维护费不足", defaultOn: true },
  { key: "heart_demon", en: "Heart demon risk", vi: "Nguy cơ tâm ma", zh: "心魔风险", defaultOn: true },
  { key: "open_secret_realm", en: "Secret realm opens", vi: "Bí cảnh mở cửa", zh: "秘境开启", defaultOn: false },
  { key: "ripe_herb", en: "Spirit herbs ripen", vi: "Linh thảo chín muồi", zh: "灵草成熟", defaultOn: true },
];

export type RetreatWakePrefsMap = Readonly<Record<RetreatWakePrefSpec["key"], boolean>>;

export const DEFAULT_GRANULAR_WAKE_PREFS: RetreatWakePrefsMap = {
  quest_deadline: true,
  watched_auction: true,
  upkeep_shortfall: true,
  heart_demon: true,
  open_secret_realm: false,
  ripe_herb: true,
};

const WAKE_PREFS_STORAGE_KEY = "ttd2_retreat_wake_prefs_6k_v1";

export function readGranularWakePrefs(): RetreatWakePrefsMap {
  if (typeof window === "undefined") return DEFAULT_GRANULAR_WAKE_PREFS;
  try {
    const raw = window.localStorage.getItem(WAKE_PREFS_STORAGE_KEY);
    if (raw === null) return DEFAULT_GRANULAR_WAKE_PREFS;
    const parsed = JSON.parse(raw) as Partial<Record<RetreatWakePrefSpec["key"], unknown>>;
    return {
      quest_deadline: typeof parsed.quest_deadline === "boolean" ? parsed.quest_deadline : true,
      watched_auction: typeof parsed.watched_auction === "boolean" ? parsed.watched_auction : true,
      upkeep_shortfall: typeof parsed.upkeep_shortfall === "boolean" ? parsed.upkeep_shortfall : true,
      heart_demon: typeof parsed.heart_demon === "boolean" ? parsed.heart_demon : true,
      open_secret_realm: typeof parsed.open_secret_realm === "boolean" ? parsed.open_secret_realm : false,
      ripe_herb: typeof parsed.ripe_herb === "boolean" ? parsed.ripe_herb : true,
    };
  } catch {
    return DEFAULT_GRANULAR_WAKE_PREFS;
  }
}

export function saveGranularWakePrefs(prefs: RetreatWakePrefsMap): void {
  if (typeof window === "undefined") return;
  try {
    window.localStorage.setItem(WAKE_PREFS_STORAGE_KEY, JSON.stringify(prefs));
  } catch {
    // Ignore storage denial.
  }
}

export interface StagedTurnPlan {
  readonly focusId: string;
  readonly targetId: string | null;
  readonly targetName: string | null;
  readonly seasons: number;
  readonly routePosture?: "fastest" | "safest";
  readonly travelTalismans?: { readonly suc_dia: boolean; readonly an_than: boolean };
  readonly wakePrefs?: RetreatWakePrefsMap;
}

export interface FocusComparisonOption {
  readonly id: string;
  readonly icon: string;
  readonly title: string;
  readonly subtitle: string;
  readonly gainText: string;
  readonly stoneText: string;
  readonly seasonText: string;
  readonly lifespanText: string;
  readonly riskTier: FocusRiskTier;
  readonly riskLabel: string;
  readonly enabled: boolean;
  readonly disabledReason?: string;
}

export interface FocusComparisonPayload {
  readonly preselectId?: string;
  readonly currentFocusId?: string;
  readonly targetPlaceId?: string | null;
  readonly targetPlaceName?: string | null;
  readonly travelSeasons?: number;
  readonly routePosture?: "fastest" | "safest";
  readonly checkFocusReason?: string;
  readonly hasAbode?: boolean;
  readonly onConfirm?: (plan: StagedTurnPlan) => void;
}

export function riskTierLabel(tier: FocusRiskTier, lang: UiLang): string {
  switch (tier) {
    case "safe": return uiText(lang, "Safe", "An toàn", "安全");
    case "low": return uiText(lang, "Low Risk", "Nguy cơ thấp", "低风险");
    case "moderate": return uiText(lang, "Moderate Risk", "Nguy cơ vừa", "中等风险");
    case "high": return uiText(lang, "High Risk", "Nguy cơ cao", "高风险");
    case "lethal": return uiText(lang, "Lethal Risk", "Nguy cơ tử vong", "致命风险");
  }
}

/** Estimates seasons needed to reach the next breakthrough bottleneck (`focus_comparison.gd`). */
export function estimateSeasonsToBottleneck(player: CharacterView | null): number {
  if (player === null) return 4;
  const req = player.stats.find((s) => s.key === "tu_vi_req")?.total ?? 0;
  const rate = player.stats.find((s) => s.key === "tu_vi_rate_season")?.total ?? 0;
  if (req <= 0 || player.tu_vi >= req) return 1;
  const effectiveRate = rate > 0 ? rate * 1.25 : 15;
  return Math.max(1, Math.min(40, Math.ceil((req - player.tu_vi) / effectiveRate)));
}

/** Computes seasonal comparison cards matching v1 `focus_comparison.gd` chips & guard rails. */
export function buildFocusComparisonOptions(params: {
  readonly lang: UiLang;
  readonly player: CharacterView | null;
  readonly targetPlaceId: string | null;
  readonly targetPlaceName: string | null;
  readonly travelSeasons: number;
  readonly retreatSeasons: number;
  readonly sucDia: boolean;
  readonly anThan: boolean;
  readonly hasAbode: boolean;
}): readonly FocusComparisonOption[] {
  const { lang, player, targetPlaceId, targetPlaceName, travelSeasons, retreatSeasons, sucDia, anThan, hasAbode } = params;
  const baseRate = player?.stats.find((s) => s.key === "tu_vi_rate_season")?.total ?? 12;
  const inSect = Boolean(player?.sect_id);
  const effTravelSeasons = Math.max(1, sucDia ? Math.ceil(travelSeasons * 0.65) : travelSeasons);
  const travelRisk: FocusRiskTier = anThan ? "low" : effTravelSeasons >= 3 ? "high" : "moderate";
  const heartDemonHigh = (player?.tam_ma ?? 0) >= 60;
  const hasTravelTarget = targetPlaceId !== null && targetPlaceId.length > 0;
  const stoneFee = (sucDia ? 15 : 0) + (anThan ? 12 : 0);

  return [
    {
      id: "cultivate",
      icon: "/assets/icons/hud/res_cultivation.png",
      title: uiText(lang, "Cultivate", "Tu Luyện", "常规修炼"),
      subtitle: uiText(lang, "Steady qi refinement while staying alert to local happenings.", "Hấp thu linh khí ổn định, vẫn giữ liên hệ ngoại giới.", "稳步吐纳灵气，同时留意周边动静。"),
      gainText: `+${Math.round(baseRate)} ${uiText(lang, "Tu Vi", "Tu vi", "修为")}`,
      stoneText: "0 LT",
      seasonText: uiText(lang, "1 season", "1 mùa", "1 季"),
      lifespanText: "−0.25y",
      riskTier: "safe",
      riskLabel: riskTierLabel("safe", lang),
      enabled: true,
    },
    {
      id: "closed_door",
      icon: "/assets/icons/ui/win_abode.png",
      title: uiText(lang, "Closed-Door Retreat", "Bế Quan Tu Luyện", "闭关苦修"),
      subtitle: uiText(lang, "Multi-season deep seclusion with accelerated cultivation gain.", "Bế quan nhiều mùa tăng tốc độ tích lũy tu vi.", "连续多季深度闭关，显著提升修为进境。"),
      gainText: `+${Math.round(baseRate * 1.25 * retreatSeasons)} ${uiText(lang, "Tu Vi", "Tu vi", "修为")}`,
      stoneText: "0 LT",
      seasonText: uiText(lang, `${retreatSeasons} seasons`, `${retreatSeasons} mùa`, `${retreatSeasons} 季`),
      lifespanText: `−${(retreatSeasons * 0.25).toFixed(2)}y`,
      riskTier: heartDemonHigh ? "high" : "low",
      riskLabel: riskTierLabel(heartDemonHigh ? "high" : "low", lang),
      enabled: true,
    },
    {
      id: "explore",
      icon: "/assets/icons/ui/bubble_explore.png",
      title: uiText(lang, "Explore Wilds", "Thám Hiểm", "外出探索"),
      subtitle: uiText(lang, "Search surrounding valleys for herbs, relics, clues, and encounters.", "Khám phá vùng phụ cận tìm linh thảo, cơ duyên và manh mối.", "搜寻周边山野灵草、遗珍、线索与机缘。"),
      gainText: uiText(lang, "Clues · Loot · Encounters", "Manh mối · Kỳ duyên", "线索 · 机缘 · 宝物"),
      stoneText: "0 LT",
      seasonText: uiText(lang, "1 season", "1 mùa", "1 季"),
      lifespanText: "−0.25y",
      riskTier: "moderate",
      riskLabel: riskTierLabel("moderate", lang),
      enabled: true,
    },
    {
      id: "mission",
      icon: "/assets/icons/ui/win_quests.png",
      title: uiText(lang, "Sect / Errand Mission", "Nhiệm Vụ / Lịch Luyện", "宗门历练"),
      subtitle: uiText(lang, "Earn spirit stones and sect contribution through duties.", "Kiếm linh thạch và cống hiến tông môn qua công vụ.", "完成历练与差事以获取灵石与宗门贡献。"),
      gainText: inSect
        ? uiText(lang, "+Contribution · +LT", "+Cống hiến · +LT", "+贡献 · +灵石")
        : uiText(lang, "+Spirit Stones", "+Linh thạch", "+灵石"),
      stoneText: "0 LT",
      seasonText: uiText(lang, "1 season", "1 mùa", "1 季"),
      lifespanText: "−0.25y",
      riskTier: "low",
      riskLabel: riskTierLabel("low", lang),
      enabled: true,
    },
    {
      id: "travel",
      icon: "/assets/icons/symbols/sym_travel.png",
      title: hasTravelTarget
        ? uiText(lang, `Travel → ${targetPlaceName ?? targetPlaceId}`, `Di chuyển → ${targetPlaceName ?? targetPlaceId}`, `前往 → ${targetPlaceName ?? targetPlaceId}`)
        : uiText(lang, "Travel to Destination", "Di Chuyển Địa Điểm", "启程远行"),
      subtitle: hasTravelTarget
        ? uiText(lang, "Stage journey for End Turn; toggle utility talismans below.", "Lên kế hoạch hành trình cho Kết Thúc Mùa; có thể dùng phù trợ.", "安排本季行程并于结束本季时启程，可选用辅助符箓。")
        : uiText(lang, "Pick a destination in Places or via map right-click first.", "Chọn đích đến trong Địa Danh hoặc nhấp phải bản đồ trước.", "请先在地点名录或地图右键中选择目的地。"),
      gainText: hasTravelTarget
        ? uiText(lang, `Arrive at ${targetPlaceName ?? targetPlaceId}`, `Đến ${targetPlaceName ?? targetPlaceId}`, `抵达 ${targetPlaceName ?? targetPlaceId}`)
        : "—",
      stoneText: stoneFee > 0 ? `−${stoneFee} LT` : "0 LT",
      seasonText: uiText(lang, `${effTravelSeasons} season${effTravelSeasons === 1 ? "" : "s"}`, `${effTravelSeasons} mùa`, `${effTravelSeasons} 季`),
      lifespanText: `−${(effTravelSeasons * 0.25).toFixed(2)}y`,
      riskTier: travelRisk,
      riskLabel: riskTierLabel(travelRisk, lang),
      enabled: hasTravelTarget,
      ...(hasTravelTarget
        ? {}
        : { disabledReason: uiText(lang, "No destination staged yet. Choose a place from Places or map right-click.", "Chưa chọn địa điểm đích.", "尚未指定目的地。") }),
    },
    {
      id: "draw_talisman",
      icon: "/assets/icons/ui/win_talismans.png",
      title: uiText(lang, "Draw Talismans", "Họa Phù", "绘制符箓"),
      subtitle: uiText(lang, "Spend the season inscribing talismans from known patterns.", "Dành trọn mùa vẽ phù lục từ đồ phổ đã học.", "耗费本季依已学符图绘制符箓。"),
      gainText: uiText(lang, "+Talismans · Craft XP", "+Phù lục · Kinh nghiệm", "+符箓 · 技艺经验"),
      stoneText: uiText(lang, "Ink & paper", "Vật liệu phù", "符纸灵墨"),
      seasonText: uiText(lang, "1 season", "1 mùa", "1 季"),
      lifespanText: "−0.25y",
      riskTier: "safe",
      riskLabel: riskTierLabel("safe", lang),
      enabled: true,
    },
    {
      id: "retreat_until_ripe",
      icon: "/assets/icons/buildings/spirit_fields.png",
      title: uiText(lang, "Retreat Until Herbs Ripe", "Bế Quan Chờ Thảo Chín", "闭关待草成熟"),
      subtitle: uiText(lang, "Cultivate in seclusion until a spirit field plot matures.", "Bế quan tu luyện cho tới khi linh điền có dược thảo chín.", "闭关修行直至灵田药草成熟可采。"),
      gainText: uiText(lang, "Cultivation + Harvest", "Tu vi + Thu hoạch", "修为 + 灵草收成"),
      stoneText: "0 LT",
      seasonText: uiText(lang, "Auto", "Tự động", "自动"),
      lifespanText: uiText(lang, "Varies", "Tùy thời gian", "视灵草周期"),
      riskTier: "safe",
      riskLabel: riskTierLabel("safe", lang),
      enabled: hasAbode,
      ...(hasAbode
        ? {}
        : { disabledReason: uiText(lang, "Requires owning a Cave Abode with spirit fields.", "Cần sở hữu Động Phủ có linh điền.", "需要拥有带灵田的洞府。") }),
    },
  ];
}
