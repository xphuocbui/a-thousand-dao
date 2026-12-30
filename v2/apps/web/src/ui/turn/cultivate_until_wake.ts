/**
 * "Cultivate until something matters" (`T-058`): preset lengths, the wire commands and the wording of
 * the server's stop receipt. Pure, except that `runCultivateLoop` posts through the function it is given.
 */

import type { Command, TurnLoopReceiptDto, WireReply } from "@ttd/bridge-types";
import { formatNum, uiText, type UiLang } from "../components/panel_styles.js";
import type { FocusComparisonOption, RetreatWakePrefsMap } from "../overlays/focus_comparison_helpers.js";

/** `cultivate.max_seasons_per_command` in `session_actions.json`: the longest single run. */
export const CULTIVATE_MAX_SEASONS = 40;

/** Target the simulation reads as "cultivate until a wake stop". */
export const OPEN_CULTIVATE_TARGET = "until_something_matters";

export type CultivatePresetId = "one" | "year" | "three_years" | "until_wake";

export interface CultivatePreset {
  readonly id: CultivatePresetId;
  /** Seasons asked for; 0 runs until a wake stop or the 40-season limit. */
  readonly count: number;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}

export const CULTIVATE_PRESETS: readonly CultivatePreset[] = [
  { id: "one", count: 1, en: "1 season", vi: "1 mùa", zh: "1 季" },
  { id: "year", count: 4, en: "1 year", vi: "1 năm", zh: "1 年" },
  { id: "three_years", count: 12, en: "3 years", vi: "3 năm", zh: "3 年" },
  { id: "until_wake", count: 0, en: "Until Bottleneck / Wake", vi: "Đến Bình Cảnh / Có Biến", zh: "至瓶颈 / 有变" },
];

/** Looks a preset up; every id in the union is listed above. */
export function cultivatePreset(id: CultivatePresetId): CultivatePreset {
  return CULTIVATE_PRESETS.find((p) => p.id === id) ?? { id: "one", count: 1, en: "1 season", vi: "1 mùa", zh: "1 季" };
}

export interface CultivateStopSpec {
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}

/** Stops the simulation always applies to open cultivation; the wire has no switch for them. */
export const ALWAYS_ON_STOPS: readonly CultivateStopSpec[] = [
  { id: "breakthrough_bottleneck", en: "Bottleneck", vi: "Bình cảnh", zh: "瓶颈" },
  { id: "critical_health", en: "Low health or injury", vi: "Nguy kịch, thương tích", zh: "重伤或气血过低" },
  { id: "low_lifespan", en: "Low lifespan", vi: "Thọ nguyên sắp cạn", zh: "寿元将尽" },
  { id: "known_death", en: "Death of someone you know", vi: "Người quen qua đời", zh: "相识之人亡故" },
  { id: "modal_blocker", en: "An event needs your choice", vi: "Sự kiện chờ quyết định", zh: "事件待你抉择" },
];

/** Saves the six switchable wake stops; the season cap belongs to herb-waiting retreats and is kept as saved. */
export function buildWakePrefsCommand(
  prefs: RetreatWakePrefsMap,
  saved: { readonly retreat_wake_on_season_cap?: boolean; readonly retreat_max_seasons?: number } | null | undefined,
): Command {
  return {
    kind: "set_retreat_wake_prefs",
    wake_on_event: Object.values(prefs).some(Boolean),
    wake_on_season_cap: saved?.retreat_wake_on_season_cap ?? true,
    max_seasons: saved?.retreat_max_seasons ?? 20,
    wake_quest_deadline: prefs.quest_deadline,
    wake_watched_auction: prefs.watched_auction,
    wake_upkeep_shortfall: prefs.upkeep_shortfall,
    wake_heart_demon: prefs.heart_demon,
    wake_open_secret_realm: prefs.open_secret_realm,
    wake_ripe_herb: prefs.ripe_herb,
  };
}

/** Multi-season open cultivation. Verb `cultivate`, never `closed_door`, so random events stay on. */
export function buildCultivateLoopCommand(preset: CultivatePreset): Command {
  return { kind: "run_turn_verb", verb: { kind: "cultivate" }, count: preset.count, target_id: OPEN_CULTIVATE_TARGET };
}

export type CultivateLoopOutcome =
  | { readonly ok: true; readonly receipt: TurnLoopReceiptDto }
  | { readonly ok: false; readonly message: string; readonly errorCode: string | null };

function readFailure(reply: WireReply): CultivateLoopOutcome | null {
  if (reply.kind === "error") return { ok: false, message: reply.error.message, errorCode: reply.error.code };
  if (reply.kind === "sim_fault") return { ok: false, message: reply.reason, errorCode: "sim_fault" };
  return null;
}

