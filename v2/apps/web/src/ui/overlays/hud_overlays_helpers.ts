/**
 * Pure projection & persistence helpers extracted from `HudOverlaysMount.tsx`
 * (keeps `HudOverlaysMount.tsx` well under 540 LOC).
 */

import type {
  CharacterView,
  Command,
  FrontendBlock,
  ObserverDashboardView,
  PendingModalView,
  WorldSummaryView,
} from "@ttd/bridge-types";
import { uiText, type UiLang } from "../components/panel_styles.js";
import { dispatchWindowCommand } from "../components/window_runtime.js";
import type { HudAlertItem } from "../hud/AlertRow.js";
import type {
  PulseFeedRow,
  SpotlightEntry,
  WatchlistEntry,
} from "../hud/ObserverHudSuite.js";
import { normalizeCastPortraitUrl } from "../hud/hud_format.js";
import type { AutoPausePresetId } from "./observer_auto_pause_presets.js";

const PULSE_STOP_WORDS: ReadonlySet<string> = new Set([
  "the", "and", "for", "with", "from", "that", "this", "into", "over", "after", "before",
  "during", "about", "under", "was", "were", "has", "have", "had", "been", "are", "its",
  "his", "her", "their", "của", "tại", "cho", "với", "một", "các", "đã", "đang", "trong",
]);

const PROPER_PHRASE_LEADING_NOISE: ReadonlySet<string> = new Set([
  "the", "a", "an", "in", "at", "on", "of", "by", "to", "for", "from", "after", "before",
  "during", "bereavement", "duel", "war", "battle", "trade", "market", "spring", "summer",
  "autumn", "winter", "year", "breaking", "alert", "news", "chronicle", "event", "arc",
]);

function normalizePulseHeadline(raw: string): string {
  return raw
    .replace(/\(\s*Y\d+[^)]*\)|\[\s*Y\d+[^\]]*\]/gi, " ")
    .toLowerCase()
    .replace(/[^\p{L}\p{N}\s]+/gu, " ")
    .replace(/\s+/g, " ")
    .trim();
}

function extractPulseEntityKeys(row: PulseFeedRow): ReadonlySet<string> {
  const keys = new Set<string>();
  if ((row.targetKind === "character" || row.targetKind === "sect") && row.targetId?.trim()) {
    keys.add(`${row.targetKind}:${row.targetId.trim().toLowerCase()}`);
  }
  for (const m of row.headline.match(/\b[ps]\d+\b/gi) ?? []) {
    const low = m.toLowerCase();
    keys.add(low.startsWith("p") ? `character:${low}` : `sect:${low}`);
  }
  return keys;
}

function extractPulseProperNames(headline: string): ReadonlySet<string> {
  const names = new Set<string>();
  const re = /\p{Lu}[\p{L}\p{M}'-]+(?:\s+\p{Lu}[\p{L}\p{M}'-]+)+/gu;
  for (let match = re.exec(headline); match !== null; match = re.exec(headline)) {
    const words = match[0].trim().split(/\s+/);
    while (words.length > 0 && PROPER_PHRASE_LEADING_NOISE.has(words[0]!.toLowerCase())) words.shift();
    if (words.length >= 2) names.add(words.join(" ").toLowerCase());
  }
  return names;
}

/** Returns true when two World Pulse rows represent the same or overlapping story (`LP-04`). */
export function arePulseRowsOverlapping(a: PulseFeedRow, b: PulseFeedRow): boolean {
  if (a.id === b.id) return true;
  const normA = normalizePulseHeadline(a.headline);
  const normB = normalizePulseHeadline(b.headline);
  if (normA.length > 0 && normA === normB) return true;
  if (normA.length >= 14 && normB.length >= 14 && (normA.includes(normB) || normB.includes(normA))) return true;
  const entitiesA = extractPulseEntityKeys(a);
  for (const k of extractPulseEntityKeys(b)) if (entitiesA.has(k)) return true;
  const namesA = extractPulseProperNames(a.headline);
  for (const n of extractPulseProperNames(b.headline)) if (namesA.has(n)) return true;
  const tokA = new Set(normA.split(" ").filter((w) => w.length >= 3 && !PULSE_STOP_WORDS.has(w)));
  const tokB = new Set(normB.split(" ").filter((w) => w.length >= 3 && !PULSE_STOP_WORDS.has(w)));
  const minLen = Math.min(tokA.size, tokB.size);
  if (minLen >= 2) {
    let shared = 0;
    for (const t of tokA) if (tokB.has(t)) shared += 1;
    if (shared >= 2 && shared / minLen >= 0.6) return true;
  }
  return false;
}

