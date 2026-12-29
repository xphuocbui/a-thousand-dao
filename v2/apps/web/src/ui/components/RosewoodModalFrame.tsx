/**
 * Shared Song-Ming Rosewood 9-slice modal & drawer frame (`IC-W20-02`).
 *
 * Wraps overlays (`GameMenuOverlay`, `SettingsModal`, `EventDialogueModal`,
 * `PerkPickerOverlay`, `TitleNewGameModal`, `CompanionMaterialPicker`,
 * `WayGlimpseModal`, `PlacesPanelOverlay`, `GodModeDrawer`, `ObserverJournalOverlay`)
 * in `.ttd-kit-frame-window`, carved `#24150E` `HeaderPlaque`, optional unobstructed
 * `sceneSlot` with all 4 `22x22` brass corners, filigree divider, and pinned `footer`.
 *
 * Window sub-modals pass `portal`: the frame then mounts on `document.body` (outside the
 * drawer / full-screen stacking context), traps focus, and joins the shell's Escape stack.
 */

import { useId, useRef, type CSSProperties, type ReactNode, type RefObject } from "react";
import { createPortal } from "react-dom";
import {
  SHELL_OVERLAY_TRAP_RANK,
  WINDOW_MODAL_TRAP_RANK,
  useModalEscLayer,
  useModalFocusTrap,
} from "../overlays/modal_focus.js";
import { uiText, type UiLang } from "./panel_styles.js";
import { useWindowLocale } from "./window_runtime.js";

export interface RosewoodModalFrameProps {
  readonly width: number | string;
  readonly maxWidth?: number | string;
  readonly maxHeight?: number | string;
  readonly title: ReactNode;
  readonly locale?: UiLang;
  readonly emblemUrl?: string;
  readonly portraitUrl?: string;
  readonly badges?: ReactNode;
  readonly headerRight?: ReactNode;
  readonly sceneSlot?: ReactNode;
  readonly footer?: ReactNode;
  readonly backdrop?: boolean;
  readonly anchorStyle?: CSSProperties;
  readonly scrimClose?: boolean;
  readonly onClose?: () => void;
  readonly closeDisabled?: boolean;
  readonly closeTestId?: string;
  readonly testId: string;
  readonly backdropTestId?: string;
  readonly zIndexVar?: string;
  readonly variant?: "parchment" | "dark";
  readonly showCorners?: boolean;
  /** Mounts on `document.body` with a built-in focus trap and Escape handling via `onClose`. */
  readonly portal?: boolean;
  /** Traps focus in the frame (default: `portal`). Callers that portal themselves set it explicitly. */
  readonly trapFocus?: boolean;
  /** Focus-trap rank (default: window sub-modal when `portal`, else shell overlay). */
  readonly trapRank?: number;
  /** Control focused on open when the frame traps focus (defaults to the first focusable). */
  readonly initialFocusRef?: RefObject<HTMLElement | null>;
  readonly role?: "dialog" | "alertdialog";
  readonly children: ReactNode;
}

const CORNER_URL = "/assets/ui/ornaments/corner_flourish_brass.png";

function FourBrassCorners() {
  return (
    <>
      <img src={CORNER_URL} alt="" aria-hidden="true" className="ttd-kit-corner-tl" />
      <img src={CORNER_URL} alt="" aria-hidden="true" className="ttd-kit-corner-tr" />
      <img src={CORNER_URL} alt="" aria-hidden="true" className="ttd-kit-corner-bl" />
      <img src={CORNER_URL} alt="" aria-hidden="true" className="ttd-kit-corner-br" />
    </>
  );
}

