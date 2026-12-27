/**
 * Shared v1 `FullScreenHost._column` centered parchment shell (`IC-W20-03`).
 *
 * Renders dark `#0e0704` tiled `tex_rosewood.png` gutters framing a centered
 * `.ttd-kit-frame-window` matte v1 parchment column with optional pinned
 * `stickyHeader`, `footer`, and `<WindowHostFooter>` portal slot.
 *
 * No Double-Wrap Contract: `ShellWindowHosts.tsx` renders ONLY the TopHudBar-cleared
 * viewport container + single `FullScreenTopBar`, and each of the 6 parchment
 * full-screen routes (`abode`, `refining`, `talismans`, `auction`, `tribulation`,
 * `succession`) renders `<FullScreenParchmentShell>` directly with zero duplicate header.
 */

import { useState, type ReactNode } from "react";
import { WindowHostFooterSlotProvider } from "../shell/WindowHostFooterContext.js";

export const FULL_SCREEN_COLUMN_WIDTHS: Readonly<Record<string, number>> = {
  abode: 1440,
  refining: 1440,
  talismans: 1440,
  succession: 1440,
  tribulation: 1360,
  auction: 1200,
  default: 900,
};

export interface FullScreenParchmentShellProps {
  readonly columnWidth?: number;
  readonly kind?: string;
  readonly stickyHeader?: ReactNode;
  readonly footer?: ReactNode;
  readonly testId?: string;
  readonly children: ReactNode;
}

/** Resolves the canonical v1 column width for a full-screen route `kind`. */
export function resolveFullScreenColumnWidth(kind?: string, explicitWidth?: number): number {
  if (explicitWidth !== undefined && Number.isFinite(explicitWidth) && explicitWidth > 0) {
    return Math.round(explicitWidth);
  }
  if (kind !== undefined && FULL_SCREEN_COLUMN_WIDTHS[kind] !== undefined) {
    return FULL_SCREEN_COLUMN_WIDTHS[kind];
  }
  return FULL_SCREEN_COLUMN_WIDTHS["default"] ?? 900;
}

/** Centered `WindowPanel` matte parchment column flanked by dark rosewood gutters. */
export function FullScreenParchmentShell({
  columnWidth,
  kind,
  stickyHeader,
  footer,
  testId = "fullscreen-parchment-shell",
  children,
}: FullScreenParchmentShellProps) {
  const [footerSlotEl, setFooterSlotEl] = useState<HTMLDivElement | null>(null);
  const resolvedWidth = resolveFullScreenColumnWidth(kind, columnWidth);

  return (
    <WindowHostFooterSlotProvider footerSlotEl={footerSlotEl} kind={kind ?? null}>
      <div
        className="ttd-fullscreen-parchment-backdrop"
        data-testid={testId}
        data-column-width={resolvedWidth}
      >
        <div
          className="ttd-fullscreen-parchment-column ttd-kit-frame-window"
          style={{ width: `min(100%, ${resolvedWidth}px)` }}
        >
          <div className="ttd-kit-frame-window-content ttd-parchment-window">
            {stickyHeader !== undefined && (
              <div
                style={{
                  flexShrink: 0,
                  borderBottom: "1px solid var(--ttd-parchment-border)",
                  backgroundColor: "var(--ttd-parchment-base)",
                }}
              >
                {stickyHeader}
              </div>
            )}

            <div
              style={{
                flex: 1,
                minHeight: 0,
                overflowY: "auto",
                padding: 12,
                display: "flex",
                flexDirection: "column",
                gap: 10,
              }}
            >
              {children}
            </div>

            {footer !== undefined && (
              <div className="ttd-window-footer-slot">{footer}</div>
            )}
            <div
              ref={setFooterSlotEl}
              id="ttd-window-footer-slot"
              className="ttd-window-footer-slot"
            />
          </div>
        </div>
      </div>
    </WindowHostFooterSlotProvider>
  );
}