/** Saves the wake stops, runs the loop once and returns the server's receipt. Stops at the first refusal. */
export async function runCultivateLoop(
  post: (command: Command) => Promise<WireReply>,
  preset: CultivatePreset,
  wakePrefsCommand: Command,
): Promise<CultivateLoopOutcome> {
  try {
    const saved = readFailure(await post(wakePrefsCommand));
    if (saved !== null) return saved;
    const reply = await post(buildCultivateLoopCommand(preset));
    const failed = readFailure(reply);
    if (failed !== null) return failed;
    if (reply.kind !== "season_report" || !reply.turn_receipt) {
      return { ok: false, message: "The simulation sent no receipt for this run.", errorCode: null };
    }
    return { ok: true, receipt: reply.turn_receipt };
  } catch (err: unknown) {
    return { ok: false, message: err instanceof Error ? err.message : String(err), errorCode: null };
  }
}

/** Seasons as "3 seasons (0.75 years)" style text. */
export function formatSeasonsElapsed(seasons: number, lang: UiLang): string {
  const years = formatNum(seasons / 4, 2, lang);
  const base = uiText(lang, `${seasons} season${seasons === 1 ? "" : "s"}`, `${seasons} mùa`, `${seasons} 季`);
  if (seasons < 4) return base;
  return `${base} (${uiText(lang, `${years} year${seasons === 4 ? "" : "s"}`, `${years} năm`, `${years} 年`)})`;
}

/** What is waiting on the player, by the server's blocker code. */
export function blockerLabel(kind: string | null | undefined, lang: UiLang): string {
  switch (kind ?? "") {
    case "perk_waiting": return uiText(lang, "a perk to choose", "một cơ duyên chờ chọn", "机缘待选");
    case "glimpse_waiting": return uiText(lang, "a glimpse of the Way", "một thoáng ngộ Đạo", "悟道之机");
    case "tribulation_reward_waiting": return uiText(lang, "a tribulation reward", "phần thưởng thiên kiếp", "天劫赐福");
    case "mercy_waiting": return uiText(lang, "a defeated foe's fate", "số phận kẻ bại trận", "败敌的处置");
    default: return uiText(lang, "an event", "một sự kiện", "一桩事件");
  }
}

export type ReceiptTone = "good" | "attention" | "grave";

export interface ReceiptView {
  readonly reason: string;
  readonly tone: ReceiptTone;
  /** Window that deals with the stop, when there is one. */
  readonly action: { readonly label: string; readonly window: string; readonly section: string } | null;
}

