/**
 * Extracted `ObserverHudProjections` (auto-suggested spotlights, Ones to Watch,
 * 5-predicate Run-Until state & evaluation) keeping `hud_overlays_helpers.ts` <= 350 LOC.
 *
 * Named exports only so `overlay_registry.ts` skips this module.
 */

import type {
  CharacterFinderRowDto,
  ObserverDashboardView,
  WorldLegendsView,
  WorldSummaryView,
} from "@ttd/bridge-types";
import { formatRealm, uiText, type UiLang } from "../components/panel_styles.js";
import type { OneToWatchEntry, SpotlightEntry } from "../hud/ObserverHudSuite.js";
import { normalizeCastPortraitUrl } from "../hud/hud_format.js";

/** Projects top living cultivators from `CharacterFinderRowDto[]` into auto-suggested Spotlight cards. */
export function buildSuggestedSpotlightEntries(
  rows: readonly CharacterFinderRowDto[],
  lang: UiLang,
): SpotlightEntry[] {
  return rows
    .filter((r) => r.alive && !r.is_beast)
    .slice(0, 4)
    .map((r) => {
      const portraitUrl = normalizeCastPortraitUrl(
        r.portrait_path && r.portrait_path.trim().length > 0
          ? r.portrait_path.startsWith("/") ? r.portrait_path : `/${r.portrait_path.replace(/^res:\/\//, "")}`
          : null,
      );
      return {
        pid: r.person_id,
        name: r.name,
        realmLabel: `${formatRealm(r.realm_index, lang)} · ${Math.floor(r.age)}y`,
        goalLine: r.sect_name ?? uiText(lang, "Wandering cultivator", "Tán tu giang hồ", "江湖散修"),
        alive: true,
        isAutoSuggested: true,
        realmIndex: r.realm_index,
        ...(portraitUrl !== null ? { portraitUrl } : {}),
        ...(r.location_id !== null ? { placeId: r.location_id } : {}),
      };
    });
}

/** Projects live `CharacterFinder` + `WorldLegends` data into Watchlist `Ones to Watch` cards. */
export function buildOnesToWatchEntries(
  rows: readonly CharacterFinderRowDto[],
  legendsData: WorldLegendsView | null,
  watchedPersonIds: ReadonlySet<string>,
  lang: UiLang,
): OneToWatchEntry[] {
  const relicHolders = new Set(
    (legendsData?.relics ?? [])
      .map((r) => r.holder_id?.trim() ?? "")
      .filter((id) => /^p\d+$/i.test(id)),
  );
  const out: OneToWatchEntry[] = [];
  for (const r of rows) {
    if (!r.alive || r.is_beast) continue;
    const isRelic = relicHolders.has(r.person_id);
    const isYoungProdigy = r.realm_index >= 2 && r.age <= 120;
    const isSuccessor = r.sect_id !== null && r.realm_index >= 3;
    const category: OneToWatchEntry["category"] = isRelic
      ? "relics"
      : isYoungProdigy
        ? "prodigies"
        : isSuccessor
          ? "successors"
          : (r.rating ?? 0) >= 800
            ? "upsets"
            : "arc_leads";
    const reason =
      category === "relics"
        ? uiText(lang, "Wields a chronicled relic", "Sở hữu cổ bảo truyền thuyết", "身怀传说古宝")
        : category === "prodigies"
          ? uiText(lang, `Young ${formatRealm(r.realm_index, lang)} prodigy`, `Thiên kiêu ${formatRealm(r.realm_index, lang)}`, `少年${formatRealm(r.realm_index, lang)}天骄`)
          : category === "successors"
            ? uiText(lang, "Leading sect contender", "Ứng viên kế vị tông môn", "宗门核心翘楚")
            : category === "upsets"
              ? uiText(lang, `High combat rating (${Math.round(r.rating ?? 0)})`, `Chiến lực vượt trội (${Math.round(r.rating ?? 0)})`, `战力出众 (${Math.round(r.rating ?? 0)})`)
              : uiText(lang, "Rising jianghu figure", "Nhân vật đang nổi trên giang hồ", "江湖新秀");
    const portraitUrl = normalizeCastPortraitUrl(
      r.portrait_path && r.portrait_path.trim().length > 0
        ? r.portrait_path.startsWith("/") ? r.portrait_path : `/${r.portrait_path.replace(/^res:\/\//, "")}`
        : null,
    );
    out.push({
      pid: r.person_id,
      name: r.name,
      realmLabel: `${formatRealm(r.realm_index, lang)} · ${Math.floor(r.age)}y`,
      ...(r.sect_name ? { sectName: r.sect_name } : {}),
      ...(r.location_id ? { placeName: r.location_id } : {}),
      reason,
      category,
      ...(portraitUrl !== null ? { portraitUrl } : {}),
      watched: watchedPersonIds.has(r.person_id),
    });
    if (out.length >= 24) break;
  }
  return out;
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
  readonly targetYear?: number;
  readonly targetNpcId?: string;
  readonly baselineNpcDetail?: string;
  readonly baselineNpcAlive?: boolean;
}

