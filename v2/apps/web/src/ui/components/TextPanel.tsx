/**
 * Scrollable Song-Ming warm-parchment rich-markup prose panel mirroring `text_panel.gd`.
 *
 * Parses inline `[[key|shown]]` links and `[i]...[/i]` italics exclusively via
 * `parseMarkup` / `RichMarkupText` (zero `dangerouslySetInnerHTML`), adds subtle
 * Bagua watermark and filigree divider accents, and uses semantic CSS variables only.
 */

import type { CSSProperties, ReactNode } from "react";
import { RichMarkupText } from "./EntityLink.js";
import { WATERMARK_BAGUA_URL } from "./asset_resolvers.js";
import { SECTION_STYLE, SECTION_TITLE_STYLE, SUBTLE_LABEL_STYLE, uiText } from "./panel_styles.js";
import { useWindowLocale } from "./window_runtime.js";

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

/** Scrollable Rosewood/parchment prose panel with safe inline markup and ornaments. */
export function TextPanel({
  title,
  subtitle,
  markup,
  sections,
  maxHeight = 280,
  emptyText,
  footer,
  testId = "text-panel",
  style,
}: TextPanelProps) {
  const lang = useWindowLocale();
  const resolvedEmpty =
    emptyText ?? uiText(lang, "No chronicle text recorded.", "Chưa có văn bản ghi chép.", "暂无记载。");
  const hasMarkup = markup !== undefined && markup.trim().length > 0;
  const hasSections = sections !== undefined && sections.length > 0;

  return (
    <section
      style={{ ...SECTION_STYLE, position: "relative", overflow: "hidden", ...style }}
      data-testid={testId}
    >
      <img
        src={WATERMARK_BAGUA_URL}
        alt=""
        aria-hidden="true"
        style={{
          position: "absolute",
          right: -18,
          bottom: -18,
          width: 112,
          height: 112,
          objectFit: "contain",
          opacity: 0.06,
          pointerEvents: "none",
        }}
      />

      {(title !== undefined || subtitle !== undefined) && (
        <header style={{ display: "flex", flexDirection: "column", gap: 3 }}>
          {title !== undefined && (
            <h3 style={SECTION_TITLE_STYLE}>
              <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
                <img
                  src="/assets/icons/ui/badge_biography_scroll.png"
                  alt=""
                  aria-hidden="true"
                  width={14}
                  height={14}
                  style={{ objectFit: "contain" }}
                />
                {title}
              </span>
              {subtitle !== undefined && <span style={SUBTLE_LABEL_STYLE}>{subtitle}</span>}
            </h3>
          )}
          {title === undefined && subtitle !== undefined && (
            <span style={SUBTLE_LABEL_STYLE}>{subtitle}</span>
          )}
          <img
            src="/assets/ui/ornaments/divider_brass_filigree.png"
            alt=""
            aria-hidden="true"
            style={{ width: "100%", height: 6, objectFit: "contain", opacity: 0.65, display: "block" }}
          />
        </header>
      )}

      <div
        style={{
          position: "relative",
          maxHeight,
          overflowY: "auto",
          display: "flex",
          flexDirection: "column",
          gap: 8,
          padding: "8px 10px",
          border: "1px solid var(--ttd-surface-divider)",
          borderRadius: 3,
          backgroundColor: "var(--ttd-surface-recess)",
          fontSize: "var(--ttd-text-compact)",
          lineHeight: 1.55,
          color: "var(--ttd-surface-ink)",
        }}
      >
        {!hasMarkup && !hasSections && (
          <div style={{ color: "var(--ttd-surface-muted)", fontStyle: "italic" }}>{resolvedEmpty}</div>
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
                paddingTop: 5,
                borderTop: "1px solid var(--ttd-surface-divider)",
              }}
            >
              {sec.heading !== undefined && (
                <div style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-surface-heading)", fontWeight: 700 }}>
                  {sec.heading}
                </div>
              )}
              <div style={{ margin: 0 }}>
                <RichMarkupText markup={sec.markup} />
              </div>
            </div>
          ))}
      </div>

      {footer !== undefined && (
        <div style={{ position: "relative", display: "flex", flexWrap: "wrap", gap: 6 }}>{footer}</div>
      )}
    </section>
  );
}
