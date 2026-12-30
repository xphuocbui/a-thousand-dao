/**
 * Session bootstrap, subject-switch state reset, readOnly guard, root-element sync,
 * and bubble-phase keyboard handler extracted from `DaoDoScreen.tsx`
 * (`RC608-P0-02`, `RC608-P1-19`, `RC608-P1-29`, mandatory pre-edit LOC split).
 */

import { warnBackgroundFailure } from "../../components/mutation_feedback.js";
import { useEffect, useRef, type Dispatch, type MutableRefObject, type RefObject, type SetStateAction } from "react";
import type { DaoDoView, DaoWayGraphView, Locale } from "@ttd/bridge-types";
import type { GraphScenePayload } from "../../../render/dao_do/types.js";
import { buildMainGraphPayload, buildWayGraphPayload } from "../../../render/dao_do/way_graph.js";
import { trUiText } from "../../../l10n/ui_text.js";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { getWindowL10n, syncFullScreenBackVisible, useWindowRuntimeEpoch } from "../../components/window_runtime.js";
import { isImeComposingEvent, shouldSuppressHotkey } from "../../input/input_guards.js";
import { useFullScreenEscUnwind } from "../fight/escape_guard.js";
import {
  bootstrapDaoSession,
  fetchDaoState,
  fetchWayGraph,
  type DaoBootstrapBundle,
} from "./dao_data_client.js";
import {
  fetchPlayerRootElements,
  readDaoWireLocale,
  readPendingGlimpse,
  resolveInitialWayId,
} from "./dao_screen_helpers.js";
import { computeDaoReadOnly } from "./dao_logic.js";
import type { DaoTabId } from "./DaoDoToolbar.js";

export { computeDaoReadOnly };

export interface UseDaoSessionParams {
  readonly subjectPersonId: string | null;
  readonly locale: SupportedUiLocale;
  readonly searchInputRef: RefObject<HTMLInputElement | null>;
  readonly bundleRef: MutableRefObject<DaoBootstrapBundle | null>;
  readonly mainPayloadRef: MutableRefObject<GraphScenePayload | null>;
  readonly wayPayloadRef: MutableRefObject<GraphScenePayload | null>;
  readonly lastFramedWayIdRef: MutableRefObject<string | null>;
  readonly benchCancelRef: MutableRefObject<boolean>;
  readonly bundle: DaoBootstrapBundle | null;
  readonly masteryPopoverCluster: number | null;
  readonly masteryMode?: boolean;
  readonly cardPinned?: boolean;
  /** Items planned on any tab; Esc asks before it leaves them. */
  readonly pendingPlanCount?: number;
  readonly seedsOpen: boolean;
  readonly benchOpen: boolean;
  readonly glimpseModalOpen?: boolean;
  /** The glimpse modal is on screen and closes itself on Esc. */
  readonly hasGlimpseModalMounted?: boolean;
  /** The mastery popover is on screen and closes itself on Esc. */
  readonly hasMasteryPopoverMounted?: boolean;
  /** Closes the toolbar's topmost confirm or popover; returns whether there was one. */
  readonly toolbarEscUnwindRef?: RefObject<(() => boolean) | null>;
  readonly setMasteryMode?: Dispatch<SetStateAction<boolean>>;
  readonly onUnpinCard?: () => void;
  readonly onRequestLeave?: () => void;
  /** Runs when the world was reset or switched while the screen is open: drops the plans of every tab. */
  readonly onWorldReset?: () => void;
  readonly setBundle: Dispatch<SetStateAction<DaoBootstrapBundle | null>>;
  readonly setDaoState: Dispatch<SetStateAction<DaoDoView | null>>;
  readonly setPlayerPersonId: Dispatch<SetStateAction<string | null>>;
  readonly setPendingGlimpseLocal: Dispatch<SetStateAction<boolean>>;
  readonly setActiveTab: Dispatch<SetStateAction<DaoTabId>>;
  readonly setActiveWay: Dispatch<SetStateAction<DaoWayGraphView | null>>;
  readonly setSelectedNodeId: Dispatch<SetStateAction<number | null>>;
  readonly setSelectedWayNodeId: Dispatch<SetStateAction<number | null>>;
  readonly setPlannedRoute: Dispatch<SetStateAction<number[]>>;
  readonly setMasteryPopoverCluster: Dispatch<SetStateAction<number | null>>;
  readonly setSeedsOpen: Dispatch<SetStateAction<boolean>>;
  readonly setBenchOpen: Dispatch<SetStateAction<boolean>>;
  readonly setGlimpseModalOpen: Dispatch<SetStateAction<boolean>>;
  readonly setGlimpseModalSlot: Dispatch<SetStateAction<number | null>>;
  readonly setRootElements: Dispatch<SetStateAction<readonly string[]>>;
  readonly setLoadingMsg: Dispatch<SetStateAction<string>>;
  readonly setErrorMsg: Dispatch<SetStateAction<string | null>>;
  readonly setStatusMsg: Dispatch<SetStateAction<string>>;
  readonly onResetTooltips: () => void;
}

