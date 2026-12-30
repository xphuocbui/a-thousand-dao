/**
 * Extracted Observer Mode hooks & Pick-on-Map bridge for `HudOverlaysMount.tsx`
 * (keeps `HudOverlaysMount.tsx` <= 500 LOC).
 *
 * Named exports only so `overlay_registry.ts` skips this module.
 */

import { useCallback, useEffect, useRef, useState, type MutableRefObject } from "react";
import type {
  CharacterFinderView,
  CharacterView,
  Command,
  ObserverDashboardView,
  PendingModalView,
  PlaceDetailView,
  ViewReq,
  WireReply,
  WorldLegendsView,
  WorldSummaryView,
} from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { reportMutationFailure, warnBackgroundFailure } from "../components/mutation_feedback.js";
import { fetchWindowView, jumpToProvinceTile, useWindowLocale } from "../components/window_runtime.js";
import type { ObserverRunSpeed, SpotlightEntry } from "../hud/ObserverHudSuite.js";
import type { SeasonPausePayload } from "../hud/SeasonPauseBanner.js";
import type { ToastItem } from "../hud/ToastStack.js";
import type { ObserverHotkeyAction } from "../hud/shell_hotkeys_helpers.js";
import type { ObserverSpeed } from "../shell/shell_host_helpers.js";
import { uiText, type UiLang } from "../components/panel_styles.js";
import { buildClearRunUntilCommand, dispatchObserverMiscOp } from "../hud/observer_clock_run_until.js";
import { assertWireReplyOk } from "../shell/session_ops.js";
import { computePendingSig, createRunUntilState, evaluateRunUntilStop, type RunUntilState } from "./hud_overlays_helpers.js";
import {
  resolveEffectiveRunUntilCap,
  resolveEffectiveRunUntilScope,
  type RunUntilCapSeasons,
  type RunUntilScope,
} from "./observer_hud_projections.js";
import { notifyObserverPeekReadOnly } from "./hud_overlays_observer.js";
import { emitGodMapPickResult, getGodSessionSnapshot } from "./god_mode_state_store.js";

/** Reads one HUD view in the background; the returned cleanup aborts it and drops a late reply. */
export function pollWindowView<T extends WireReply>(view: ViewReq, onData: (data: T) => void): () => void {
  const controller = new AbortController();
  fetchWindowView<T>(view, { autoImportWorld: false }, controller.signal).then(
    (data) => { if (!controller.signal.aborted) onData(data); },
    (err: unknown) => { if (!controller.signal.aborted) warnBackgroundFailure(view.kind, err); },
  );
  return () => controller.abort();
}

/** Watchlist commands; each success bumps the revision, each refusal is shown to the player. */
export function useObserverWatchCommands(postCommand: (command: Command) => Promise<WireReply>, lang: UiLang): {
  readonly handleCycleStar: (kind: string, id: string, nextStar: 1 | 2) => void;
  readonly handleToggleWatchPerson: (pid: string, watched: boolean) => void;
  readonly handleWatchAllLeads: (pids: readonly string[]) => void;
} {
  const sendWatchCommand = useCallback((command: Command): void => {
    postCommand(command).then(assertWireReplyOk).catch((err: unknown) => reportMutationFailure(command.kind, err, lang));
  }, [lang, postCommand]);
  const handleCycleStar = useCallback((_kind: string, id: string, nextStar: 1 | 2): void => {
    sendWatchCommand({ kind: "world_misc_op", op: "set_watch_star", target_id: id, aux_id: String(nextStar), flag: null });
  }, [sendWatchCommand]);
  const handleToggleWatchPerson = useCallback((pid: string, watched: boolean): void => {
    sendWatchCommand({ kind: "observer_watch", watch_kind: "person", target_id: pid, watched });
  }, [sendWatchCommand]);
  const handleWatchAllLeads = useCallback((pids: readonly string[]): void => {
    for (const pid of pids) sendWatchCommand({ kind: "observer_watch", watch_kind: "person", target_id: pid, watched: true });
  }, [sendWatchCommand]);
  return { handleCycleStar, handleToggleWatchPerson, handleWatchAllLeads };
}