/** Partitions World Pulse feed into deduplicated `stories` (max 2) and non-overlapping `rows` (max 25). */
export function partitionPulseFeed(
  feed: readonly PulseFeedRow[],
  filter: "all" | PulseFeedRow["category"],
): { readonly stories: readonly PulseFeedRow[]; readonly rows: readonly PulseFeedRow[] } {
  const stories: PulseFeedRow[] = [];
  for (const item of feed) {
    if (item.category !== "dramas" && item.category !== "wars") continue;
    if (stories.some((existing) => arePulseRowsOverlapping(existing, item))) continue;
    stories.push(item);
    if (stories.length >= 2) break;
  }
  const filtered = filter === "all" ? feed : feed.filter((r) => r.category === filter);
  const rows: PulseFeedRow[] = [];
  for (const item of filtered) {
    if (stories.some((st) => arePulseRowsOverlapping(st, item))) continue;
    if (rows.some((existing) => arePulseRowsOverlapping(existing, item))) continue;
    rows.push(item);
    if (rows.length >= 25) break;
  }
  return { stories, rows };
}

const HINT_STORAGE_KEY = "ttd2_onboarding_hint_dismissed_v1";

export function readDismissedHint(): boolean {
  if (typeof window === "undefined") return false;
  try {
    return window.localStorage.getItem(HINT_STORAGE_KEY) === "1";
  } catch {
    return false;
  }
}

export function saveDismissedHint(): void {
  if (typeof window === "undefined") return;
  try {
    window.localStorage.setItem(HINT_STORAGE_KEY, "1");
  } catch {
    // Ignore storage denial in private/headless modes.
  }
}

export function isPersonWatchKind(kind: string): boolean {
  const norm = kind.trim().toLowerCase();
  return norm === "person" || norm === "npc";
}

export function classifyHeadline(line: string): PulseFeedRow["category"] {
  const low = line.toLowerCase();
  if (low.includes("war") || low.includes("battle") || low.includes("duel") || low.includes("chiến") || low.includes("đấu") || low.includes("战") || low.includes("斗法")) return "wars";
  if (low.includes("market") || low.includes("trade") || low.includes("auction") || /\blt\b/i.test(line) || low.includes("thương") || low.includes("坊市") || low.includes("拍卖") || low.includes("商")) return "economy";
  if (low.includes("divine") || low.includes("heaven") || low.includes("thiên") || low.includes("天道") || low.includes("天劫")) return "divine";
  if (low.includes("ascend") || low.includes("die") || low.includes("realm") || low.includes("era") || low.includes("sect") || low.includes("breakthrough") || low.includes("đột phá") || low.includes("突破") || low.includes("陨落") || low.includes("飞升") || low.includes("纪元")) return "cast";
  return "dramas";
}

export function computePendingSig(pendingModal: PendingModalView | null): string {
  const p = pendingModal?.payload;
  if (p === undefined || p.kind === "none") return "";
  if (p.kind === "event") return `event:${p.event_id}`;
  if (p.kind === "mercy") return `mercy:${p.fight_id}`;
  if (p.kind === "life_over") return `life_over:${p.person_name}`;
  if (p.kind === "way_glimpse") {
    return `way_glimpse:${p.way_id ?? ""}:${p.offers.map((o) => o.way_id).join(",")}`;
  }
  if (p.kind === "tribulation_reward") {
    return `tribulation_reward:${p.target_realm_index}:${p.rewards.map((r) => r.reward_id).join(",")}`;
  }
  return `perk:${p.offers.map((o) => o.perk_id).join(",")}`;
}