/** Localized reading of a stop receipt; the wire summary is English only. */
export function describeReceipt(receipt: TurnLoopReceiptDto, realmIndex: number, lang: UiLang): ReceiptView {
  const act = (en: string, vi: string, zh: string, window: string, section = ""): ReceiptView["action"] =>
    ({ label: uiText(lang, en, vi, zh), window, section });
  switch (receipt.stop_reason) {
    case "completed":
      return { tone: "good", action: null, reason: receipt.seasons_elapsed >= CULTIVATE_MAX_SEASONS
        ? uiText(lang, "You reached the longest single run. Nothing interrupted you.", "Đã đạt giới hạn một lần tu luyện. Không có gì gián đoạn.", "已达单次修炼上限，期间无事打扰。")
        : uiText(lang, "The time you set has passed. Nothing interrupted you.", "Đã hết thời gian định trước. Không có gì gián đoạn.", "预定时日已满，期间无事打扰。") };
    case "breakthrough_bottleneck":
      return {
        tone: "good",
        reason: uiText(lang, "You reached a bottleneck. A breakthrough is the way forward.", "Đã chạm bình cảnh. Muốn tiến thêm phải đột phá.", "已至瓶颈，唯有突破方能精进。"),
        action: realmIndex >= 2
          ? act("Prepare Tribulation", "Chuẩn Bị Độ Kiếp", "准备渡劫", "tribulation")
          : act("Go to Breakthrough", "Tới Đột Phá", "前往突破", "character", "overview"),
      };
    case "critical_health":
      return { tone: "grave", reason: uiText(lang, "You are injured or your health is low.", "Bạn bị thương hoặc khí huyết xuống thấp.", "你已受伤，或气血过低。"), action: act("Tend Wounds", "Trị Thương", "疗伤", "character", "overview") };
    case "low_lifespan":
      return { tone: "grave", reason: uiText(lang, "Your lifespan is running out.", "Thọ nguyên sắp cạn.", "寿元将尽。"), action: act("Open Character", "Mở Nhân Vật", "查看角色", "character", "overview") };
    case "ripe_herb":
      return { tone: "good", reason: uiText(lang, "A spirit herb is ripe to harvest.", "Linh thảo đã chín, có thể thu hoạch.", "灵草已熟，可以采收。"), action: act("Go to Spirit Fields", "Tới Linh Điền", "前往灵田", "abode") };
    case "known_death":
      return { tone: "grave", reason: uiText(lang, "Someone you know has died.", "Một người quen đã qua đời.", "相识之人已亡故。"), action: act("Read the News", "Xem Tin Tức", "查看消息", "news") };
    case "quest_deadline":
      return { tone: "attention", reason: uiText(lang, "A quest deadline is near.", "Nhiệm vụ sắp hết hạn.", "任务期限将至。"), action: act("Open Quests", "Mở Nhiệm Vụ", "查看任务", "quests") };
    case "heart_demon":
      return { tone: "attention", reason: uiText(lang, "Your Heart Demon is stirring.", "Tâm ma đang trỗi dậy.", "心魔躁动。"), action: act("Calm Heart Demon", "Trấn Tâm Ma", "平复心魔", "character", "overview") };
    case "watched_auction":
      return { tone: "attention", reason: uiText(lang, "An auction you watch is open.", "Phiên đấu giá bạn theo dõi đã mở.", "你关注的拍卖已开场。"), action: act("Open Auctions", "Mở Đấu Giá", "前往拍卖", "auction") };
    case "upkeep_shortfall":
      return { tone: "attention", reason: uiText(lang, "You could not pay your abode's upkeep.", "Không đủ linh thạch duy trì động phủ.", "洞府维护费用不足。"), action: act("Open Cave Abode", "Mở Động Phủ", "前往洞府", "abode") };
    case "open_secret_realm":
      return { tone: "good", reason: uiText(lang, "A secret realm has opened.", "Một bí cảnh đã mở.", "有秘境开启。"), action: act("Open Places", "Mở Địa Danh", "查看地点", "places") };
    case "life_over":
      return { tone: "grave", reason: uiText(lang, "Your life has ended.", "Cuộc đời đã khép lại.", "此生已尽。"), action: null };
    case "modal_blocker": {
      const what = blockerLabel(receipt.blocker_kind, lang);
      // These two open a full screen under the modal; every other choice is a dialogue on top of it.
      const action = receipt.blocker_kind === "glimpse_waiting"
        ? act("Open Đạo Đồ → The Way", "Mở Đạo Đồ → Đại Đạo", "打开道图 → 大道", "dao_do", "the_way")
        : receipt.blocker_kind === "tribulation_reward_waiting"
          ? act("Open Tribulation", "Mở Thiên Kiếp", "打开天劫", "tribulation")
          : null;
      return { tone: "attention", action, reason: uiText(lang, `Stopped for your decision: ${what}.`, `Dừng lại chờ bạn quyết định: ${what}.`, `因需你抉择而停：${what}。`) };
    }
    default:
      return { tone: "attention", reason: receipt.summary, action: null };
  }
}

/** Rewrites the Cultivate card's chips for a multi-season preset. */
export function withCultivatePreset(option: FocusComparisonOption, preset: CultivatePreset, tuViPerSeason: number, lang: UiLang): FocusComparisonOption {
  if (option.id !== "cultivate" || preset.count === 1) return option;
  const rate = Math.round(tuViPerSeason);
  const tuVi = uiText(lang, "Tu Vi", "Tu vi", "修为");
  if (preset.count === 0) {
    return {
      ...option,
      gainText: uiText(lang, `+${rate} ${tuVi} each season`, `+${rate} ${tuVi} mỗi mùa`, `每季 +${rate} ${tuVi}`),
      seasonText: uiText(lang, `Up to ${CULTIVATE_MAX_SEASONS} seasons`, `Tối đa ${CULTIVATE_MAX_SEASONS} mùa`, `至多 ${CULTIVATE_MAX_SEASONS} 季`),
      lifespanText: uiText(lang, "−0.25y each season", "−0,25 năm mỗi mùa", "每季 −0.25年"),
    };
  }
  return {
    ...option,
    gainText: `~+${formatNum(tuViPerSeason * preset.count, 0, lang)} ${tuVi}`,
    seasonText: uiText(lang, `Up to ${preset.count} seasons`, `Tối đa ${preset.count} mùa`, `至多 ${preset.count} 季`),
    lifespanText: uiText(lang, `Up to −${preset.count / 4}y`, `Tối đa −${preset.count / 4} năm`, `至多 −${preset.count / 4}年`),
  };
}
