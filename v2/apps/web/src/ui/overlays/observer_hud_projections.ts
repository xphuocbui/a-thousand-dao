/**
 * Extracted `ObserverHudProjections` (auto-suggested spotlights, Ones to Watch,
 * 5-predicate Run-Until state & evaluation) keeping `hud_overlays_helpers.ts` <= 350 LOC.
 *
 * Named exports only so `overlay_registry.ts` skips this module.
 */

import type {
  CharacterFinderRowDto,
  ObserverDashboardView,
  ObserverPausePacingMetaDto,
  ObserverRunUntilStateDto,
  ObserverSpeedPacingDto,
  ObserverWatchlistItemDto,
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
  /** Selectable season safety cap (`40`, `120`, or `400`, `T-080`). */
  readonly capSeasons?: RunUntilCapSeasons;
  /** Scoped event filter (`watched_and_top`, `watched_only`, `world`, `T-080`). */
  readonly scope?: RunUntilScope;
}

export const RUN_UNTIL_SEASON_CAP = 40;
export const RUN_UNTIL_CAP_OPTIONS = [40, 120, 400] as const;
export type RunUntilCapSeasons = (typeof RUN_UNTIL_CAP_OPTIONS)[number];
export type RunUntilScope = "watched_and_top" | "watched_only" | "world";

const RUN_UNTIL_ERA_RE = /\b(?:era|calamity)\b|kỷ nguyên|纪元|kiếp|大劫/i;
const RUN_UNTIL_CLIMAX_RE = /\b(?:climax|schism|vendetta|betray\w*|duel|war)\b|cao trào|高潮/i;

/** Normalizes a Run Until safety cap to one of `40 | 120 | 400` matching Rust `normalize_run_until_cap` (`T-080`). */
export function normalizeRunUntilCap(cap: number | null | undefined): RunUntilCapSeasons {
  if (typeof cap !== "number" || !Number.isFinite(cap)) return 40;
  if (cap >= 260) return 400;
  if (cap >= 80) return 120;
  return 40;
}

/** Normalizes a Run Until scope token matching Rust `normalize_run_until_scope` (`T-080`). */
export function normalizeRunUntilScope(raw: string | null | undefined): RunUntilScope {
  const norm = (raw ?? "").trim().toLowerCase();
  if (norm === "watched_only" || norm === "watched") return "watched_only";
  if (norm === "world" || norm === "all") return "world";
  return "watched_and_top";
}

/** Formats a localized human-readable label for a Run Until scope (`T-080`). */
export function formatRunUntilScopeLabel(scope: RunUntilScope, lang: UiLang): string {
  if (scope === "watched_only") return uiText(lang, "Watched only", "Chỉ mục tiêu theo dõi", "仅关注目标");
  if (scope === "world") return uiText(lang, "Whole world", "Toàn thế giới", "全界范围");
  return uiText(lang, "Watched + Top 5", "Theo dõi + Top 5", "关注与前五焦点");
}

export interface ProjectedPausePacing {
  readonly activeSpeed: string;
  readonly minGapMs: number;
  readonly minGapSeconds: number;
  readonly followupWindowSeasons: number;
  readonly vipStarThreshold: number;
  readonly capOptions: readonly RunUntilCapSeasons[];
  readonly activeCap: RunUntilCapSeasons;
  readonly scope: RunUntilScope;
  readonly speedRows: readonly { readonly speed: string; readonly minGapMs: number; readonly baseIntervalMs: number }[];
}

const DEFAULT_SPEED_SPACING: readonly ObserverSpeedPacingDto[] = [
  { speed: "1x", min_pause_gap_ms: 6_000, base_interval_ms: 1_200 },
  { speed: "4x", min_pause_gap_ms: 8_000, base_interval_ms: 300 },
  { speed: "10x", min_pause_gap_ms: 10_000, base_interval_ms: 0 },
];