export function buildHudAlerts(
  lang: UiLang,
  pendingModal: PendingModalView | null,
  player: CharacterView | null,
  errorMessage: string | null,
  snoozedAlerts: ReadonlySet<string>,
): HudAlertItem[] {
  const list: HudAlertItem[] = [];
  const payload = pendingModal?.payload;
  if (payload !== undefined) {
    if (payload.kind === "event") {
      list.push({
        id: `pending-event-${payload.event_id}`,
        severity: "blocking",
        iconKey: "event",
        title: payload.title,
        summary: uiText(lang, "Pending narrative choice", "Sự kiện đang chờ quyết định", "待决叙事事件"),
        targetWindow: "overlay:event_modal",
        snoozable: false,
      });
    } else if (payload.kind === "mercy") {
      list.push({
        id: `pending-mercy-${payload.fight_id}`,
        severity: "blocking",
        iconKey: "combat",
        title: uiText(lang, `Fate of ${payload.opponent_name}`, `Định đoạt ${payload.opponent_name}`, `裁决 ${payload.opponent_name}`),
        targetWindow: "overlay:event_modal",
        snoozable: false,
      });
    } else if (payload.kind === "perk_picker") {
      list.push({
        id: "pending-perk",
        severity: "blocking",
        iconKey: "perk",
        title: uiText(lang, "Destiny Perk Available", "Có Thiên Phú Chờ Chọn", "天命特质待选"),
        summary: payload.prompt,
        targetWindow: "overlay:perk_picker",
        snoozable: false,
      });
    } else if (payload.kind === "life_over") {
      list.push({
        id: "pending-life-over",
        severity: "blocking",
        iconKey: "succession",
        title: uiText(lang, `${payload.person_name} — Life Concluded`, `${payload.person_name} — Đời Khép Lại`, `${payload.person_name} — 寿终正寝`),
        summary: payload.death_cause,
        targetWindow: "overlay:event_modal",
        snoozable: false,
      });
    } else if (payload.kind === "way_glimpse") {
      list.push({
        id: "pending-way-glimpse",
        severity: "blocking",
        iconKey: "dao_do",
        title: uiText(lang, "Dao Way Glimpse Awaiting Choice", "Cơ Duyên Đại Đạo Chờ Chọn", "大道感悟待择"),
        summary: uiText(lang, "Open Đạo Đồ → The Way to select or decline your glimpse.", "Mở Đạo Đồ → Đại Đạo để chọn hoặc bỏ qua cảm ngộ.", "打开道图 → 大道以抉择此次感悟。"),
        targetWindow: "dao_do",
        targetSection: "the_way",
        snoozable: false,
      });
    } else if (payload.kind === "tribulation_reward") {
      list.push({
        id: "pending-tribulation-reward",
        severity: "blocking",
        iconKey: "tribulation",
        title: uiText(lang, "Tribulation Reward Awaiting Choice", "Phần Thưởng Độ Kiếp Chờ Nhận", "渡劫机缘待领"),
        summary: uiText(lang, "Open Tribulation to claim your post-breakthrough reward.", "Mở Thiên Kiếp để nhận phần thưởng sau đột phá.", "打开天劫界面领取破境机缘。"),
        targetWindow: "tribulation",
        snoozable: false,
      });
    }
  }
  if (player !== null && player.alive && player.lifespan_max > 0) {
    const ratio = (player.lifespan_max - player.age) / player.lifespan_max;
    if (ratio <= 0.1) {
      const yearsLeft = Math.max(0, Math.round(player.lifespan_max - player.age));
      const yearsLabel =
        lang === "vi" ? `${yearsLeft}n` : lang === "zh_CN" ? `${yearsLeft}年` : `${yearsLeft}y`;
      list.push({
        id: "low-lifespan",
        severity: "warning",
        iconKey: "lifespan",
        title: uiText(lang, "Lifespan Waning", "Thọ Nguyên Sắp Cạn", "寿元将尽"),
        summary: yearsLabel,
        targetWindow: "character",
        targetSubject: player.person_id,
      });
    }
  }
  if (errorMessage !== null && errorMessage.length > 0) {
    const lowErr = errorMessage.toLowerCase();
    if (lowErr.includes("glimpse_waiting") || lowErr.includes("dao way glimpse")) {
      if (!list.some((a) => a.id === "pending-way-glimpse")) {
        list.push({
          id: "blocker-glimpse-waiting",
          severity: "blocking",
          iconKey: "dao_do",
          title: uiText(lang, "Dao Way Glimpse Awaiting Choice", "Cơ Duyên Đại Đạo Chờ Chọn", "大道感悟待择"),
          summary: errorMessage,
          targetWindow: "dao_do",
          targetSection: "the_way",
          snoozable: false,
        });
      }
    } else if (lowErr.includes("tribulation_reward_waiting") || lowErr.includes("tribulation reward")) {
      if (!list.some((a) => a.id === "pending-tribulation-reward")) {
        list.push({
          id: "blocker-tribulation-reward-waiting",
          severity: "blocking",
          iconKey: "tribulation",
          title: uiText(lang, "Tribulation Reward Awaiting Choice", "Phần Thưởng Độ Kiếp Chờ Nhận", "渡劫机缘待领"),
          summary: errorMessage,
          targetWindow: "tribulation",
          snoozable: false,
        });
      }
    } else {
      list.push({
        id: "runtime-error",
        severity: "warning",
        iconKey: "tribulation",
        title: uiText(lang, "Host Notice", "Thông Báo Hệ Thống", "系统提示"),
        summary: errorMessage,
      });
    }
  }
  return list.filter((a) => !snoozedAlerts.has(a.id));
}

