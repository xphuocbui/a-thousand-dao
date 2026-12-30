/**
 * Unified right-column docked plate stacking `FirstStepsCard` directly above
 * `OutlinerPanel` right beneath `WindowIconRail` (`Z2`), matching v1 `outliner_panel.gd`
 * with ZERO extra `"Guide & Outliner"` wrapper header.
 *
 * The plate is measured between the rail above and the turn dock below. When that gap is short
 * (`1280x720`, `1600x900`) the First Steps card folds to its next step so the Outliner still shows.
 */

import { useEffect, useLayoutEffect, useRef, useState, type CSSProperties } from "react";
import type { OutlinerEntry } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform, type L10nStore } from "../../l10n/index.js";
import { FIRST_STEPS_IDS, FirstStepsCard, shouldShowFirstStepsCard, type FirstStepId } from "../outliner/FirstStepsCard.js";
import { OutlinerPanel } from "../outliner/OutlinerPanel.js";
import { shouldFoldFirstSteps } from "./hud_layout_math.js";

export interface RightRailStackProps {
  readonly open: boolean;
  readonly worldLoaded: boolean;
  readonly observerMode: boolean;
  readonly devStripOpen?: boolean;
  readonly locale: string;
  readonly l10n?: L10nStore;
  readonly newPlayerHints: boolean;
  readonly firstStepsDismissed: boolean;
  readonly firstStepsDone: readonly string[];
  readonly elapsedSeasons?: number;
  readonly items: readonly OutlinerEntry[];
  readonly pinnedIds: readonly string[];
  readonly abodeTile?: readonly [number, number] | null;
  readonly playerTile?: readonly [number, number] | null;
  readonly homePlaceName?: string | null;
  readonly abodeEtaSeasons?: number | null;
  readonly sectId?: string | null;
  readonly sectSeatName?: string | null;
  readonly sectSeatTile?: readonly [number, number] | null;
  readonly sectSeatEtaSeasons?: number | null;
  readonly selectedProvinceId: number;
  readonly selectedProvinceName: string;
  readonly busy: boolean;
  readonly onActivateFirstStep: (stepId: FirstStepId) => void;
  readonly onDismissFirstSteps: () => void;
  readonly onAddPin: (pinId: string) => void;
  readonly onRemovePin: (pinId: string) => void;
  readonly onJumpTile: (tile: readonly [number, number], pinId: string) => void;
  readonly onOpenWindow?: (kind: string, subject?: string, section?: string) => void;
  readonly onHoverPin: (pinId: string, x: number, y: number) => void;
  readonly onLeavePin: () => void;
  readonly onCloseOutliner: () => void;
}

const PLATE_POSITION_STYLE: CSSProperties = {
  top: "calc(var(--ttd-rail-bottom-y, 638px) + 6px)",
  maxHeight: "calc(100vh - var(--ttd-rail-bottom-y, 638px) - 140px)",
};

const SCROLL_CUE_STYLE: CSSProperties = {
  padding: "2px 6px",
  textAlign: "center",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
  color: "var(--ttd-gold-tab)",
  borderTop: "1px solid var(--ttd-rail-divider)",
  pointerEvents: "none",
  flexShrink: 0,
};

const STEPS_TOGGLE_STYLE: CSSProperties = {
  width: "100%", minHeight: 20, padding: "1px 6px", borderRadius: 3, cursor: "pointer",
  border: "1px solid var(--ttd-rail-full-border)", backgroundColor: "transparent",
  color: "var(--ttd-outliner-collapse-fg)", fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-xs)", fontWeight: 600,
};

/** Gap kept between the plate and the turn dock. */
const PLATE_DOCK_GAP_PX = 10;

/** Free height from the plate top down to the turn dock, or to its usual top edge when the dock is absent. */
function measurePlateSpace(plate: HTMLElement): number {
  const dockTop = document.querySelector('[data-testid="turn-controls"]')?.getBoundingClientRect().top ?? window.innerHeight - 124;
  return Math.max(0, Math.floor(dockTop - PLATE_DOCK_GAP_PX - plate.getBoundingClientRect().top));
}