/** Projects `ObserverPausePacingMetaDto` & `ObserverSpeedPacingDto[]` into normalized pacing metrics (`T-080`). */
export function projectObserverPausePacing(
  pacing: ObserverPausePacingMetaDto | null | undefined,
  fallbackSpeed = "1x",
  _lang?: UiLang,
): ProjectedPausePacing {
  const normSpeed = fallbackSpeed === "4x" || fallbackSpeed === "10x" ? fallbackSpeed : "1x";
  const activeSpeed = pacing?.active_speed && pacing.active_speed.trim().length > 0 ? pacing.active_speed.trim() : normSpeed;
  const rowsSrc = pacing && pacing.speed_spacing.length > 0 ? pacing.speed_spacing : DEFAULT_SPEED_SPACING;
  const speedRows = rowsSrc.map((row) => ({
    speed: row.speed,
    minGapMs: row.min_pause_gap_ms,
    baseIntervalMs: row.base_interval_ms,
  }));
  const matched = speedRows.find((r) => r.speed === activeSpeed) ?? speedRows[0]!;
  const minGapMs = pacing && pacing.active_min_gap_ms > 0 ? pacing.active_min_gap_ms : matched.minGapMs;
  const capOptions: readonly RunUntilCapSeasons[] =
    pacing && pacing.run_until_cap_options.length > 0
      ? Array.from(new Set(pacing.run_until_cap_options.map((c) => normalizeRunUntilCap(c))))
      : RUN_UNTIL_CAP_OPTIONS;
  return {
    activeSpeed,
    minGapMs,
    minGapSeconds: Math.max(1, Math.round(minGapMs / 1000)),
    followupWindowSeasons: pacing?.followup_bypass_window_seasons ?? 8,
    vipStarThreshold: pacing?.vip_star_threshold ?? 2,
    capOptions,
    activeCap: normalizeRunUntilCap(pacing?.active_run_until_cap ?? 40),
    scope: normalizeRunUntilScope(pacing?.run_until_scope ?? "watched_and_top"),
    speedRows,
  };
}

/**
 * Evaluates whether a non-VIP, non-follow-up auto-pause banner should be real-time throttled
 * under `ObserverPausePacingMetaDto` (`6s` @ 1x, `8s` @ 4x, `10s` @ 10x, `T-080`).
 */
export function shouldThrottleRealtimePause(
  lastPauseWallMs: number | null,
  nowWallMs: number,
  pacing: ObserverPausePacingMetaDto | null | undefined,
  speed: string,
  event?: { readonly followupBypass?: boolean; readonly vipPriority?: boolean; readonly minRealtimeGapMs?: number },
): boolean {
  if (lastPauseWallMs === null) return false;
  if (event?.followupBypass === true || event?.vipPriority === true) return false;
  const projected = projectObserverPausePacing(pacing, speed);
  const gapMs = event?.minRealtimeGapMs && event.minRealtimeGapMs > 0 ? event.minRealtimeGapMs : projected.minGapMs;
  return nowWallMs - lastPauseWallMs < gapMs;
}

/** Extracts the server-ranked Top 3–5 Headline Dramas from `ObserverDashboardView` (`T-080`). */
export function projectHeadlineDramas(
  dashboard: ObserverDashboardView | null,
  fallbackArcs?: readonly ObserverWatchlistItemDto[],
): readonly ObserverWatchlistItemDto[] {
  const fromField = dashboard?.headline_dramas ?? [];
  const source =
    fromField.length > 0
      ? fromField
      : (dashboard?.arcs ?? fallbackArcs ?? []).filter((a) => a.is_headline === true || typeof a.headline_rank === "number");
  return [...source]
    .sort((a, b) => (a.headline_rank ?? 99) - (b.headline_rank ?? 99) || (b.drama_score ?? 0) - (a.drama_score ?? 0))
    .slice(0, 5);
}

/** Formats a short armed-target label for `ObserverClockBar` (`Y1215`, `Next Era`, etc.). */
export function formatRunUntilArmedLabel(
  state: RunUntilState | null,
  lang: UiLang,
  serverRunUntil?: ObserverRunUntilStateDto | null,
): string {
  const pred = state?.predicate ?? (serverRunUntil?.active ? (serverRunUntil.predicate ?? "") : "");
  if (pred.length === 0) return "";
  if (pred.startsWith("year_n:")) {
    const parsedYear = state?.targetYear ?? Number.parseInt(pred.slice("year_n:".length), 10);
    if (Number.isFinite(parsedYear)) return `Y${parsedYear}`;
  }
  if (pred.startsWith("npc_breakthrough_or_death:")) {
    return uiText(lang, "NPC Milestone", "Mốc Tu Sĩ", "修士节点");
  }
  if (pred === "next_era") return uiText(lang, "Next Era", "Kỷ Nguyên", "新纪元");
  if (pred === "next_arc_climax" || pred === "next_headline_drama") return uiText(lang, "Climax", "Cao Trào", "高潮");
  return uiText(lang, "Armed", "Đang chờ", "运行中");
}