export function buildSpotlightEntries(
  observerData: ObserverDashboardView | null,
  lang: UiLang,
): SpotlightEntry[] {
  return (observerData?.watched ?? [])
    .filter((w) => isPersonWatchKind(w.target_kind))
    .slice(0, 4)
    .map((w) => {
      const detailLow = w.detail.toLowerCase();
      const alive =
        typeof w.alive === "boolean"
          ? w.alive
          : !detailLow.includes("fallen") &&
            !detailLow.includes("dead") &&
            !detailLow.includes("deceased") &&
            !detailLow.includes("已故") &&
            !detailLow.includes("陨落") &&
            !detailLow.includes("đã mất");
      const rawPortrait =
        typeof w.portrait_path === "string" && w.portrait_path.trim().length > 0
          ? w.portrait_path.trim()
          : null;
      const portraitUrl = normalizeCastPortraitUrl(
        rawPortrait !== null
          ? rawPortrait.startsWith("/") ? rawPortrait : `/${rawPortrait.replace(/^res:\/\//, "")}`
          : null,
      );
      const placeId =
        typeof w.place_id === "string" && w.place_id.trim().length > 0
          ? w.place_id.trim()
          : undefined;
      return {
        pid: w.target_id,
        name: w.label,
        realmLabel: w.detail || uiText(lang, "Watched", "Đang theo dõi", "关注中"),
        alive,
        ...(portraitUrl !== null ? { portraitUrl } : {}),
        ...(placeId !== undefined ? { placeId } : {}),
      };
    });
}

export function buildPulseFeedRows(
  observerData: ObserverDashboardView | null,
  dateLabel: string,
): PulseFeedRow[] {
  const watched = observerData?.watched ?? [];
  return (observerData?.recent_headlines ?? [])
    .filter((h) => h.trim().length > 0)
    .map((headline, idx) => {
      const category = classifyHeadline(headline);
      let targetKind: PulseFeedRow["targetKind"];
      let targetId: string | undefined;
      let placeId: string | undefined;
      const pidMatch = /\b(p\d+)\b/i.exec(headline);
      const sidMatch = /\b(s\d+)\b/i.exec(headline);
      const lidMatch = /\b(l\d+)\b/i.exec(headline);
      if (lidMatch?.[1] !== undefined) {
        placeId = lidMatch[1].toLowerCase();
      }
      if (pidMatch?.[1] !== undefined) {
        targetKind = "character";
        targetId = pidMatch[1].toLowerCase();
      } else if (sidMatch?.[1] !== undefined) {
        targetKind = "sect";
        targetId = sidMatch[1].toLowerCase();
      } else if (placeId !== undefined) {
        targetKind = "places";
        targetId = placeId;
      } else {
        const low = headline.toLowerCase();
        const hit = watched.find(
          (w) => w.label.trim().length >= 2 && low.includes(w.label.trim().toLowerCase()),
        );
        if (hit !== undefined) {
          if (hit.target_kind === "sect") {
            targetKind = "sect";
            targetId = hit.target_id;
          } else if (hit.target_kind === "place") {
            targetKind = "places";
            targetId = hit.target_id;
            placeId = hit.target_id;
          } else if (isPersonWatchKind(hit.target_kind)) {
            targetKind = "character";
            targetId = hit.target_id;
            if (typeof hit.place_id === "string" && hit.place_id.trim().length > 0) {
              placeId = hit.place_id.trim();
            }
          }
        }
      }
      if (targetKind === undefined) {
        targetKind = category === "economy" ? "economy" : "world_legends";
      }
      return {
        id: `pulse-${idx}`,
        category,
        headline,
        dateLabel,
        targetKind,
        ...(targetId !== undefined ? { targetId } : {}),
        ...(placeId !== undefined ? { placeId } : {}),
      };
    });
}