/** Subscribes to `ttd:toast`, `ttd:season-pause`, and `ttd:map-context-menu` (with God Mode Pick-on-Map interception). */
export function useHudShellDomEvents(opts: {
  readonly hasActiveOverlayRef: MutableRefObject<boolean>;
  readonly onToastItem: (item: ToastItem) => void;
  readonly onSeasonPause: (payload: SeasonPausePayload | null) => void;
  readonly onOpenOverlay: (id: string, subject?: string, payload?: unknown) => void;
}): void {
  const { hasActiveOverlayRef, onToastItem, onSeasonPause, onOpenOverlay } = opts;
  const seqRef = useRef(0);
  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onToast = (ev: Event): void => {
      const detail = (ev as CustomEvent<Partial<ToastItem>>).detail;
      if (detail === undefined || typeof detail.title !== "string" || detail.title.length === 0) return;
      seqRef.current += 1;
      playUiCue("toast_notify");
      onToastItem({
        id: detail.id ?? `toast-${seqRef.current}`,
        kind: detail.kind ?? "notice",
        title: detail.title,
        ...(detail.detail !== undefined ? { detail: detail.detail } : {}),
        ...(detail.iconUrl !== undefined ? { iconUrl: detail.iconUrl } : {}),
        ...(detail.durationMs !== undefined ? { durationMs: detail.durationMs } : {}),
      });
    };
    const onPause = (ev: Event): void => {
      onSeasonPause((ev as CustomEvent<SeasonPausePayload | null>).detail ?? null);
    };
    const onMapCtx = (ev: Event): void => {
      const d = (ev as CustomEvent<Record<string, unknown> | undefined>).detail;
      if (tryConsumeGodMapPick(d)) return;
      if (hasActiveOverlayRef.current || d === undefined) return;
      onOpenOverlay(
        "map_context",
        (typeof d["placeId"] === "string" ? d["placeId"] : "") ||
          (typeof d["provinceId"] === "string" ? d["provinceId"] : ""),
        d,
      );
    };
    window.addEventListener("ttd:toast", onToast);
    window.addEventListener("ttd:season-pause", onPause);
    window.addEventListener("ttd:map-context-menu", onMapCtx);
    return () => {
      window.removeEventListener("ttd:toast", onToast);
      window.removeEventListener("ttd:season-pause", onPause);
      window.removeEventListener("ttd:map-context-menu", onMapCtx);
    };
  }, [hasActiveOverlayRef, onOpenOverlay, onSeasonPause, onToastItem]);
}

/** Hydrates Dynamic Eras (`world_legends`) & Ones-to-Watch / Auto-Spotlights (`character_finder`). */
export function useObserverAuxiliaryViews(
  hasWorld: boolean,
  isObserverActive: boolean,
  revision: number,
  obsRefreshNonce: number,
): {
  readonly legendsData: WorldLegendsView | null;
  readonly finderRows: CharacterFinderView["rows"];
} {
  const windowLocale = useWindowLocale();
  const [legendsData, setLegendsData] = useState<WorldLegendsView | null>(null);
  const [finderRows, setFinderRows] = useState<CharacterFinderView["rows"]>([]);

  useEffect(() => {
    // Drop them on leaving Observer Mode too: a switch to a mortal save may never render without a world.
    if (!hasWorld || !isObserverActive) {
      setLegendsData(null);
      setFinderRows([]);
      return undefined;
    }
    const stopLegends = pollWindowView<WorldLegendsView & { readonly kind: "world_legends" }>({ kind: "world_legends" }, setLegendsData);
    const stopFinder = pollWindowView<CharacterFinderView & { readonly kind: "character_finder" }>(
      { kind: "character_finder", query: "", realm_filter: null, sect_filter: null, alive_only: true, offset: 0, limit: 24 },
      (res) => setFinderRows(res.rows),
    );
    return () => { stopLegends(); stopFinder(); };
  }, [hasWorld, isObserverActive, revision, obsRefreshNonce, windowLocale]);

  return { legendsData, finderRows };
}

