/**
 * Pure data builders and 5-tier risk / retreat-wake helpers for `FocusComparisonModal.tsx`
 * ported from v1 `src/ui/windows/focus_comparison.gd`.
 */

import type { CharacterView, WorldSummaryView } from "@ttd/bridge-types";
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

const NO_WAKE_PREFS: RetreatWakePrefsMap = {
  quest_deadline: false,
  watched_auction: false,
  upkeep_shortfall: false,
  heart_demon: false,
  open_secret_realm: false,
  ripe_herb: false,
};

export type RetreatWakeSummary = Pick<
  WorldSummaryView,
  | "retreat_wake_on_event"
  | "retreat_wake_quest_deadline"
  | "retreat_wake_watched_auction"
  | "retreat_wake_upkeep_shortfall"
  | "retreat_wake_heart_demon"
  | "retreat_wake_open_secret_realm"
  | "retreat_wake_ripe_herb"
>;

/**
 * Reads the six per-save wake keys from the world summary, so Settings and the Season Focus modal
 * show what the simulation will apply. Keys the save has never set keep `fallback`; a save whose
 * master switch is off and has no granular key wakes on nothing.
 */
export function granularWakeFromSummary(
  summary: RetreatWakeSummary | null | undefined,
  fallback: RetreatWakePrefsMap = DEFAULT_GRANULAR_WAKE_PREFS,
): RetreatWakePrefsMap {
  if (summary === null || summary === undefined) return fallback;
  const saved: Record<RetreatWakePrefSpec["key"], boolean | null | undefined> = {
    quest_deadline: summary.retreat_wake_quest_deadline,
    watched_auction: summary.retreat_wake_watched_auction,
    upkeep_shortfall: summary.retreat_wake_upkeep_shortfall,
    heart_demon: summary.retreat_wake_heart_demon,
    open_secret_realm: summary.retreat_wake_open_secret_realm,
    ripe_herb: summary.retreat_wake_ripe_herb,
  };
  const base = summary.retreat_wake_on_event === false && Object.values(saved).every((v) => typeof v !== "boolean")
    ? NO_WAKE_PREFS
    : fallback;
  return {
    quest_deadline: saved.quest_deadline ?? base.quest_deadline,
    watched_auction: saved.watched_auction ?? base.watched_auction,
    upkeep_shortfall: saved.upkeep_shortfall ?? base.upkeep_shortfall,
    heart_demon: saved.heart_demon ?? base.heart_demon,
    open_secret_realm: saved.open_secret_realm ?? base.open_secret_realm,
    ripe_herb: saved.ripe_herb ?? base.ripe_herb,
  };
}

