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
import { mapObserverDashboardToPulseRows } from "../hud/world_feed_coalescer.js";
import type { AutoPausePresetId } from "./observer_auto_pause_presets.js";
import { buildGameplayAdvisorAlerts, type AdvisorSignals } from "./hud_advisor_alerts.js";
import {
  RUN_UNTIL_SEASON_CAP,
  buildOnesToWatchEntries,
  buildSuggestedSpotlightEntries,
  createRunUntilState,
  evaluateRunUntilStop,
  formatRunUntilArmedLabel,
  type RunUntilState,
} from "./observer_hud_projections.js";

export {
  RUN_UNTIL_SEASON_CAP,
  buildGameplayAdvisorAlerts,
  buildOnesToWatchEntries,
  buildSuggestedSpotlightEntries,
  createRunUntilState,
  evaluateRunUntilStop,
  formatRunUntilArmedLabel,
  type AdvisorSignals,
  type RunUntilState,
};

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

/** Partitions World Pulse feed into deduplicated `stories` (default max 2, up to 4) and non-overlapping `rows` (max 25). */
export function partitionPulseFeed(
  feed: readonly PulseFeedRow[],
  filter: "all" | PulseFeedRow["category"],
  maxStories = 2,
): { readonly stories: readonly PulseFeedRow[]; readonly rows: readonly PulseFeedRow[] } {
  const cap = Math.max(1, Math.min(4, Math.trunc(maxStories)));
  const stories: PulseFeedRow[] = [];
  for (const item of feed) {
    if (item.category !== "dramas" && item.category !== "wars") continue;
    if (stories.some((existing) => arePulseRowsOverlapping(existing, item))) continue;
    stories.push(item);
    if (stories.length >= cap) break;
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
  advisorSignals?: AdvisorSignals,
  mutedKinds?: ReadonlySet<string>,
): HudAlertItem[] {
  const list: HudAlertItem[] = [];
  const payload = pendingModal?.payload;
  if (payload !== undefined) {
    if (payload.kind === "event") {
      list.push({ id: `pending-event-${payload.event_id}`, severity: "blocking", iconKey: "event", title: payload.title, summary: uiText(lang, "Pending narrative choice", "Sự kiện đang chờ quyết định", "待决叙事事件"), targetWindow: "overlay:event_modal", snoozable: false });
    } else if (payload.kind === "mercy") {
      list.push({ id: `pending-mercy-${payload.fight_id}`, severity: "blocking", iconKey: "combat", title: uiText(lang, `Fate of ${payload.opponent_name}`, `Định đoạt ${payload.opponent_name}`, `裁决 ${payload.opponent_name}`), targetWindow: "overlay:event_modal", snoozable: false });
    } else if (payload.kind === "perk_picker") {
      list.push({ id: "pending-perk", severity: "blocking", iconKey: "perk", title: uiText(lang, "Destiny Perk Available", "Có Thiên Phú Chờ Chọn", "天命特质待选"), summary: payload.prompt, targetWindow: "overlay:perk_picker", snoozable: false });
    } else if (payload.kind === "life_over") {
      list.push({ id: "pending-life-over", severity: "blocking", iconKey: "succession", title: uiText(lang, `${payload.person_name} — Life Concluded`, `${payload.person_name} — Đời Khép Lại`, `${payload.person_name} — 寿终正寝`), summary: payload.death_cause, targetWindow: "overlay:event_modal", snoozable: false });
    } else if (payload.kind === "way_glimpse") {
      list.push({ id: "pending-way-glimpse", severity: "blocking", iconKey: "dao_do", title: uiText(lang, "Dao Way Glimpse Awaiting Choice", "Cơ Duyên Đại Đạo Chờ Chọn", "大道感悟待择"), summary: uiText(lang, "Open Đạo Đồ → The Way to select or decline your glimpse.", "Mở Đạo Đồ → Đại Đạo để chọn hoặc bỏ qua cảm ngộ.", "打开道图 → 大道以抉择此次感悟。"), targetWindow: "dao_do", targetSection: "the_way", snoozable: false });
    } else if (payload.kind === "tribulation_reward") {
      list.push({ id: "pending-tribulation-reward", severity: "blocking", iconKey: "tribulation", title: uiText(lang, "Tribulation Reward Awaiting Choice", "Phần Thưởng Độ Kiếp Chờ Nhận", "渡劫机缘待领"), summary: uiText(lang, "Open Tribulation to claim your post-breakthrough reward.", "Mở Thiên Kiếp để nhận phần thưởng sau đột phá.", "打开天劫界面领取破境机缘。"), targetWindow: "tribulation", snoozable: false });
    }
  }
  for (const adv of buildGameplayAdvisorAlerts(lang, player, advisorSignals, mutedKinds)) {
    if (!list.some((x) => x.id === adv.id)) list.push(adv);
  }
  if (errorMessage !== null && errorMessage.length > 0) {
    const lowErr = errorMessage.toLowerCase();
    if (lowErr.includes("glimpse_waiting") || lowErr.includes("dao way glimpse")) {
      if (!list.some((a) => a.id === "pending-way-glimpse")) {
        list.push({ id: "blocker-glimpse-waiting", severity: "blocking", iconKey: "dao_do", title: uiText(lang, "Dao Way Glimpse Awaiting Choice", "Cơ Duyên Đại Đạo Chờ Chọn", "大道感悟待择"), summary: errorMessage, targetWindow: "dao_do", targetSection: "the_way", snoozable: false });
      }
    } else if (lowErr.includes("tribulation_reward_waiting") || lowErr.includes("tribulation reward")) {
      if (!list.some((a) => a.id === "pending-tribulation-reward")) {
        list.push({ id: "blocker-tribulation-reward-waiting", severity: "blocking", iconKey: "tribulation", title: uiText(lang, "Tribulation Reward Awaiting Choice", "Phần Thưởng Độ Kiếp Chờ Nhận", "渡劫机缘待领"), summary: errorMessage, targetWindow: "tribulation", snoozable: false });
      }
    } else {
      list.push({ id: "runtime-error", severity: "warning", iconKey: "tribulation", title: uiText(lang, "Host Notice", "Thông Báo Hệ Thống", "系统提示"), summary: errorMessage });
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
      const parts = w.detail.split("·").map((s) => s.trim()).filter((s) => s.length > 0);
      const goalLine = parts.length > 1 ? parts.slice(1).join(" · ") : (placeId !== undefined ? `At ${placeId}` : undefined);
      return {
        pid: w.target_id,
        name: w.label,
        realmLabel: parts[0] || w.detail || uiText(lang, "Watched", "Đang theo dõi", "关注中"),
        ...(goalLine !== undefined ? { goalLine } : {}),
        alive,
        ...(portraitUrl !== null ? { portraitUrl } : {}),
        ...(placeId !== undefined ? { placeId } : {}),
      };
    });
}

export function buildPulseFeedRows(
  observerData: ObserverDashboardView | null,
  dateLabel: string,
  locale?: string,
): PulseFeedRow[] {
  return mapObserverDashboardToPulseRows(observerData, dateLabel, classifyHeadline, locale);
}

export function buildWatchlistGroups(
  observerData: ObserverDashboardView | null,
  priorHostIds?: ReadonlySet<string>,
): {
  readonly npcs: WatchlistEntry[];
  readonly sects: WatchlistEntry[];
  readonly places: WatchlistEntry[];
} {
  const watched = observerData?.watched ?? [];
  const toEntry = (w: ObserverDashboardView["watched"][number]): WatchlistEntry => {
    const rawPortrait =
      typeof w.portrait_path === "string" && w.portrait_path.trim().length > 0
        ? w.portrait_path.trim()
        : null;
    const portraitUrl = normalizeCastPortraitUrl(
      rawPortrait !== null
        ? rawPortrait.startsWith("/") ? rawPortrait : `/${rawPortrait.replace(/^res:\/\//, "")}`
        : null,
    );
    const parts = w.detail.split("·").map((s) => s.trim()).filter((s) => s.length > 0);
    return {
      id: w.target_id,
      name: w.label,
      subtitle: parts[0] || w.detail,
      starLevel: w.star_level === 2 ? 2 : 1,
      ...(portraitUrl !== null ? { portraitUrl } : {}),
      ...(priorHostIds?.has(w.target_id) ? { isPriorHost: true } : {}),
      ...(parts.length > 1 ? { goalText: parts.slice(1).join(" · ") } : {}),
    };
  };
  return {
    npcs: watched.filter((w) => isPersonWatchKind(w.target_kind)).map(toEntry),
    sects: watched.filter((w) => w.target_kind === "sect").map(toEntry),
    places: watched.filter((w) => w.target_kind === "place").map(toEntry),
  };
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