/** Continuously re-centers camera on `followedPid` across season ticks until unfollowed or fallen (CRITICAL #8). */
export function useContinuousSpotlightFollow(
  followedPid: string,
  isObserverActive: boolean,
  revision: number,
  onClearFollow: () => void,
): void {
  const seqRef = useRef(0);
  useEffect(() => {
    if (!isObserverActive || followedPid.length === 0) return undefined;
    let cancelled = false;
    const mySeq = ++seqRef.current;
    void fetchWindowView<CharacterView & { readonly kind: "character_detail" }>(
      { kind: "character_detail", person_id: followedPid },
      { autoImportWorld: false },
    )
      .then((ch) => {
        if (cancelled || seqRef.current !== mySeq) return null;
        if (!ch.alive) {
          onClearFollow();
          return null;
        }
        if (!ch.location_id) return null;
        return fetchWindowView<PlaceDetailView & { readonly kind: "place_detail" }>(
          { kind: "place_detail", place_id: ch.location_id },
          { autoImportWorld: false },
        );
      })
      .then((pl) => {
        if (!cancelled && seqRef.current === mySeq && pl !== null && pl.tile !== null) {
          jumpToProvinceTile(pl.tile, 8);
        }
      })
      .catch((err: unknown) => warnBackgroundFailure("spotlight_follow", err));
    return () => { cancelled = true; };
  }, [followedPid, isObserverActive, onClearFollow, revision]);
}

/** Attempts to satisfy an active God Mode Pick-on-Map request from a map event detail; returns true when consumed. */
export function tryConsumeGodMapPick(detail: Record<string, unknown> | undefined): boolean {
  const pick = getGodSessionSnapshot().activeMapPick;
  if (pick === null || detail === undefined) return false;
  const picked =
    pick.mode === "npc"
      ? (typeof detail["personId"] === "string" ? detail["personId"] : typeof detail["travelerId"] === "string" ? detail["travelerId"] : "")
      : pick.mode === "sect"
        ? (typeof detail["sectId"] === "string" ? detail["sectId"] : typeof detail["ownerSectId"] === "string" ? detail["ownerSectId"] : "")
        : pick.mode === "province"
          ? (typeof detail["provinceId"] === "string" ? detail["provinceId"] : "")
          : (typeof detail["placeId"] === "string" ? detail["placeId"] : typeof detail["provinceId"] === "string" ? detail["provinceId"] : "");
  if (picked.trim().length === 0) return false;
  emitGodMapPickResult({ mode: pick.mode, entityId: picked.trim() });
  return true;
}

/** Listens for `ttd:observer-hotkey` (`1`/`2`/`3`/`.`/`]`/`Shift+]`/`O`) in Observer Mode. */
export function useObserverHotkeysListener(opts: {
  readonly isObserverActive: boolean;
  readonly isObserverPeek: boolean;
  readonly lang: UiLang;
  readonly observerRunning: boolean;
  readonly lastRunSpeed: ObserverRunSpeed;
  readonly focusedSpotlightPid: string;
  readonly followedPid: string;
  readonly spotlightEntries: readonly SpotlightEntry[];
  readonly suggestedSpotlights: readonly SpotlightEntry[];
  readonly onSetLastRunSpeed: (sp: ObserverRunSpeed) => void;
  readonly onSelectSpeed: (sp: ObserverSpeed) => void;
  readonly onSetObserverRunning: (running: boolean) => void;
  readonly onStepSeason: () => void;
  readonly onToggleWatchlist: () => void;
  readonly onFocusSpotlight: (pid: string) => void;
}): void {
  const ref = useRef(opts);
  ref.current = opts;

  useEffect(() => {
    if (typeof window === "undefined" || !opts.isObserverActive) return undefined;
    const onObsHotkey = (ev: Event): void => {
      const s = ref.current;
      const action = (ev as CustomEvent<ObserverHotkeyAction>).detail;
      if (action === undefined) return;
      if (action.type === "speed" && action.speed !== "pause") {
        if (s.isObserverPeek) { notifyObserverPeekReadOnly(s.lang); return; }
        s.onSetLastRunSpeed(action.speed);
        s.onSelectSpeed(action.speed);
        s.onSetObserverRunning(true);
      } else if (action.type === "step") {
        if (s.isObserverPeek) { notifyObserverPeekReadOnly(s.lang); return; }
        s.onStepSeason();
      } else if (action.type === "toggle_run") {
        if (s.isObserverPeek) { notifyObserverPeekReadOnly(s.lang); return; }
        if (!s.observerRunning) s.onSelectSpeed(s.lastRunSpeed);
        s.onSetObserverRunning(!s.observerRunning);
      } else if (action.type === "toggle_watchlist") {
        s.onToggleWatchlist();
      } else if (action.type === "cycle_spotlight") {
        const pool = s.spotlightEntries.length > 0 ? s.spotlightEntries : s.suggestedSpotlights;
        const living = pool.filter((e) => e.alive);
        const candidates = living.length > 0 ? living : pool;
        if (candidates.length === 0) return;
        const curPid = s.focusedSpotlightPid || s.followedPid;
        const idx = candidates.findIndex((e) => e.pid === curPid);
        const step = action.reverse ? -1 : 1;
        const nextIdx = idx === -1 ? (action.reverse ? candidates.length - 1 : 0) : (idx + step + candidates.length) % candidates.length;
        const nextEntry = candidates[nextIdx];
        if (nextEntry !== undefined) s.onFocusSpotlight(nextEntry.pid);
      }
    };
    window.addEventListener("ttd:observer-hotkey", onObsHotkey);
    return () => window.removeEventListener("ttd:observer-hotkey", onObsHotkey);
  }, [opts.isObserverActive]);
}