/** Resolves authoritative Run Until cap (`40 | 120 | 400`), preferring live active server state (`T-080`). */
export function resolveEffectiveRunUntilCap(
  state: Pick<RunUntilState, "capSeasons"> | null | undefined,
  observerData: ObserverDashboardView | null | undefined,
): RunUntilCapSeasons {
  if (observerData?.run_until?.active === true && observerData.run_until.cap_seasons !== undefined) {
    return normalizeRunUntilCap(observerData.run_until.cap_seasons);
  }
  return normalizeRunUntilCap(
    state?.capSeasons ??
      observerData?.run_until?.cap_seasons ??
      observerData?.pause_pacing?.active_run_until_cap ??
      RUN_UNTIL_SEASON_CAP,
  );
}

/** Resolves authoritative Run Until scope, preferring live active server state (`T-080`). */
export function resolveEffectiveRunUntilScope(
  state: Pick<RunUntilState, "scope"> | null | undefined,
  observerData: ObserverDashboardView | null | undefined,
): RunUntilScope {
  if (observerData?.run_until?.active === true && observerData.run_until.scope) {
    return normalizeRunUntilScope(observerData.run_until.scope);
  }
  return normalizeRunUntilScope(
    state?.scope ??
      observerData?.run_until?.scope ??
      observerData?.pause_pacing?.run_until_scope ??
      "watched_and_top",
  );
}

/** Evaluates whether an active Observer `Run Until...` job should stop on this tick (`T-080` cap & scope aware). */
export function evaluateRunUntilStop(
  state: RunUntilState,
  currentAbsSeason: number,
  observerData: ObserverDashboardView | null,
): { readonly stop: boolean; readonly reason: "cap" | "matched" | null } {
  const effectiveCap = resolveEffectiveRunUntilCap(state, observerData);
  if (currentAbsSeason - state.startAbsSeason >= effectiveCap) {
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

  const scope = resolveEffectiveRunUntilScope(state, observerData);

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
  } else if (state.predicate === "next_arc_climax" || state.predicate === "next_headline_drama") {
    const topHeadlines = projectHeadlineDramas(observerData);
    const scopedArcs =
      scope === "watched_only"
        ? observerData.arcs.filter((a) => a.watched === true)
        : scope === "watched_and_top" && topHeadlines.length > 0
          ? topHeadlines
          : observerData.arcs;
    if (observerData.arcs.length !== state.baselineArcCount || newHeadlines.some((h) => RUN_UNTIL_CLIMAX_RE.test(h))) {
      if (scope === "watched_only" && scopedArcs.length === 0 && observerData.arcs.length === state.baselineArcCount) {
        return { stop: false, reason: null };
      }
      return { stop: true, reason: "matched" };
    }
  } else if (state.predicate === "next_watched_event") {
    const watchedNames = observerData.watched.map((w) => w.label.toLowerCase()).filter((s) => s.length > 0);
    if (newHeadlines.length > 0 && watchedNames.length > 0 && newHeadlines.some((h) => watchedNames.some((n) => h.toLowerCase().includes(n)))) {
      return { stop: true, reason: "matched" };
    }
    if (scope === "world" && newHeadlines.length > 0) {
      return { stop: true, reason: "matched" };
    }
  }
  return { stop: false, reason: null };
}

/** Builds baseline state for an Observer `Run Until...` job (5-predicate + `T-080` cap/scope parity). */
export function createRunUntilState(
  predicate: string,
  summary: WorldSummaryView | null,
  observerData: ObserverDashboardView | null,
  opts?: { readonly capSeasons?: number; readonly scope?: string },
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
  const capSeasons = normalizeRunUntilCap(
    opts?.capSeasons ?? observerData?.run_until?.cap_seasons ?? observerData?.pause_pacing?.active_run_until_cap ?? RUN_UNTIL_SEASON_CAP,
  );
  const scope = normalizeRunUntilScope(
    opts?.scope ?? observerData?.run_until?.scope ?? observerData?.pause_pacing?.run_until_scope ?? "watched_and_top",
  );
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
    capSeasons,
    scope,
  };
}