/** Manages Dao Do session bootstrap, subject resets, locale root sync, and safe keyboard events. */
export function useDaoSession(params: UseDaoSessionParams): void {
  const {
    subjectPersonId,
    locale,
    searchInputRef,
    bundleRef,
    mainPayloadRef,
    wayPayloadRef,
    lastFramedWayIdRef,
    benchCancelRef,
    bundle,
    masteryPopoverCluster,
    masteryMode = false,
    cardPinned = false,
    pendingPlanCount = 0,
    seedsOpen,
    benchOpen,
    glimpseModalOpen = false,
    hasGlimpseModalMounted = false,
    hasMasteryPopoverMounted = false,
    toolbarEscUnwindRef,
    setMasteryMode,
    onUnpinCard,
    onRequestLeave,
    onWorldReset,
    setBundle,
    setDaoState,
    setPlayerPersonId,
    setPendingGlimpseLocal,
    setActiveTab,
    setActiveWay,
    setSelectedNodeId,
    setSelectedWayNodeId,
    setPlannedRoute,
    setMasteryPopoverCluster,
    setSeedsOpen,
    setBenchOpen,
    setGlimpseModalOpen,
    setGlimpseModalSlot,
    setRootElements,
    setLoadingMsg,
    setErrorMsg,
    setStatusMsg,
    onResetTooltips,
  } = params;
  const { worldResetEpoch } = useWindowRuntimeEpoch();
  const wireLocale: Locale = locale === "vi" || locale === "zh_CN" || locale === "en_PSEUDO" ? locale : "en";

  // Keep FullScreenHost back-button visibility explicitly tagged with `"dao_do"` (`IC-W14-M4-INT-03`).
  useEffect(() => {
    syncFullScreenBackVisible(true, "dao_do");
    return () => syncFullScreenBackVisible(true, "dao_do");
  }, []);

  // A pending plan outlives this screen ("Keep"), so opening it must not clear one; only another world does.
  // Compared by value, not "first run": StrictMode runs mount effects twice.
  const planEpochRef = useRef(worldResetEpoch);
  useEffect(() => {
    if (planEpochRef.current === worldResetEpoch) return;
    planEpochRef.current = worldResetEpoch;
    setPlannedRoute([]);
    onWorldReset?.();
  }, [onWorldReset, setPlannedRoute, worldResetEpoch]);

  // Reset all subject-scoped UI state cleanly on subjectPersonId or world switch (`RC608-P0-02`, `RC8B-P1-10`).
  // A locale switch is not listed: the player keeps the tab, the plan and the open Way.
  useEffect(() => {
    setDaoState(null);
    setPendingGlimpseLocal(false);
    setActiveTab("dao_do");
    setActiveWay(null);
    wayPayloadRef.current = null;
    lastFramedWayIdRef.current = null;
    setSelectedNodeId(null);
    setSelectedWayNodeId(null);
    setMasteryPopoverCluster(null);
    setSeedsOpen(false);
    setBenchOpen(false);
    setGlimpseModalOpen(false);
    setGlimpseModalSlot(null);
    setErrorMsg(null);
    setStatusMsg("");
    onResetTooltips();
  }, [
    lastFramedWayIdRef,
    onResetTooltips,
    setActiveTab,
    setActiveWay,
    setBenchOpen,
    setDaoState,
    setErrorMsg,
    setGlimpseModalOpen,
    setGlimpseModalSlot,
    setMasteryPopoverCluster,
    setPendingGlimpseLocal,
    setSeedsOpen,
    setSelectedNodeId,
    setSelectedWayNodeId,
    setStatusMsg,
    subjectPersonId,
    wayPayloadRef,
    worldResetEpoch,
  ]);

  // A bundle belongs to one person in one world. A locale switch keeps it usable until its replacement is ready.
  useEffect(() => () => {
    benchCancelRef.current = true;
    const b = bundleRef.current;
    bundleRef.current = null;
    if (b !== null) void b.client.dispose();
  }, [benchCancelRef, bundleRef, subjectPersonId, worldResetEpoch]);

  // Bootstrap session + always fetch player person_id as defense-in-depth + auto-open pending glimpse (`RC608-P0-02`, `RC608-P1-19`).
  useEffect(() => {
    let cancelled = false;
    const l10n = getWindowL10n();
    const isLocaleRefresh = bundleRef.current !== null;
    void bootstrapDaoSession((msg) => { if (!cancelled) setLoadingMsg(msg); }, subjectPersonId, readDaoWireLocale(wireLocale)).then(
      (loaded) => {
        if (cancelled) { void loaded.client.dispose(); return; }
        const statHints = new Map<number, string>();
        for (const [id, meta] of loaded.catalogs.nodeMetaById) {
          const firstStat = meta.statKeys[0];
          if (firstStat !== undefined) statHints.set(id, firstStat);
        }
        mainPayloadRef.current = buildMainGraphPayload(
          loaded.topology,
          loaded.catalogs.edgeStyles,
          statHints,
          loaded.catalogs.nodeMetaById,
        );
        bundleRef.current = loaded;
        setBundle(loaded);
        setDaoState(loaded.state);
        setErrorMsg(null);
        if (subjectPersonId === null || loaded.state.is_player) {
          setPlayerPersonId(loaded.state.person_id);
        } else {
          void fetchDaoState(loaded.client, null)
            .then((playerView) => {
              if (!cancelled) setPlayerPersonId(playerView.person_id);
            })
            .catch((err: unknown) => warnBackgroundFailure("dao_player_state", err));
        }
        const pending = readPendingGlimpse(loaded.state);
        setPendingGlimpseLocal(pending);
        if (isLocaleRefresh) {
          // Cards and the open Way still carry the previous language; the host is asked again because an
          // English overlay has no Way name to put over a Chinese one.
          onResetTooltips();
          setLoadingMsg("");
          const openWayId = lastFramedWayIdRef.current;
          if (openWayId === null) {
            wayPayloadRef.current = null;
            setActiveWay(null);
            return;
          }
          void fetchWayGraph(loaded.client, openWayId, subjectPersonId)
            .then((way) => {
              const framed = lastFramedWayIdRef.current;
              if (cancelled || (framed !== null && framed !== openWayId)) return;
              wayPayloadRef.current = buildWayGraphPayload(way);
              setActiveWay(way);
            })
            .catch((err: unknown) => warnBackgroundFailure("dao_locale_way", err));
          return;
        }
        if (pending && (subjectPersonId === null || loaded.state.is_player)) {
          setActiveTab("the_way");
          const initialWayId = resolveInitialWayId(loaded.state, loaded.catalogs);
          if (initialWayId.length > 0) {
            void fetchWayGraph(loaded.client, initialWayId, subjectPersonId)
              .then((way) => {
                if (cancelled) return;
                wayPayloadRef.current = buildWayGraphPayload(way);
                setActiveWay(way);
                setSelectedWayNodeId(way.start_id);
              })
              .catch((err: unknown) => warnBackgroundFailure("dao_initial_way", err));
          }
        }
        setLoadingMsg(trUiText(locale, "Loading painted Dao Do medallions...", "Đang tải huy hiệu Đạo Đồ...", "正在加载道图徽记...", l10n));
      },
      (err: unknown) => {
        if (!cancelled) { setErrorMsg(err instanceof Error ? err.message : String(err)); setLoadingMsg(""); }
      },
    );
    return () => { cancelled = true; };
  }, [
    bundleRef,
    lastFramedWayIdRef,
    locale,
    mainPayloadRef,
    onResetTooltips,
    setActiveTab,
    setActiveWay,
    setBundle,
    setDaoState,
    setErrorMsg,
    setLoadingMsg,
    setPendingGlimpseLocal,
    setPlayerPersonId,
    setSelectedWayNodeId,
    subjectPersonId,
    wayPayloadRef,
    wireLocale,
    worldResetEpoch,
  ]);

  // Separate locale-reactive root-elements sync (`RC608-P0-02`).
  useEffect(() => {
    if (bundle === null) return undefined;
    let cancelled = false;
    void fetchPlayerRootElements(bundle.client, subjectPersonId, wireLocale).then((els) => {
      if (!cancelled) setRootElements(els);
    });
    return () => {
      cancelled = true;
    };
  }, [bundle, setRootElements, subjectPersonId, wireLocale]);

  // Cancelable Escape unwind (`IC-W16-M4-INT-01`, W25a, `RC-W4BCL01-01`):
  // popover/modal -> toolbar confirm or Tools -> pinned hover card -> mastery mode -> leave guard while a plan is
  // pending -> close DaoDoScreen. Esc never drops a plan by itself (v1 `cancel_inline`).
  // Listeners run in mount order and this one comes first, so it decides the order for the whole screen. It returns
  // `false` for a mounted modal: that modal's own listener is next, disarms or closes it, and always handles the key.
  useFullScreenEscUnwind(() => {
    if (glimpseModalOpen) {
      if (hasGlimpseModalMounted) return false;
      setGlimpseModalOpen(false);
      return true;
    }
    if (masteryPopoverCluster !== null) {
      if (hasMasteryPopoverMounted) return false;
      setMasteryPopoverCluster(null);
      return true;
    }
    if (seedsOpen) {
      setSeedsOpen(false);
      return true;
    }
    if (benchOpen) {
      benchCancelRef.current = true;
      setBenchOpen(false);
      return true;
    }
    if (toolbarEscUnwindRef?.current?.() === true) return true;
    if (cardPinned && onUnpinCard !== undefined) {
      onUnpinCard();
      return true;
    }
    if (masteryMode && setMasteryMode !== undefined) {
      setMasteryMode(false);
      return true;
    }
    if (pendingPlanCount > 0 && onRequestLeave !== undefined) {
      onRequestLeave();
      return true;
    }
    return false;
  });

  // Bubble-phase Ctrl+F and `M` Mastery Mode toggle (`RC16-8B-P1-04`).
  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      if (isImeComposingEvent(ev)) return;
      if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === "f") {
        const input = searchInputRef.current;
        if (input !== null) { ev.preventDefault(); input.focus(); input.select(); }
        return;
      }
      if (
        !ev.ctrlKey &&
        !ev.metaKey &&
        !ev.altKey &&
        (ev.key === "m" || ev.key === "M") &&
        setMasteryMode !== undefined &&
        !shouldSuppressHotkey(ev)
      ) {
        ev.preventDefault();
        setMasteryMode((v) => !v);
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [searchInputRef, setMasteryMode]);
}