/** Latest `pending_modal` reply, tagged with the `worldResetNonce` of the world it was read from. */
export interface PendingModalState {
  readonly nonce: number;
  readonly view: PendingModalView | null;
}

/** Returns the pending modal only while it still belongs to the active world. */
export function selectPendingModal(state: PendingModalState, worldResetNonce: number): PendingModalView | null {
  return state.nonce === worldResetNonce ? state.view : null;
}

/**
 * Decides whether a pending modal must auto-open now. `key` is what to remember as already handled; it
 * carries the world nonce, so a reloaded save with the same pending event opens it again even when React
 * batches the world reset and the new reply into one commit.
 */
export function decidePendingAutoOpen(
  pendingModal: PendingModalView | null,
  worldResetNonce: number,
  observerMode: boolean,
  handledKey: string,
): { readonly key: string; readonly open: PendingModalView["payload"] | null } {
  const payload = pendingModal?.payload;
  const sig = computePendingSig(pendingModal);
  if (sig.length === 0 || payload === undefined || payload.kind === "none") return { key: "", open: null };
  if (observerMode && payload.kind === "life_over") return { key: handledKey, open: null };
  const key = `${worldResetNonce}::${sig}`;
  return { key, open: key === handledKey ? null : payload };
}

/** Auto-opens server-pushed pending modals (`perk_picker`, `way_glimpse`, `tribulation_reward`, `event_modal`). */
export function usePendingModalAutoOpen(opts: {
  readonly pendingModal: PendingModalView | null;
  readonly worldResetNonce: number;
  readonly observerMode: boolean;
  readonly lastAutoOpenedSigRef: MutableRefObject<string>;
  readonly onSetObserverRunning: (running: boolean) => void;
  readonly onClearRunUntil: () => void;
  readonly onOpenOverlay: (id: string, subject?: string, payload?: unknown) => void;
  readonly onOpenWindow: (kind: string, subject?: string, section?: string) => void;
}): void {
  const { pendingModal, worldResetNonce, observerMode, lastAutoOpenedSigRef, onSetObserverRunning, onClearRunUntil, onOpenOverlay, onOpenWindow } = opts;
  useEffect(() => {
    const { key, open: p } = decidePendingAutoOpen(pendingModal, worldResetNonce, observerMode, lastAutoOpenedSigRef.current);
    lastAutoOpenedSigRef.current = key;
    if (p === null) return;
    onSetObserverRunning(false);
    onClearRunUntil();
    if (p.kind === "perk_picker") onOpenOverlay("perk_picker", "", p);
    else if (p.kind === "way_glimpse") onOpenWindow("dao_do", "", "the_way");
    else if (p.kind === "tribulation_reward") onOpenWindow("tribulation", "", "");
    else onOpenOverlay("event_modal", "", p);
  }, [lastAutoOpenedSigRef, observerMode, onClearRunUntil, onOpenOverlay, onOpenWindow, onSetObserverRunning, pendingModal, worldResetNonce]);
}

export interface StartObserverRunUntilArgs {
  readonly predicate: string;
  readonly opts?: { readonly cap?: RunUntilCapSeasons; readonly scope?: RunUntilScope };
  readonly isObserverPeek: boolean;
  readonly lang: UiLang;
  readonly summary: WorldSummaryView | null;
  readonly observerData: ObserverDashboardView | null;
  readonly lastRunSpeed: ObserverRunSpeed;
  readonly onClearPause: () => void;
  readonly onSetRunUntilState: (state: RunUntilState) => void;
  readonly onSelectSpeed: (sp: ObserverSpeed) => void;
  readonly onSetObserverRunning: (running: boolean) => void;
}

