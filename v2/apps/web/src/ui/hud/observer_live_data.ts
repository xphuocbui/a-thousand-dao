/**
 * Reads the enriched `ObserverDashboardView` for the docked Observer widgets and joins it onto the entries the
 * shell passes down (`T-078` / `T-079`): real drama watch state and cap, memorial fates, spotlight details, and
 * the Turn-1 opening flashpoint window.
 */

import type {
  ObserverDashboardView,
  ObserverWatchEntryDto,
  ObserverWatchlistItemDto,
  OpeningFlashpointDto,
} from "@ttd/bridge-types";
import { PSEUDO_LOCALE } from "../../l10n/index.js";
import { formatRealm, uiText, type UiLang } from "../components/panel_styles.js";
import { getWindowRuntimeEpoch, useWindowQuery } from "../components/window_runtime.js";
import { formatDeathCause } from "../windows/succession/SuccessionEpitaphPlaque.js";
import { normalizeCastPortraitUrl } from "./hud_format.js";
import type { SpotlightEntry } from "./ObserverSpotlightStrip.js";
import type { WatchlistEntry } from "./observer_watchlist_tabs.js";

/** Used only until the first dashboard reply; the server sends the authoritative cap. */
const DEFAULT_WATCHED_DRAMA_CAP = 16;
const ASCENDED_RE = /ascended|phi thăng|飞升/i;

export function toObserverLang(locale: string): UiLang {
  return locale === "vi" || locale === "zh_CN" || locale === PSEUDO_LOCALE ? locale : "en";
}

/** Live dashboard, shared with the shell's own read through the view cache. */
export function useObserverDashboard(enabled = true): ObserverDashboardView | null {
  return useWindowQuery<ObserverDashboardView & { readonly kind: "observer_dashboard" }>(
    "observer_dashboard",
    { kind: "observer_dashboard" },
    enabled,
  ).data;
}

function toPortraitUrl(raw: string | null | undefined): string | null {
  const clean = raw?.trim() ?? "";
  if (clean.length === 0) return null;
  return normalizeCastPortraitUrl(clean.startsWith("/") ? clean : `/${clean.replace(/^res:\/\//, "")}`);
}

/** Joins watch state, family, stage, place and leads onto the active drama rows. */
export function mergeDramaEntries(
  entries: readonly WatchlistEntry[],
  dashboard: ObserverDashboardView | null,
): readonly WatchlistEntry[] {
  if (dashboard === null) return entries;
  const byId = new Map<string, ObserverWatchlistItemDto>(dashboard.arcs.map((a) => [a.id, a]));
  return entries.map((entry) => {
    const dto = byId.get(entry.id);
    if (dto === undefined) return entry;
    const watchedArc = dto.watched ?? entry.watchedArc;
    const family = dto.family ?? entry.family;
    const stage = dto.stage ?? entry.stage;
    const climaxImminent = dto.climax_imminent ?? entry.climaxImminent;
    const placeId = dto.place_id ?? entry.placeId;
    const placeName = dto.place_name ?? entry.placeName;
    return {
      ...entry,
      starLevel: dto.star_level >= 2 ? 2 : 1,
      ...(watchedArc !== undefined ? { watchedArc } : {}),
      ...(family !== undefined ? { family } : {}),
      ...(stage !== undefined ? { stage } : {}),
      ...(climaxImminent !== undefined ? { climaxImminent } : {}),
      ...(placeId !== undefined ? { placeId } : {}),
      ...(placeName !== undefined ? { placeName } : {}),
    };
  });
}

export interface WatchedDramaUsage {
  readonly count: number;
  readonly cap: number;
}

/** Watched dramas against the server's cap; active but unwatched dramas never count. */
export function resolveWatchedDramaUsage(
  dramas: readonly WatchlistEntry[],
  dashboard: ObserverDashboardView | null,
): WatchedDramaUsage {
  return {
    count: dashboard?.watched_drama_count ?? dramas.filter((a) => a.watchedArc !== false).length,
    cap: dashboard?.watched_drama_cap ?? DEFAULT_WATCHED_DRAMA_CAP,
  };
}

/** Joins year, killer, portrait and the ascended/fallen fate onto the memorial rows. */
export function mergeMemorialEntries(
  entries: readonly WatchlistEntry[],
  dashboard: ObserverDashboardView | null,
): readonly WatchlistEntry[] {
  const byId = new Map<string, ObserverWatchlistItemDto>((dashboard?.memorials ?? []).map((m) => [m.id, m]));
  return entries.map((entry) => {
    const dto = byId.get(entry.id);
    const subtitle = dto?.subtitle ?? entry.subtitle;
    const deathYear = dto?.death_year ?? entry.deathYear;
    const killerId = dto?.killer_id ?? entry.killerId;
    const killerName = dto?.killer_name ?? entry.killerName;
    const placeId = dto?.place_id ?? entry.placeId;
    const placeName = dto?.place_name ?? entry.placeName;
    const portraitUrl = toPortraitUrl(dto?.portrait_path) ?? entry.portraitUrl;
    return {
      ...entry,
      subtitle,
      ascended: ASCENDED_RE.test(subtitle),
      ...(deathYear !== undefined ? { deathYear } : {}),
      ...(killerId !== undefined ? { killerId } : {}),
      ...(killerName !== undefined ? { killerName } : {}),
      ...(placeId !== undefined ? { placeId } : {}),
      ...(placeName !== undefined ? { placeName } : {}),
      ...(portraitUrl !== undefined ? { portraitUrl } : {}),
    };
  });
}