/** Applies the master "Wake on event" switch: the sim derives it from the six keys, so they must move together. */
export function withMasterWake(prefs: RetreatWakePrefsMap, on: boolean): RetreatWakePrefsMap {
  if (!on) return NO_WAKE_PREFS;
  return Object.values(prefs).some(Boolean) ? prefs : DEFAULT_GRANULAR_WAKE_PREFS;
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

/** Plan that replaces a cleared journey: no destination, posture or talismans survive. */
export const CLEARED_FOCUS_PLAN: StagedTurnPlan = { focusId: "cultivate", targetId: null, targetName: null, seasons: 1 };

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

/** `closed_door_efficiency` in `cultivation_realms.json`. */
export const CLOSED_DOOR_MULT = 1.2;
const MAX_PLANNED_RETREAT_SEASONS = 40;
/** `heart_demon_wake_threshold` in `session_actions.json`: seclusion is interrupted from here on. */
export const HEART_DEMON_SECLUSION_THRESHOLD = 40;

function statTotal(player: CharacterView | null, key: string): number {
  const total = player?.stats.find((s) => s.key === key)?.total ?? 0;
  return Number.isFinite(total) ? total : 0;
}

/** True when last season was already spent in closed-door seclusion at home, so entry warmup is over. */
function isAlreadySecluded(player: CharacterView | null): boolean {
  const steps = player?.stats.find((s) => s.key === "tu_vi_rate_season")?.breakdown?.steps;
  return Array.isArray(steps) && steps.some((step) => step.label_key === "closed_door");
}

/** Tu Vi gained by one season of open cultivation (without the closed-door multiplier). */
export function openCultivationRate(player: CharacterView | null): number {
  const rate = statTotal(player, "tu_vi_rate_season");
  if (rate <= 0) return 12;
  return isAlreadySecluded(player) ? rate / CLOSED_DOOR_MULT : rate;
}

export interface SeclusionProjection {
  readonly seasons: number;
  /** Gain from the same number of seasons of open cultivation. */
  readonly openGain: number;
  readonly gain: number;
  /** Seasons spent settling in at the plain rate before the multiplier applies. */
  readonly warmupSeasons: number;
  readonly atHome: boolean;
}

/**
 * Projects closed-door gain the way the season tick awards it: x1.20 only while at the cultivator's own
 * abode, and not in the first season after another activity.
 */
export function projectSeclusion(player: CharacterView | null, seasons: number, atHome: boolean): SeclusionProjection {
  const n = Math.max(1, Math.trunc(seasons));
  const rate = openCultivationRate(player);
  const warmupSeasons = atHome && !isAlreadySecluded(player) ? 1 : 0;
  const boosted = atHome ? n - warmupSeasons : 0;
  return { seasons: n, openGain: rate * n, gain: rate * (n + boosted * (CLOSED_DOOR_MULT - 1)), warmupSeasons, atHome };
}

/** Estimates closed-door seasons needed to fill the current Tu Vi bar (`focus_comparison.gd`). */
export function estimateSeasonsToBottleneck(player: CharacterView | null, atHome = true): number {
  if (player === null) return 4;
  const req = statTotal(player, "tu_vi_req");
  if (req <= 0 || player.tu_vi >= req) return 1;
  const need = req - player.tu_vi;
  const rate = openCultivationRate(player);
  if (!atHome) return Math.max(1, Math.min(MAX_PLANNED_RETREAT_SEASONS, Math.ceil(need / rate)));
  const warmupGain = isAlreadySecluded(player) ? 0 : rate;
  const warmupSeasons = warmupGain > 0 ? 1 : 0;
  const rest = Math.max(0, need - warmupGain) / (rate * CLOSED_DOOR_MULT);
  return Math.max(1, Math.min(MAX_PLANNED_RETREAT_SEASONS, warmupSeasons + Math.ceil(rest - 1e-9)));
}

export type RoutePosture = "fastest" | "safest";
type MapTile = readonly [number, number];

/** Tiles per season by realm (`travel_rules.json` `speed.road`, then `speed.flight`). */
const TRAVEL_SPEED_BY_REALM: readonly number[] = [54, 135, 200, 290, 400];
/** Straight-line tiles per road tile: roads wind, so a 54-tile road season covers about 42. */
const ROAD_DIRECTNESS = 42 / 54;
const MAX_TRAVEL_SEASONS = 12;
const SUC_DIA_SPEED_MULT = 2;
const SUC_DIA_MAX_SEASONS = 2;
const HAZARD_BY_DANGER: readonly number[] = [0.15, 0.35, 0.7, 1.2];

function clampTravelSeasons(raw: number): number {
  return Math.max(1, Math.min(MAX_TRAVEL_SEASONS, Math.ceil(raw - 1e-9)));
}

/** Approximate unrounded journey length in seasons, or `null` when either map tile is unknown. */
export function estimateTravelSeasonsRaw(params: {
  readonly from: MapTile | null | undefined;
  readonly to: MapTile | null | undefined;
  readonly realmIndex: number;
  readonly posture: RoutePosture;
}): number | null {
  const { from, to, posture } = params;
  if (from === null || from === undefined || to === null || to === undefined) return null;
  const realm = Math.max(0, Math.min(TRAVEL_SPEED_BY_REALM.length - 1, Math.trunc(params.realmIndex)));
  const speed = (TRAVEL_SPEED_BY_REALM[realm] ?? 54) * ROAD_DIRECTNESS;
  const raw = Math.hypot(to[0] - from[0], to[1] - from[1]) / speed;
  return posture === "safest" ? raw * 1.15 : raw;
}

/** Whole seasons a journey takes, with Súc Địa Phù doubling speed for its first two seasons of travel. */
export function effectiveTravelSeasons(rawSeasons: number, sucDia: boolean): number {
  if (!sucDia) return clampTravelSeasons(rawSeasons);
  const covered = SUC_DIA_MAX_SEASONS * SUC_DIA_SPEED_MULT;
  return clampTravelSeasons(Math.min(rawSeasons, covered) / SUC_DIA_SPEED_MULT + Math.max(0, rawSeasons - covered));
}

/** Per-season chance of a road ambush for a destination's danger rating (1-4). */
export function travelHazardChance(params: {
  readonly danger: number;
  readonly realmIndex: number;
  readonly posture: RoutePosture;
  readonly anThan: boolean;
}): number {
  const tier = Math.trunc(Math.max(1, Math.min(4, params.danger)));
  const base = 1 - Math.exp(-(HAZARD_BY_DANGER[tier - 1] ?? 0.15) * (params.realmIndex >= 1 ? 0.25 : 0.4));
  return Math.min(0.7, base * (params.posture === "safest" ? 0.65 : 1) * (params.anThan ? 0.5 : 1));
}

function hazardRiskTier(chance: number): FocusRiskTier {
  if (chance < 0.1) return "low";
  return chance < 0.25 ? "moderate" : "high";
}

export interface HeldTravelTalismans {
  readonly sucDia: number;
  readonly anThan: number;
}

type TalismanStackLike = {
  readonly kind: string;
  readonly template_id: string | null;
  readonly qty: number;
  readonly reserved: boolean;
  readonly consigned: boolean;
  readonly lost: boolean;
  readonly is_phu_bao: boolean;
};

const SUC_DIA_TEMPLATES: readonly string[] = ["suc_dia", "than_hanh"];
const AN_THAN_TEMPLATES: readonly string[] = ["an_than", "an_khi"];

/** Mirrors the sim's `find_travel_utility_talisman`: pattern scrolls and locked stacks are not spendable. */
function isSpendableTravelTalisman(it: TalismanStackLike, ids: readonly string[]): boolean {
  return (
    it.kind.toLowerCase() === "talisman" && it.template_id !== null && ids.includes(it.template_id) &&
    it.qty > 0 && !it.reserved && !it.consigned && !it.lost && !it.is_phu_bao
  );
}

/** Counts the travel talismans the player can actually spend on a journey. */
export function countTravelTalismans(items: readonly TalismanStackLike[]): HeldTravelTalismans {
  const count = (ids: readonly string[]): number =>
    items.filter((it) => isSpendableTravelTalisman(it, ids)).reduce((sum, it) => sum + it.qty, 0);
  return { sucDia: count(SUC_DIA_TEMPLATES), anThan: count(AN_THAN_TEMPLATES) };
}

/** Market worth of the talisman of each kind a journey would spend; 0 when none is spendable. */
export function travelTalismanValues(items: readonly (TalismanStackLike & { readonly value_lt: number })[]): HeldTravelTalismans {
  const worth = (ids: readonly string[]): number => items.find((it) => isSpendableTravelTalisman(it, ids))?.value_lt ?? 0;
  return { sucDia: worth(SUC_DIA_TEMPLATES), anThan: worth(AN_THAN_TEMPLATES) };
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
  /** Whether the cultivator is standing at their own abode; the closed-door bonus needs it. */
  readonly atHome?: boolean;
  readonly routePosture?: RoutePosture;
  /** Destination danger rating; omit while unknown. */
  readonly targetDanger?: number | null;
  /** Market worth of each talisman to be spent, for the cost chip. */
  readonly talismanValues?: HeldTravelTalismans;
}): readonly FocusComparisonOption[] {
  const { lang, player, targetPlaceId, targetPlaceName, travelSeasons, retreatSeasons, sucDia, anThan, hasAbode } = params;
  const atHome = params.atHome ?? hasAbode;
  const baseRate = openCultivationRate(player);
  const seclusion = projectSeclusion(player, retreatSeasons, atHome);
  const inSect = Boolean(player?.sect_id);
  const effTravelSeasons = effectiveTravelSeasons(travelSeasons, sucDia);
  const hazard = typeof params.targetDanger === "number"
    ? travelHazardChance({ danger: params.targetDanger, realmIndex: player?.realm_index ?? 0, posture: params.routePosture ?? "fastest", anThan })
    : null;
  const travelRisk: FocusRiskTier = hazard !== null ? hazardRiskTier(hazard) : anThan ? "low" : effTravelSeasons >= 3 ? "high" : "moderate";
  const hazardPct = hazard === null ? "" : ` · ~${Math.round(hazard * 100)}%`;
  const heartDemonHigh = (player?.tam_ma ?? 0) >= HEART_DEMON_SECLUSION_THRESHOLD;
  const hasTravelTarget = targetPlaceId !== null && targetPlaceId.length > 0;
  const alreadyAtTarget = hasTravelTarget && targetPlaceId === player?.location_id;
  const worth = params.talismanValues ?? { sucDia: 15, anThan: 12 };
  const talismanWorth = Math.round((sucDia ? worth.sucDia : 0) + (anThan ? worth.anThan : 0));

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
      subtitle: uiText(lang, "Multi-season seclusion at your abode: ×1.20 Tu Vi after a settling-in season.", "Bế quan nhiều mùa tại động phủ: ×1,20 tu vi sau một mùa nhập định.", "于自家洞府闭关多季：首季入定，其后修为 ×1.20。"),
      gainText: `+${Math.round(seclusion.gain)} ${uiText(lang, "Tu Vi", "Tu vi", "修为")}`,
      stoneText: "0 LT",
      seasonText: uiText(lang, `${retreatSeasons} season${retreatSeasons === 1 ? "" : "s"}`, `${retreatSeasons} mùa`, `${retreatSeasons} 季`),
      lifespanText: `−${(retreatSeasons * 0.25).toFixed(2)}y`,
      riskTier: heartDemonHigh ? "high" : "low",
      riskLabel: riskTierLabel(heartDemonHigh ? "high" : "low", lang),
      enabled: true,
    },
    {
      id: "explore",
      icon: "/assets/icons/ui/bubble_explore.png",
      title: uiText(lang, "Explore Wilds", "Thám Hiểm", "外出探索"),
      subtitle: uiText(lang, "Search where you stand for herbs, relics, clues, and encounters. No cultivation this season.", "Khám phá nơi đang đứng tìm linh thảo, cơ duyên và manh mối. Mùa này không tu luyện.", "在当前所在地搜寻灵草、遗珍、线索与机缘；本季不修炼。"),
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
      stoneText: talismanWorth > 0
        ? uiText(lang, `Spends talismans (~${talismanWorth} LT)`, `Dùng phù (~${talismanWorth} LT)`, `消耗符箓（约 ${talismanWorth} 灵石）`)
        : "0 LT",
      seasonText: uiText(lang, `~${effTravelSeasons} season${effTravelSeasons === 1 ? "" : "s"}`, `~${effTravelSeasons} mùa`, `约 ${effTravelSeasons} 季`),
      lifespanText: `−${(effTravelSeasons * 0.25).toFixed(2)}y`,
      riskTier: travelRisk,
      riskLabel: `${riskTierLabel(travelRisk, lang)}${hazardPct}`,
      enabled: hasTravelTarget && !alreadyAtTarget,
      ...(alreadyAtTarget
        ? { disabledReason: uiText(lang, "Already at this location.", "Bạn đang ở địa điểm này.", "你已身处此地。") }
        : hasTravelTarget
          ? {}
          : { disabledReason: uiText(lang, "No destination staged yet. Choose a place from Places or map right-click.", "Chưa chọn địa điểm đích.", "尚未指定目的地。") }),
    },
    {
      id: "draw_talisman",
      icon: "/assets/icons/symbols/sym_talisman.png",
      title: uiText(lang, "Draw Talismans", "Họa Phù", "绘制符箓"),
      subtitle: uiText(lang, "Spend the season inscribing talismans from known patterns.", "Dành trọn mùa vẽ phù lục từ đồ phổ đã học.", "耗费本季依已学符图绘制符箓。"),
      gainText: uiText(lang, "+Talismans · Craft XP", "+Phù lục · Kinh nghiệm", "+符箓 · 技艺经验"),
      stoneText: uiText(lang, "Ink & paper", "Vật liệu phù", "符纸灵墨"),
      seasonText: uiText(lang, "1 season", "1 mùa", "1 季"),
      lifespanText: "−0.25y",
      riskTier: "safe",
      riskLabel: riskTierLabel("safe", lang),
      enabled: false,
      disabledReason: uiText(lang, "Choose which pattern to inscribe in the Talismans window; it spends the season there.", "Hãy chọn đồ phổ cần vẽ trong cửa sổ Phù Lục; mùa sẽ trôi khi vẽ tại đó.", "请在符箓窗口选择要绘制的符图，并于该处耗费本季。"),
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
      enabled: false,
      disabledReason: hasAbode
        ? uiText(lang, "Choose the herb plot to wait for in the Cave Abode window.", "Hãy chọn linh điền cần chờ trong cửa sổ Động Phủ.", "请在洞府窗口选择要等待成熟的灵田。")
        : uiText(lang, "Requires owning a Cave Abode with spirit fields.", "Cần sở hữu Động Phủ có linh điền.", "需要拥有带灵田的洞府。"),
    },
  ];
}