export const RUN_UNTIL_SEASON_CAP = 40;

const RUN_UNTIL_ERA_RE = /\b(?:era|calamity)\b|kỷ nguyên|纪元|kiếp|大劫/i;
const RUN_UNTIL_CLIMAX_RE = /\b(?:climax|schism|vendetta|betray\w*|duel|war)\b|cao trào|高潮/i;

/** Formats a short armed-target label for `ObserverClockBar` (`Y1215`, `Next Era`, etc.). */
export function formatRunUntilArmedLabel(state: RunUntilState | null, lang: UiLang): string {
  if (state === null) return "";
  if (state.predicate.startsWith("year_n:") && state.targetYear !== undefined) {
    return `Y${state.targetYear}`;
  }
  if (state.predicate.startsWith("npc_breakthrough_or_death:")) {
    return uiText(lang, "NPC Milestone", "Mốc Tu Sĩ", "修士节点");
  }
  if (state.predicate === "next_era") return uiText(lang, "Next Era", "Kỷ Nguyên", "新纪元");
  if (state.predicate === "next_arc_climax") return uiText(lang, "Climax", "Cao Trào", "高潮");
  return uiText(lang, "Armed", "Đang chờ", "运行中");
}

/** Evaluates whether an active Observer `Run Until...` job should stop on this tick. */
export function evaluateRunUntilStop(
  state: RunUntilState,
  currentAbsSeason: number,
  observerData: ObserverDashboardView | null,
): { readonly stop: boolean; readonly reason: "cap" | "matched" | null } {
  if (currentAbsSeason - state.startAbsSeason >= RUN_UNTIL_SEASON_CAP) {
    return { stop: true, reason: "cap" };
  }
  if (state.predicate.startsWith("year_n:") && state.targetYear !== undefined) {
    const curYear = Math.floor(currentAbsSeason / 4);
    if (curYear >= state.targetYear) return { stop: true, reason: "matched" };
  }
  if (observerData === null || currentAbsSeason <= state.startAbsSeason) {
    return { stop: false, reason: null };
  }
  const obsAbsSeason = observerData.year * 4 + observerData.season;
  if (obsAbsSeason < state.startAbsSeason) return { stop: false, reason: null };

  const eraChanged =
    state.baselineEraId !== undefined &&
    observerData.active_era_id !== undefined &&
    observerData.active_era_id !== state.baselineEraId;
  const totalAdvanced =
    typeof observerData.total_events_count === "number" &&
    state.baselineTotalEvents !== undefined &&
    observerData.total_events_count > state.baselineTotalEvents;
  if (obsAbsSeason === state.startAbsSeason && !totalAdvanced && !eraChanged) {
    return { stop: false, reason: null };
  }

  const headlines = observerData.recent_headlines ?? [];
  let newHeadlines: readonly string[];
  if (typeof observerData.total_events_count === "number" && state.baselineTotalEvents !== undefined) {
    const delta = Math.min(headlines.length, Math.max(0, observerData.total_events_count - state.baselineTotalEvents));
    if (delta > 0) {
      newHeadlines = headlines.slice(0, delta);
    } else if (state.baselineHeadHeadline && headlines.length > 0 && headlines[0] !== state.baselineHeadHeadline) {
      const idx = headlines.indexOf(state.baselineHeadHeadline);
      newHeadlines = idx === -1 ? headlines : headlines.slice(0, idx);
    } else {
      newHeadlines = [];
    }
  } else if (state.baselineHeadHeadline && state.baselineHeadHeadline.length > 0) {
    const idx = headlines.indexOf(state.baselineHeadHeadline);
    newHeadlines = idx === -1 ? headlines : headlines.slice(0, idx);
  } else {
    const added = Math.max(0, headlines.length - state.baselineHeadlineCount);
    newHeadlines = added > 0 ? headlines.slice(0, added) : [];
  }

  if (state.predicate.startsWith("npc_breakthrough_or_death:") && state.targetNpcId) {
    const watchedNpc = observerData.watched.find((w) => w.target_id === state.targetNpcId);
    if (observerData.memorials.some((m) => m.id === state.targetNpcId)) return { stop: true, reason: "matched" };
    if (watchedNpc !== undefined) {
      if (state.baselineNpcAlive !== false && watchedNpc.alive === false) return { stop: true, reason: "matched" };
      if (state.baselineNpcDetail !== undefined && watchedNpc.detail !== state.baselineNpcDetail) return { stop: true, reason: "matched" };
      const nm = watchedNpc.label.toLowerCase();
      if (nm.length > 0 && newHeadlines.some((h) => h.toLowerCase().includes(nm) && /\b(?:breakthrough|ascend|died|fell|slain)\b|đột phá|vẫn lạc|突破|陨落/i.test(h))) {
        return { stop: true, reason: "matched" };
      }
    }
  } else if (state.predicate === "next_era") {
    if (eraChanged || observerData.storyteller_preset !== state.baselinePreset || newHeadlines.some((h) => RUN_UNTIL_ERA_RE.test(h))) {
      return { stop: true, reason: "matched" };
    }
  } else if (state.predicate === "next_arc_climax") {
    if (observerData.arcs.length !== state.baselineArcCount || newHeadlines.some((h) => RUN_UNTIL_CLIMAX_RE.test(h))) {
      return { stop: true, reason: "matched" };
    }
  } else if (state.predicate === "next_watched_event") {
    const watchedNames = observerData.watched.map((w) => w.label.toLowerCase()).filter((s) => s.length > 0);
    if (newHeadlines.length > 0 && watchedNames.length > 0 && newHeadlines.some((h) => watchedNames.some((n) => h.toLowerCase().includes(n)))) {
      return { stop: true, reason: "matched" };
    }
  }
  return { stop: false, reason: null };
}