/** `Ascended · Y205` / `Fallen · Y205` badge text. */
export function formatMemorialFate(entry: Pick<WatchlistEntry, "ascended" | "deathYear">, lang: UiLang): string {
  const fate = entry.ascended === true ? uiText(lang, "Ascended", "Phi Thăng", "飞升") : uiText(lang, "Fallen", "Vẫn lạc", "陨落");
  const yr = entry.deathYear;
  return yr === undefined ? fate : `${fate} · ${uiText(lang, `Y${yr}`, `N${yr}`, `第${yr}年`)}`;
}

/** Readable cause under the badge; empty when it would only repeat the badge. */
export function formatMemorialCause(entry: Pick<WatchlistEntry, "ascended" | "deathCause" | "subtitle">, lang: UiLang): string {
  if (entry.ascended === true) return uiText(lang, "Left for the Upper Realm", "Đã rời lên Thượng Giới", "已往上界");
  const cause = (entry.deathCause ?? entry.subtitle).trim();
  if (/^(fallen|vẫn lạc|陨落)$/i.test(cause)) return "";
  return /^[a-z0-9_]+$/.test(cause) ? formatDeathCause(cause, lang) : cause;
}

function mergeSpotlight(entry: SpotlightEntry, dto: ObserverWatchEntryDto, lang: UiLang): SpotlightEntry {
  const parts = dto.detail.split("·").map((s) => s.trim()).filter((s) => s.length > 0);
  const realm = typeof dto.realm_index === "number" ? formatRealm(dto.realm_index, lang) : (parts[0] ?? entry.realmLabel);
  const alive = dto.alive ?? entry.alive;
  const place = dto.place_name?.trim() ?? "";
  const goal = dto.goal_line?.trim() ?? "";
  const placeLine = place.length > 0 ? uiText(lang, `At ${place}`, `Tại ${place}`, `位于${place}`) : "";
  const ageLine =
    typeof dto.age === "number"
      ? uiText(lang, `${Math.floor(dto.age)}y`, `${Math.floor(dto.age)} tuổi`, `${Math.floor(dto.age)}岁`)
      : "";
  const join = (items: readonly string[]): string => items.filter((s) => s.length > 0).join(" · ");
  const goalLine = alive
    ? join([dto.sect_name?.trim() || uiText(lang, "Wandering", "Tán tu", "散修"), goal.length > 0 ? goal : placeLine])
    : join([parts.length > 1 ? parts[parts.length - 1]! : "", placeLine]);
  return {
    ...entry,
    alive,
    realmLabel: alive ? join([realm, ageLine]) : realm,
    goalLine,
    ...(typeof dto.realm_index === "number" ? { realmIndex: dto.realm_index } : {}),
  };
}

/** Replaces the bare projection of watched cultivators with realm, age, sect and current goal or place. */
export function mergeSpotlightEntries(
  entries: readonly SpotlightEntry[],
  dashboard: ObserverDashboardView | null,
  lang: UiLang,
): readonly SpotlightEntry[] {
  if (dashboard === null || entries.length === 0) return entries;
  const byId = new Map(dashboard.watched.map((w) => [w.target_id, w]));
  return entries.map((entry) => {
    const dto = byId.get(entry.pid);
    return dto === undefined ? entry : mergeSpotlight(entry, dto, lang);
  });
}

export interface OpeningWindow {
  readonly epoch: number;
  readonly absSeason: number;
  readonly dismissed: boolean;
}

let openingWindow: OpeningWindow | null = null;

/** Keeps the first season seen after a world load; a new load (`epoch`) starts over. */
export function advanceOpeningWindow(prev: OpeningWindow | null, epoch: number, absSeason: number): OpeningWindow {
  return prev !== null && prev.epoch === epoch ? prev : { epoch, absSeason, dismissed: false };
}

/** Flashpoints to show now: from world load until the first season passes or the player hides them. */
export function readOpeningFlashpoints(dashboard: ObserverDashboardView | null): readonly OpeningFlashpointDto[] {
  const all = dashboard?.opening_flashpoints ?? [];
  if (dashboard === null || all.length === 0) return [];
  const absSeason = dashboard.year * 4 + dashboard.season;
  openingWindow = advanceOpeningWindow(openingWindow, getWindowRuntimeEpoch().worldResetEpoch, absSeason);
  return openingWindow.absSeason === absSeason && !openingWindow.dismissed ? all.slice(0, 4) : [];
}

export function dismissOpeningFlashpoints(): void {
  if (openingWindow !== null) openingWindow = { ...openingWindow, dismissed: true };
}

export function resetOpeningFlashpointsForTest(): void {
  openingWindow = null;
}