function stackTx(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

/** Docked 228px Rosewood right-column plate uniting FirstStepsCard + Outliner below Z2. */
export function RightRailStack({
  open, worldLoaded, observerMode, devStripOpen = false, locale, l10n, newPlayerHints,
  firstStepsDismissed, firstStepsDone, elapsedSeasons, items, pinnedIds, abodeTile = null,
  playerTile = null, homePlaceName = null, abodeEtaSeasons = null, sectId = null, sectSeatName = null,
  sectSeatTile = null, sectSeatEtaSeasons = null, selectedProvinceId, selectedProvinceName, busy,
  onActivateFirstStep, onDismissFirstSteps,
  onAddPin, onRemovePin, onJumpTile, onOpenWindow, onHoverPin, onLeavePin, onCloseOutliner,
}: RightRailStackProps) {
  const [hasMoreBelow, setHasMoreBelow] = useState(false);
  const [fit, setFit] = useState<{ readonly spacePx: number; readonly outlinerPx: number } | null>(null);
  const [stepsExpanded, setStepsExpanded] = useState(false);
  const plateRef = useRef<HTMLDivElement | null>(null);
  const scrollRef = useRef<HTMLDivElement | null>(null);
  const cueRef = useRef<HTMLDivElement | null>(null);

  const showFirstSteps = shouldShowFirstStepsCard({
    worldLoaded, observerMode, dismissed: firstStepsDismissed, newPlayerHints, doneIds: firstStepsDone,
    ...(elapsedSeasons !== undefined ? { elapsedSeasons } : {}),
  });

  const visible = worldLoaded && !observerMode && (open || showFirstSteps);

  const canFold = showFirstSteps && open && fit !== null && shouldFoldFirstSteps(fit.spacePx, fit.outlinerPx);
  const folded = canFold && !stepsExpanded;
  const hiddenSteps = FIRST_STEPS_IDS.length - 1;

  // Window resizes, the rail switching between its labelled and compact forms, and a taller turn dock all move the gap.
  useLayoutEffect(() => {
    const plate = plateRef.current;
    if (!visible || plate === null) return undefined;
    const outliner = plate.querySelector<HTMLElement>('[data-testid="outliner-panel"]');
    const measure = (): void => {
      const next = { spacePx: measurePlateSpace(plate), outlinerPx: outliner?.offsetHeight ?? 0 };
      setFit((prev) => (prev?.spacePx === next.spacePx && prev.outlinerPx === next.outlinerPx ? prev : next));
    };
    measure();
    window.addEventListener("resize", measure);
    if (typeof ResizeObserver === "undefined") return () => window.removeEventListener("resize", measure);
    const obs = new ResizeObserver(measure);
    for (const id of ["shell-window-launchers", "turn-controls"]) {
      const el = document.querySelector(`[data-testid="${id}"]`);
      if (el !== null) obs.observe(el);
    }
    if (outliner !== null) obs.observe(outliner);
    return () => { window.removeEventListener("resize", measure); obs.disconnect(); };
  }, [visible, open]);

  const syncOverflow = (): void => {
    const el = scrollRef.current;
    // The cue takes a row of its own, so content that fits without it must not keep it alive.
    const cueRowPx = cueRef.current !== null ? cueRef.current.offsetHeight + 6 : 0;
    setHasMoreBelow(el !== null && el.scrollHeight > el.clientHeight + cueRowPx + 2 && el.scrollTop + el.clientHeight < el.scrollHeight - 2);
  };
  useEffect(() => {
    const el = scrollRef.current;
    if (!visible || el === null) { setHasMoreBelow(false); return undefined; }
    syncOverflow();
    if (typeof ResizeObserver === "undefined") return undefined;
    const obs = new ResizeObserver(syncOverflow);
    obs.observe(el);
    for (const child of Array.from(el.children)) obs.observe(child);
    return () => obs.disconnect();
  }, [visible, open, showFirstSteps, folded, items.length, firstStepsDone.length]);

  if (!visible) return null;

  return (
    <div
      ref={plateRef}
      className="ttd-right-rail-plate"
      style={fit !== null ? { ...PLATE_POSITION_STYLE, maxHeight: fit.spacePx } : PLATE_POSITION_STYLE}
      data-testid="right-rail-plate"
      data-steps-folded={folded ? "true" : "false"}
    >
      <div ref={scrollRef} className="ttd-right-rail-scroll" data-testid="right-rail-scroll" onScroll={syncOverflow}>
      <FirstStepsCard
        visible={showFirstSteps}
        doneIds={firstStepsDone}
        locale={locale}
        {...(l10n !== undefined ? { l10n } : {})}
        onActivateStep={onActivateFirstStep}
        onDismiss={onDismissFirstSteps}
      />
      {canFold && (
        <button
          type="button"
          style={STEPS_TOGGLE_STYLE}
          aria-expanded={!folded}
          data-testid="btn-first-steps-fold"
          onClick={() => setStepsExpanded((v) => !v)}
        >
          {folded
            ? stackTx(locale, `Show ${hiddenSteps} more`, `Xem thêm ${hiddenSteps} mục`, `展开其余 ${hiddenSteps} 项`)
            : stackTx(locale, "Show less", "Thu gọn", "收起")}
        </button>
      )}

      <OutlinerPanel
        open={open}
        docked
        devStripOpen={devStripOpen}
        items={items}
        pinnedIds={pinnedIds}
        abodeTile={abodeTile}
        playerTile={playerTile}
        homePlaceName={homePlaceName}
        abodeEtaSeasons={abodeEtaSeasons}
        sectId={sectId}
        sectSeatName={sectSeatName}
        sectSeatTile={sectSeatTile}
        sectSeatEtaSeasons={sectSeatEtaSeasons}
        selectedProvinceId={selectedProvinceId}
        selectedProvinceName={selectedProvinceName}
        busy={busy}
        {...(l10n !== undefined ? { l10n } : {})}
        onAddPin={onAddPin}
        onRemovePin={onRemovePin}
        onJumpTile={onJumpTile}
        {...(onOpenWindow !== undefined ? { onOpenWindow } : {})}
        onHoverPin={onHoverPin}
        onLeavePin={onLeavePin}
        onClose={onCloseOutliner}
      />
      </div>

      {hasMoreBelow && (
        <div ref={cueRef} style={SCROLL_CUE_STYLE} data-testid="right-rail-scroll-cue" aria-hidden="true">
          {stackTx(locale, "Scroll for more", "Cuộn để xem thêm", "向下滚动查看更多")}
        </div>
      )}
    </div>
  );
}