export function buildWatchlistGroups(observerData: ObserverDashboardView | null): {
  readonly npcs: WatchlistEntry[];
  readonly sects: WatchlistEntry[];
  readonly places: WatchlistEntry[];
} {
  const watched = observerData?.watched ?? [];
  const toEntry = (w: ObserverDashboardView["watched"][number]): WatchlistEntry => ({
    id: w.target_id,
    name: w.label,
    subtitle: w.detail,
    starLevel: w.star_level === 2 ? 2 : 1,
  });
  return {
    npcs: watched.filter((w) => isPersonWatchKind(w.target_kind)).map(toEntry),
    sects: watched.filter((w) => w.target_kind === "sect").map(toEntry),
    places: watched.filter((w) => w.target_kind === "place").map(toEntry),
  };
}

export interface RunUntilState {
  readonly predicate: string;
  readonly startAbsSeason: number;
  readonly baselineHeadlineCount: number;
  readonly baselineArcCount: number;
  readonly baselinePreset: string;
  readonly baselineTotalEvents?: number;
  readonly baselineEraId?: string | null;
  readonly baselineHeadHeadline?: string;
}

export const RUN_UNTIL_SEASON_CAP = 40;

const RUN_UNTIL_ERA_RE = /\b(?:era|calamity)\b|kỷ nguyên|纪元|kiếp|大劫/i;
const RUN_UNTIL_CLIMAX_RE = /\b(?:climax|schism|vendetta|betray\w*|duel|war)\b|cao trào|高潮/i;

/** Evaluates whether an active Observer `Run Until...` job should stop on this tick (`RC8A-P1-06`, `RC15-8A-P1-09`). */
export function evaluateRunUntilStop(
  state: RunUntilState,
  currentAbsSeason: number,
  observerData: ObserverDashboardView | null,
): { readonly stop: boolean; readonly reason: "cap" | "matched" | null } {
  if (currentAbsSeason - state.startAbsSeason >= RUN_UNTIL_SEASON_CAP) {
    return { stop: true, reason: "cap" };
  }
  if (observerData === null || currentAbsSeason <= state.startAbsSeason) {
    return { stop: false, reason: null };
  }
  const obsAbsSeason = observerData.year * 4 + observerData.season;
  if (obsAbsSeason < state.startAbsSeason) {
    return { stop: false, reason: null };
  }
  const eraChanged =
    state.baselineEraId !== undefined &&
    observerData.active_era_id !== undefined &&
    observerData.active_era_id !== state.baselineEraId;
  const totalAdvanced =
    typeof observerData.total_events_count === "number" &&
    state.baselineTotalEvents !== undefined &&
    observerData.total_events_count > state.baselineTotalEvents;
  // Ignore stale pre-start `observerData` snapshot that has neither advanced season nor counters (`RC15-8A-P1-09`).
  if (obsAbsSeason === state.startAbsSeason && !totalAdvanced && !eraChanged) {
    return { stop: false, reason: null };
  }
  const headlines = observerData.recent_headlines ?? [];
  let newHeadlines: readonly string[];
  if (
    typeof observerData.total_events_count === "number" &&
    state.baselineTotalEvents !== undefined
  ) {
    // Rust caps `recent_headlines` at 12 entries ordered newest-first; diff leading prefix by monotonic `total_events_count`.
    const delta = Math.min(headlines.length, Math.max(0, observerData.total_events_count - state.baselineTotalEvents));
    if (delta > 0) {
      newHeadlines = headlines.slice(0, delta);
    } else if (
      state.baselineHeadHeadline !== undefined &&
      state.baselineHeadHeadline.length > 0 &&
      headlines.length > 0 &&
      headlines[0] !== state.baselineHeadHeadline
    ) {
      const idx = headlines.indexOf(state.baselineHeadHeadline);
      newHeadlines = idx === -1 ? headlines : headlines.slice(0, idx);
    } else {
      newHeadlines = [];
    }
  } else if (state.baselineHeadHeadline !== undefined && state.baselineHeadHeadline.length > 0) {
    const idx = headlines.indexOf(state.baselineHeadHeadline);
    newHeadlines = idx === -1 ? headlines : headlines.slice(0, idx);
  } else {
    // Newest-first ring fallback slices the leading new prefix, NOT the stale oldest tail (`RC15-8A-P1-09`).
    const added = Math.max(0, headlines.length - state.baselineHeadlineCount);
    newHeadlines = added > 0 ? headlines.slice(0, added) : [];
  }
  if (state.predicate === "next_era") {
    if (
      eraChanged ||
      observerData.storyteller_preset !== state.baselinePreset ||
      newHeadlines.some((h) => RUN_UNTIL_ERA_RE.test(h))
    ) {
      return { stop: true, reason: "matched" };
    }
  } else if (state.predicate === "next_arc_climax") {
    if (
      observerData.arcs.length !== state.baselineArcCount ||
      newHeadlines.some((h) => RUN_UNTIL_CLIMAX_RE.test(h))
    ) {
      return { stop: true, reason: "matched" };
    }
  } else if (state.predicate === "next_watched_event") {
    const watchedNames = observerData.watched.map((w) => w.label.toLowerCase()).filter((s) => s.length > 0);
    if (
      newHeadlines.length > 0 &&
      watchedNames.length > 0 &&
      newHeadlines.some((h) => watchedNames.some((n) => h.toLowerCase().includes(n)))
    ) {
      return { stop: true, reason: "matched" };
    }
  }
  return { stop: false, reason: null };
}

