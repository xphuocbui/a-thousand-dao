/**
 * Shared chrome for plain and item tooltip cards: the lock / close cluster and the nested-card
 * breadcrumb strip. The cluster keeps one fixed width in every state, so locking any card or
 * opening a child never re-wraps the title or moves the card.
 */

import { Fragment, type CSSProperties, type ReactNode } from "react";
import type { TooltipView } from "@ttd/bridge-types";
import type { L10nStore } from "../../l10n/index.js";
import { TOOLTIP_BADGE_STYLE, TooltipLockRing, localizedTipLabel } from "./TooltipLockRing.js";
import type { TooltipLevel } from "./tooltip_chain.js";
import { formatTooltipTitle, isPendingLoadingView } from "./tooltip_layout.js";

const LOCK_SLOT_STYLE: CSSProperties = {
  width: 16, height: 16, flex: "none", display: "inline-flex", alignItems: "center", justifyContent: "center",
};

const CLOSE_SLOT_STYLE: CSSProperties = { width: 24, height: 24, flex: "none" };

const CRUMB_STRIP_STYLE: CSSProperties = {
  display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, marginBottom: 5,
  fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)",
};

export interface TooltipHeaderControlsProps {
  readonly levelIdx: number;
  readonly locked: boolean;
  /** Pass-through cards (`pointerEvents: "none"`) get no countdown ring, since resting on one cannot lock it. */
  readonly interactive: boolean;
  /** Hover-lock delay in seconds; `0` when the lock timer is off. */
  readonly lockDelay: number;
  readonly l10n?: L10nStore | undefined;
  /** Closes this card and every card opened from it. */
  readonly onClose: () => void;
}

/** Lock state (countdown ring, then brass pin) and, once locked, `×` for one tooltip card. */
export function TooltipHeaderControls({
  levelIdx, locked, interactive, lockDelay, l10n, onClose,
}: TooltipHeaderControlsProps): ReactNode {
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 4, flex: "none" }} data-testid={`tooltip-controls-${levelIdx}`}>
      <span style={LOCK_SLOT_STYLE}>
        {locked ? (
          <img
            src="/assets/ui/ornaments/tooltip_pin_brass.png"
            alt={localizedTipLabel(l10n, "ui.common.locked", "Locked", "Đã khóa", "已锁定")}
            width={16}
            height={16}
            data-testid={`tooltip-locked-${levelIdx}`}
            style={{ width: 16, height: 16, objectFit: "contain" }}
          />
        ) : (
          interactive && lockDelay > 0 && <TooltipLockRing levelIdx={levelIdx} lockDelay={lockDelay} />
        )}
      </span>
      {locked ? (
        <button
          type="button"
          className="ttd-chrome-btn"
          style={CLOSE_SLOT_STYLE}
          data-testid={`tooltip-close-${levelIdx}`}
          aria-label={localizedTipLabel(l10n, "ui.common.close", "Close tooltip", "Đóng chú giải", "关闭提示")}
          aria-keyshortcuts="Escape"
          onClick={(ev) => {
            ev.stopPropagation();
            onClose();
          }}
        >
          ×
        </button>
      ) : (
        <span aria-hidden="true" style={CLOSE_SLOT_STYLE} />
      )}
    </div>
  );
}

/** Ancestor indices shown in the breadcrumb strip: all of them up to two, else first and nearest. */
export function resolveCrumbIndices(levelIdx: number): readonly number[] {
  if (levelIdx <= 0) return [];
  if (levelIdx === 1) return [0];
  return levelIdx === 2 ? [0, 1] : [0, levelIdx - 1];
}

export interface TooltipBreadcrumbsProps {
  readonly levels: readonly TooltipLevel<TooltipView>[];
  readonly levelIdx: number;
  readonly depthMax: number;
  readonly l10n?: L10nStore | undefined;
  /** Returns to ancestor card `idx`, closing everything opened from it. */
  readonly onReturnTo: (idx: number) => void;
}

/** Path back to the cards this one was opened from, plus its depth. Root cards render nothing. */
export function TooltipBreadcrumbs({ levels, levelIdx, depthMax, l10n, onReturnTo }: TooltipBreadcrumbsProps): ReactNode {
  const indices = resolveCrumbIndices(levelIdx);
  if (indices.length === 0) return null;
  return (
    <div style={CRUMB_STRIP_STYLE}>
      <nav
        aria-label={localizedTipLabel(l10n, "ui.tooltip.trail", "Opened from", "Mở từ", "来源")}
        data-testid={`tooltip-breadcrumbs-${levelIdx}`}
        style={{ display: "flex", alignItems: "center", gap: 4, minWidth: 0 }}
      >
        {indices.map((idx, pos) => {
          const level = levels[idx];
          if (level === undefined) return null;
          const skipped = pos > 0 && idx - (indices[pos - 1] ?? 0) > 1;
          return (
            <Fragment key={idx}>
              {pos > 0 && <span aria-hidden="true">{skipped ? "› … ›" : "›"}</span>}
              <button
                type="button"
                className="ttd-tooltip-crumb"
                data-testid={`tooltip-crumb-${levelIdx}-${idx}`}
                onClick={(ev) => {
                  ev.stopPropagation();
                  onReturnTo(idx);
                }}
              >
                {formatTooltipTitle(level.content, isPendingLoadingView(level.content), l10n)}
              </button>
            </Fragment>
          );
        })}
      </nav>
      <span style={{ ...TOOLTIP_BADGE_STYLE, flex: "none" }} data-testid={`tooltip-depth-${levelIdx}`}>
        {levelIdx + 1}/{depthMax}
      </span>
    </div>
  );
}
