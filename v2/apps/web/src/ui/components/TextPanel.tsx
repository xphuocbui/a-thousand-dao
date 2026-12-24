/**
 * Scrollable rich-markup prose panel mirroring `text_panel.gd`.
 *
 * Parses inline `[[key|shown]]` links and `[i]...[/i]` italics exclusively via
 * `parseMarkup` / `RichMarkupText` (zero `dangerouslySetInnerHTML`) and uses only
 * semantic CSS variables from `src/theme/rosewood.css` (zero raw `#hex`).
 */

import type { CSSProperties, ReactNode } from "react";
import { RichMarkupText } from "./EntityLink.js";
import { SECTION_STYLE, SECTION_TITLE_STYLE, SUBTLE_LABEL_STYLE } from "./panel_styles.js";

export interface TextPanelSection {
  readonly id: string;
  readonly heading?: string;
  readonly markup: string;
}

export interface TextPanelProps {
  readonly title?: string;
  readonly subtitle?: string;
  readonly markup?: string;
  readonly sections?: readonly TextPanelSection[];
  readonly maxHeight?: number;
  readonly emptyText?: string;
  readonly footer?: ReactNode;
  readonly testId?: string;
  readonly style?: CSSProperties;
}

/** Scrollable Rosewood prose panel with safe inline markup parsing. */
export function TextPanel({
  title,
  subtitle,
  markup,
  sections,
  maxHeight = 280,
  emptyText = "No chronicle text recorded.",
  footer,
  testId = "text-panel",
  style,
}: TextPanelProps) {
  const hasMarkup = markup !== undefined && markup.trim().length > 0;
  const hasSections = sections !== undefined && sections.length > 0;

  return (
    <section style={{ ...SECTION_STYLE, ...style }} data-testid={testId}>
      {(title !== undefined || subtitle !== undefined) && (
        <header style={{ display: "flex", flexDirection: "column", gap: 2 }}>
          {title !== undefined && (
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{title}</span>
              {subtitle !== undefined && <span style={SUBTLE_LABEL_STYLE}>{subtitle}</span>}
            </h3>
          )}
          {title === undefined && subtitle !== undefined && (
            <span style={SUBTLE_LABEL_STYLE}>{subtitle}</span>
          )}
        </header>
      )}

      <div
        style={{
          maxHeight,
          overflowY: "auto",
          display: "flex",
          flexDirection: "column",
          gap: 8,
          padding: "8px 10px",
          border: "1px solid var(--ttd-tile-edge)",
          borderRadius: 3,
          backgroundColor: "var(--ttd-recess)",
          fontSize: "var(--ttd-text-compact)",
          lineHeight: 1.5,
          color: "var(--ttd-bone)",
        }}
      >
        {!hasMarkup && !hasSections && (
          <div style={{ color: "var(--ttd-bone-muted)", fontStyle: "italic" }}>{emptyText}</div>
        )}

        {hasMarkup && (
          <p style={{ margin: 0 }}>
            <RichMarkupText markup={markup} />
          </p>
        )}

        {hasSections &&
          sections.map((sec) => (
            <div
              key={sec.id}
              style={{
                display: "flex",
                flexDirection: "column",
                gap: 3,
                paddingTop: 4,
                borderTop: "1px solid var(--ttd-tile-edge)",
              }}
            >
              {sec.heading !== undefined && (
                <div style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-brass)" }}>{sec.heading}</div>
              )}
              <div style={{ margin: 0 }}>
                <RichMarkupText markup={sec.markup} />
              </div>
            </div>
          ))}
      </div>

      {footer !== undefined && (
        <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }}>{footer}</div>
      )}
    </section>
  );
}
