/**
 * Unified right-column docked plate stacking `FirstStepsCard` directly above
 * `OutlinerPanel` right beneath `WindowIconRail` (`Z2`), anchored via the live
 * `--ttd-rail-bottom-y` CSS custom property published by `WindowIconRail` (`V03-01..V03-04`).
 *
 * Extracted from `App.tsx` so `App.tsx` stays comfortably below 570 LOC.
 * Strictly uses Rosewood CSS custom properties (ZERO raw `#hex`, ZERO `three`).
 */

import { useEffect, useRef, useState, type CSSProperties } from "react";
import type { OutlinerEntry } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform, type L10nStore } from "../../l10n/index.js";
import {
  FirstStepsCard,
  shouldShowFirstStepsCard,
  type FirstStepId,
} from "../outliner/FirstStepsCard.js";
import { OutlinerPanel } from "../outliner/OutlinerPanel.js";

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
  readonly selectedProvinceId: number;
  readonly selectedProvinceName: string;
  readonly busy: boolean;
  readonly onActivateFirstStep: (stepId: FirstStepId) => void;
  readonly onDismissFirstSteps: () => void;
  readonly onAddPin: (pinId: string) => void;
  readonly onRemovePin: (pinId: string) => void;
  readonly onJumpTile: (tile: readonly [number, number], pinId: string) => void;
  readonly onHoverPin: (pinId: string, x: number, y: number) => void;
  readonly onLeavePin: () => void;
  readonly onCloseOutliner: () => void;
}

const PLATE_POSITION_STYLE: CSSProperties = {
  top: "calc(var(--ttd-rail-bottom-y, 638px) + 6px)",
  maxHeight: "calc(100vh - var(--ttd-rail-bottom-y, 638px) - 140px)",
};

const STACK_TOGGLE_BAR_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 6,
  padding: "2px 4px",
  borderRadius: 3,
  backgroundColor: "var(--ttd-outliner-heading-bg)",
  border: "1px solid var(--ttd-rail-divider)",
  color: "var(--ttd-gold-text)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
  cursor: "pointer",
  flexShrink: 0,
};

const SCROLL_CUE_STYLE: CSSProperties = {
  position: "sticky",
  bottom: 0,
  left: 0,
  right: 0,
  padding: "2px 6px",
  textAlign: "center",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
  color: "var(--ttd-gold-tab)",
  background: "linear-gradient(180deg, transparent 0%, var(--ttd-outliner-plate-bg) 45%)",
  borderTop: "1px solid var(--ttd-rail-divider)",
  pointerEvents: "none",
  flexShrink: 0,
};

function stackTx(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

/** Docked 228px Rosewood right-column plate uniting FirstStepsCard + Outliner below Z2. */
export function RightRailStack({
  open,
  worldLoaded,
  observerMode,
  devStripOpen = false,
  locale,
  l10n,
  newPlayerHints,
  firstStepsDismissed,
  firstStepsDone,
  elapsedSeasons,
  items,
  pinnedIds,
  abodeTile = null,
  playerTile = null,
  homePlaceName = null,
  selectedProvinceId,
  selectedProvinceName,
  busy,
  onActivateFirstStep,
  onDismissFirstSteps,
  onAddPin,
  onRemovePin,
  onJumpTile,
  onHoverPin,
  onLeavePin,
  onCloseOutliner,
}: RightRailStackProps) {
  const [stackCollapsed, setStackCollapsed] = useState(false);
  const [hasMoreBelow, setHasMoreBelow] = useState(false);
  const plateRef = useRef<HTMLDivElement | null>(null);

  const showFirstSteps = shouldShowFirstStepsCard({
    worldLoaded,
    observerMode,
    dismissed: firstStepsDismissed,
    newPlayerHints,
    doneIds: firstStepsDone,
    ...(elapsedSeasons !== undefined ? { elapsedSeasons } : {}),
  });

  const visible = worldLoaded && !observerMode && (open || showFirstSteps);

  useEffect(() => {
    if (!visible || stackCollapsed) {
      setHasMoreBelow(false);
      return undefined;
    }
    const el = plateRef.current;
    if (el === null) return undefined;
    const syncOverflow = (): void => {
      const overflow = el.scrollHeight > el.clientHeight + 2 && el.scrollTop + el.clientHeight < el.scrollHeight - 2;
      setHasMoreBelow(overflow);
    };
    syncOverflow();
    if (typeof ResizeObserver === "undefined") return undefined;
    const obs = new ResizeObserver(syncOverflow);
    obs.observe(el);
    return () => obs.disconnect();
  }, [visible, stackCollapsed, open, showFirstSteps, items.length, firstStepsDone.length]);

  if (!visible) {
    return null;
  }

  return (
    <div
      ref={plateRef}
      className="ttd-right-rail-plate"
      style={PLATE_POSITION_STYLE}
      data-testid="right-rail-plate"
      data-collapsed={stackCollapsed ? "true" : "false"}
      onScroll={(ev) => {
        const el = ev.currentTarget;
        setHasMoreBelow(
          el.scrollHeight > el.clientHeight + 2 && el.scrollTop + el.clientHeight < el.scrollHeight - 2,
        );
      }}
    >
      {showFirstSteps && open && (
        <button
          type="button"
          style={STACK_TOGGLE_BAR_STYLE}
          aria-expanded={!stackCollapsed}
          data-testid="btn-right-rail-stack-toggle"
          onClick={() => setStackCollapsed((prev) => !prev)}
        >
          <span>
            {stackCollapsed
              ? stackTx(locale, "Show Guide & Outliner", "Hiện Khởi Đầu & Sổ ghi", "展开指引与速览")
              : stackTx(locale, "Guide & Outliner", "Khởi Đầu & Sổ ghi", "指引与速览")}
          </span>
          <span aria-hidden="true">{stackCollapsed ? "+" : "−"}</span>
        </button>
      )}

      {!stackCollapsed && (
        <>
          <FirstStepsCard
            visible={showFirstSteps}
            doneIds={firstStepsDone}
            locale={locale}
            {...(l10n !== undefined ? { l10n } : {})}
            onActivateStep={onActivateFirstStep}
            onDismiss={onDismissFirstSteps}
          />

          <OutlinerPanel
            open={open}
            docked
            devStripOpen={devStripOpen}
            items={items}
            pinnedIds={pinnedIds}
            abodeTile={abodeTile}
            playerTile={playerTile}
            homePlaceName={homePlaceName}
            selectedProvinceId={selectedProvinceId}
            selectedProvinceName={selectedProvinceName}
            busy={busy}
            {...(l10n !== undefined ? { l10n } : {})}
            onAddPin={onAddPin}
            onRemovePin={onRemovePin}
            onJumpTile={onJumpTile}
            onHoverPin={onHoverPin}
            onLeavePin={onLeavePin}
            onClose={onCloseOutliner}
          />

          {hasMoreBelow && (
            <div style={SCROLL_CUE_STYLE} data-testid="right-rail-scroll-cue" aria-hidden="true">
              {stackTx(locale, "Scroll for more", "Cuộn để xem thêm", "向下滚动查看更多")}
            </div>
          )}
        </>
      )}
    </div>
  );
}