/** Builds baseline state for an Observer `Run Until...` job (5-predicate parity). */
export function createRunUntilState(
  predicate: string,
  summary: WorldSummaryView | null,
  observerData: ObserverDashboardView | null,
): RunUntilState {
  const startAbsSeason = summary !== null ? summary.year * 4 + summary.season : 0;
  let targetYear: number | undefined;
  let targetNpcId: string | undefined;
  let baselineNpcDetail: string | undefined;
  let baselineNpcAlive: boolean | undefined;
  if (predicate.startsWith("year_n:")) {
    const parsed = Number.parseInt(predicate.slice("year_n:".length), 10);
    if (Number.isFinite(parsed)) targetYear = parsed;
  } else if (predicate.startsWith("npc_breakthrough_or_death:")) {
    targetNpcId = predicate.slice("npc_breakthrough_or_death:".length).trim();
    const w = observerData?.watched.find((e) => e.target_id === targetNpcId);
    if (w !== undefined) {
      baselineNpcDetail = w.detail;
      baselineNpcAlive = w.alive ?? true;
    }
  }
  return {
    predicate,
    startAbsSeason,
    baselineHeadlineCount: observerData?.recent_headlines.length ?? 0,
    baselineArcCount: observerData?.arcs.length ?? 0,
    baselinePreset: observerData?.storyteller_preset ?? "",
    ...(observerData?.total_events_count !== undefined ? { baselineTotalEvents: observerData.total_events_count } : {}),
    baselineEraId: observerData?.active_era_id ?? null,
    baselineHeadHeadline: observerData?.recent_headlines[0] ?? "",
    ...(targetYear !== undefined ? { targetYear } : {}),
    ...(targetNpcId !== undefined ? { targetNpcId } : {}),
    ...(baselineNpcDetail !== undefined ? { baselineNpcDetail } : {}),
    ...(baselineNpcAlive !== undefined ? { baselineNpcAlive } : {}),
  };
}