/** Validates and arms an Observer `Run Until...` job with live cap & scope (`T-080`). */
export function startObserverRunUntil(args: StartObserverRunUntilArgs): boolean {
  if (args.isObserverPeek) {
    notifyObserverPeekReadOnly(args.lang);
    return false;
  }
  const effectiveScope = args.opts?.scope ?? resolveEffectiveRunUntilScope(null, args.observerData);
  if (
    args.predicate === "next_watched_event" &&
    effectiveScope !== "world" &&
    (args.observerData?.watched.length ?? 0) === 0
  ) {
    if (typeof window !== "undefined") {
      window.dispatchEvent(new CustomEvent("ttd:toast", {
        detail: {
          kind: "warning",
          title: uiText(
            args.lang,
            "Add a watched entity first to run until a watched event.",
            "Hãy theo dõi ít nhất một mục tiêu trước.",
            "请先关注至少一个目标再运行。",
          ),
        },
      }));
    }
    return false;
  }
  args.onClearPause();
  args.onSetRunUntilState(
    createRunUntilState(args.predicate, args.summary, args.observerData, {
      ...(args.opts?.cap !== undefined ? { capSeasons: args.opts.cap } : {}),
      ...(args.opts?.scope !== undefined ? { scope: args.opts.scope } : {}),
    }),
  );
  args.onSelectSpeed(args.lastRunSpeed);
  args.onSetObserverRunning(true);
  const predLabel = args.predicate.replace(/_/g, " ");
  if (typeof window !== "undefined") {
    window.dispatchEvent(new CustomEvent("ttd:toast", {
      detail: {
        kind: "notice",
        title: uiText(args.lang, `Running until: ${predLabel}`, `Đang chạy tới: ${predLabel}`, `运行至：${predLabel}`),
      },
    }));
  }
  return true;
}

/** Evaluates armed `Run Until...` predicate on each season advance and stops with a toast notification. */
export function useRunUntilStopWatcher(opts: {
  readonly lang: UiLang;
  readonly runUntilState: RunUntilState | null;
  readonly observerRunning: boolean;
  readonly summary: WorldSummaryView | null;
  readonly observerData: ObserverDashboardView | null;
  readonly onClearRunUntil: () => void;
  readonly onSetObserverRunning: (running: boolean) => void;
}): void {
  const { lang, runUntilState, observerRunning, summary, observerData, onClearRunUntil, onSetObserverRunning } = opts;
  useEffect(() => {
    if (runUntilState === null) return;
    if (!observerRunning) { onClearRunUntil(); return; }
    if (summary === null) return;
    const currentAbsSeason = summary.year * 4 + summary.season;
    const effectiveCap = resolveEffectiveRunUntilCap(runUntilState, observerData);
    const effectiveScope = resolveEffectiveRunUntilScope(runUntilState, observerData);
    const freshObserver = observerData !== null && observerData.year * 4 + observerData.season > runUntilState.startAbsSeason ? observerData : null;
    const check = evaluateRunUntilStop(
      { ...runUntilState, capSeasons: effectiveCap, scope: effectiveScope },
      currentAbsSeason,
      freshObserver,
    );
    if (!check.stop) return;
    const predLabel = runUntilState.predicate.replace(/_/g, " ");
    onClearRunUntil();
    onSetObserverRunning(false);
    if (observerData?.run_until?.active === true) {
      dispatchObserverMiscOp(buildClearRunUntilCommand(), lang);
    }
    window.dispatchEvent(new CustomEvent("ttd:toast", {
      detail: {
        kind: "notice",
        title: check.reason === "cap"
          ? uiText(
              lang,
              `Run Until paused at ${effectiveCap}-season safety cap`,
              `Tạm dừng tại giới hạn an toàn ${effectiveCap} mùa`,
              `已达 ${effectiveCap} 季安全上限并暂停`,
            )
          : uiText(lang, `Run Until reached: ${predLabel}`, `Đã đạt điều kiện: ${predLabel}`, `已触发目标条件：${predLabel}`),
      },
    }));
  }, [lang, observerData, observerRunning, onClearRunUntil, onSetObserverRunning, runUntilState, summary]);
}