/** Framed Song-Ming modal/overlay shell with 9-slice `frame_window` chrome and optional backdrop. */
export function RosewoodModalFrame({
  width,
  maxWidth = "calc(100vw - 32px)",
  maxHeight = "calc(100vh - 48px)",
  title,
  locale,
  emblemUrl,
  portraitUrl,
  badges,
  headerRight,
  sceneSlot,
  footer,
  backdrop = true,
  anchorStyle,
  scrimClose = false,
  onClose,
  closeDisabled = false,
  closeTestId,
  testId,
  backdropTestId,
  portal = false,
  zIndexVar = portal ? "--ttd-z-window-modal" : "--ttd-z-game-menu",
  variant = "parchment",
  showCorners = false,
  trapFocus = portal,
  trapRank = portal ? WINDOW_MODAL_TRAP_RANK : SHELL_OVERLAY_TRAP_RANK,
  initialFocusRef,
  role = "dialog",
  children,
}: RosewoodModalFrameProps) {
  const titleId = useId();
  const dialogRef = useRef<HTMLElement | null>(null);
  useModalFocusTrap(dialogRef, trapFocus, { rank: trapRank, initialFocusRef });
  useModalEscLayer(() => {
    if (!closeDisabled) onClose?.();
  }, portal);
  const activeLocale = useWindowLocale();
  const resolvedLocale: UiLang = locale ?? activeLocale;
  const closeAriaLabel = uiText(resolvedLocale, "Close", "Đóng", "关闭");
  const zIndexValue = `var(${zIndexVar}, 80)`;
  const iconSrc = emblemUrl ?? portraitUrl ?? null;

  const dialogStyle: CSSProperties = {
    position: backdrop ? "relative" : "fixed",
    width,
    maxWidth,
    maxHeight,
    display: "flex",
    flexDirection: "column",
    zIndex: backdrop ? undefined : zIndexValue,
    ...anchorStyle,
  };

  const bodyClassName = variant === "parchment" ? "ttd-parchment-window" : undefined;
  const bodyStyle: CSSProperties = {
    flex: 1,
    minHeight: 0,
    overflowY: "auto",
    padding: 12,
    backgroundColor: variant === "dark" ? "var(--ttd-lacquer-bg)" : undefined,
    color: variant === "dark" ? "var(--ttd-gold-text)" : "var(--ttd-ink-dark)",
  };

  const dialogNode = (
    <section
      ref={dialogRef}
      role={role}
      aria-labelledby={titleId}
      aria-modal={backdrop ? "true" : undefined}
      className="ttd-kit-frame-window ttd-kit-card-framed ttd-modal-enter"
      style={dialogStyle}
      data-testid={testId}
      data-variant={variant}
      onClick={(ev) => ev.stopPropagation()}
    >
      <div className="ttd-kit-frame-window-content">
        <header
          className="ttd-window-header ttd-kit-header-ribbon"
          style={{ gap: 8, padding: "4px 10px" }}
        >
          {iconSrc !== null && (
            <span
              aria-hidden="true"
              style={{
                width: 30,
                height: 30,
                display: "inline-flex",
                alignItems: "center",
                justifyContent: "center",
                borderRadius: 2,
                backgroundColor: "var(--ttd-lacquer-deep)",
                border: "1px solid var(--ttd-brass-bright)",
                overflow: "hidden",
                flexShrink: 0,
              }}
            >
              <img
                src={iconSrc}
                alt=""
                width={portraitUrl !== undefined && emblemUrl === undefined ? 28 : 22}
                height={portraitUrl !== undefined && emblemUrl === undefined ? 28 : 22}
                style={{
                  objectFit: portraitUrl !== undefined && emblemUrl === undefined ? "cover" : "contain",
                  display: "block",
                }}
              />
            </span>
          )}
          <div style={{ flex: 1, minWidth: 0, display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
            <strong
              id={titleId}
              className="ttd-heading-on-wood"
              style={{
                fontFamily: "var(--ttd-font-heading)",
                fontSize: "var(--ttd-text-heading)",
                fontWeight: 600,
                color: "var(--ttd-gold-text)",
                letterSpacing: "0.02em",
                overflow: "hidden",
                textOverflow: "ellipsis",
                whiteSpace: "nowrap",
              }}
            >
              {title}
            </strong>
            {badges}
          </div>
          {headerRight}
          {onClose !== undefined && (
            <button
              type="button"
              className="ttd-chrome-btn"
              style={{ flexShrink: 0 }}
              disabled={closeDisabled}
              onClick={onClose}
              data-testid={closeTestId}
              aria-label={closeAriaLabel}
            >
              ×
            </button>
          )}
        </header>

        {sceneSlot !== undefined && (
          <div
            className="ttd-kit-card-framed"
            style={{
              position: "relative",
              flexShrink: 0,
              overflow: "hidden",
              borderBottom: "1px solid var(--ttd-brass-bright)",
              backgroundColor: "var(--ttd-lacquer-deep)",
            }}
          >
            {sceneSlot}
            <FourBrassCorners />
          </div>
        )}

        {/* The corners sit beside the scrolling body, not in it, so they stay pinned while it scrolls. */}
        <div style={{ position: "relative", flex: 1, minHeight: 0, display: "flex", flexDirection: "column" }}>
          <div className={bodyClassName} style={bodyStyle}>
            {children}
          </div>
          {showCorners && <FourBrassCorners />}
        </div>

        {footer !== undefined && (
          <div
            style={{
              display: "flex",
              flexDirection: "column",
              flexShrink: 0,
              backgroundColor: variant === "dark" ? "var(--ttd-lacquer-header)" : "var(--ttd-parchment-base)",
              borderTop: "1px solid var(--ttd-brass-line)",
            }}
          >
            <span className="ttd-filigree-rule" aria-hidden="true" />
            <div style={{ display: "flex", alignItems: "center", gap: 8, padding: "6px 12px" }}>
              {footer}
            </div>
          </div>
        )}
      </div>
    </section>
  );

  if (!backdrop) {
    return dialogNode;
  }

  const modalNode = (
    <div
      className="ttd-modal-backdrop"
      style={{ zIndex: zIndexValue }}
      data-testid={backdropTestId}
      onClick={() => {
        if (scrimClose && !closeDisabled && onClose !== undefined) {
          onClose();
        }
      }}
    >
      {dialogNode}
    </div>
  );
  return portal && typeof document !== "undefined" ? createPortal(modalNode, document.body) : modalNode;
}