export async function persistObserverAutoPause(
  summary: WorldSummaryView | null,
  nextAutoPause: FrontendBlock["observer_auto_pause"],
  onRollback: () => void,
  updateFrontend?: (next: FrontendBlock) => Promise<boolean | void>,
): Promise<boolean> {
  if (summary === null) return false;
  const nextFrontend: FrontendBlock = { ...summary.frontend, observer_auto_pause: nextAutoPause };
  if (updateFrontend !== undefined) {
    try {
      const result = await updateFrontend(nextFrontend);
      if (result === false) {
        onRollback();
        return false;
      }
      return true;
    } catch (err: unknown) {
      onRollback();
      const msg = err instanceof Error ? err.message : String(err);
      window.dispatchEvent(new CustomEvent("ttd:toast", { detail: { kind: "warning", title: msg } }));
      return false;
    }
  }
  const res = await dispatchWindowCommand({
    kind: "update_frontend",
    frontend: nextFrontend,
  });
  if (!res.ok) {
    onRollback();
    window.dispatchEvent(
      new CustomEvent("ttd:toast", { detail: { kind: "warning", title: res.message } }),
    );
    return false;
  }
  return true;
}

export function normalizePausePreset(raw: string | undefined): AutoPausePresetId {
  if (raw === "quiet" || raw === "everything" || raw === "custom") return raw;
  return "story";
}

/** Builds canonical `world_misc_op` commands for Places & Discovery actions (`RC15-8A-P1-11`). */
export function buildDiscoveryCommand(
  op: "search" | "corroborate_discovery_clue" | "discard_discovery_clue" | "track_set_rumor",
  targetId: string | null = null,
  auxId: string | null = null,
): Command {
  return {
    kind: "world_misc_op",
    op,
    target_id: targetId !== null && targetId.trim().length > 0 ? targetId.trim() : null,
    aux_id: auxId !== null && auxId.trim().length > 0 ? auxId.trim() : null,
    flag: null,
  };
}

/** Builds baseline state for an Observer `Run Until...` job (`RC608-P1-13`). */
export function createRunUntilState(
  predicate: string,
  summary: WorldSummaryView | null,
  observerData: ObserverDashboardView | null,
): RunUntilState {
  const startAbsSeason = summary !== null ? summary.year * 4 + summary.season : 0;
  return {
    predicate,
    startAbsSeason,
    baselineHeadlineCount: observerData?.recent_headlines.length ?? 0,
    baselineArcCount: observerData?.arcs.length ?? 0,
    baselinePreset: observerData?.storyteller_preset ?? "",
    ...(observerData?.total_events_count !== undefined
      ? { baselineTotalEvents: observerData.total_events_count }
      : {}),
    baselineEraId: observerData?.active_era_id ?? null,
    baselineHeadHeadline: observerData?.recent_headlines[0] ?? "",
  };
}
