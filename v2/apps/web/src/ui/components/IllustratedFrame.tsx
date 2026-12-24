/**
 * Song-Ming silk/rosewood illustrated header and card frame mirroring `illustrated.gd`.
 *
 * Uses strictly semantic CSS custom properties from `src/theme/rosewood.css`
 * (zero raw `#hex`), antique-brass hairline rules, optional `PlaceholderArt`
 * emblem, and recessed parchment/rosewood body well.
 */

import type { CSSProperties, ReactNode } from "react";
import { PlaceholderArt } from "./PlaceholderArt.js";

export interface IllustratedFrameProps {
  readonly title: string;
  readonly subtitle?: string;
  readonly badge?: ReactNode;
  readonly emblemLabel?: string;
  readonly realmTone?: number;
  readonly compact?: boolean;
  readonly headerAction?: ReactNode;
  readonly children: ReactNode;
  readonly style?: CSSProperties;
  readonly testId?: string;
}

function realmBorderVar(realmTone?: number): string {
  if (realmTone === undefined) return "var(--ttd-brass)";
  if (realmTone >= 4) return "var(--ttd-cinnabar-light)";
  if (realmTone >= 3) return "var(--ttd-player-wood)";
  if (realmTone >= 2) return "var(--ttd-amber-wood)";
  if (realmTone >= 1) return "var(--ttd-jade)";
  return "var(--ttd-brass)";
}

/** Framed Song-Ming illustrated Rosewood & antique-brass card container. */
export function IllustratedFrame({
  title,
  subtitle,
  badge,
  emblemLabel,
  realmTone,
  compact = false,
  headerAction,
  children,
  style,
  testId = "illustrated-frame",
}: IllustratedFrameProps) {
  const accentBorder = realmBorderVar(realmTone);

  const outerStyle: CSSProperties = {
    position: "relative",
    display: "flex",
    flexDirection: "column",
    gap: compact ? 6 : 8,
    padding: compact ? 8 : 11,
    border: `1px solid ${accentBorder}`,
    borderRadius: 4,
    backgroundColor: "var(--ttd-rosewood-elevated)",
    boxShadow: "0 4px 14px var(--ttd-shadow)",
    ...style,
  };

  const ruleStyle: CSSProperties = {
    height: 1,
    width: "100%",
    backgroundImage:
      "linear-gradient(90deg, transparent, var(--ttd-brass), var(--ttd-gilt), var(--ttd-brass), transparent)",
    opacity: 0.72,
  };

  const wellStyle: CSSProperties = {
    display: "flex",
    flexDirection: "column",
    gap: compact ? 6 : 8,
    padding: compact ? 7 : 9,
    border: "1px solid var(--ttd-tile-edge)",
    borderRadius: 3,
    backgroundColor: "var(--ttd-recess)",
  };

  return (
    <section style={outerStyle} data-testid={testId}>
      <header style={{ display: "flex", alignItems: "center", gap: 10 }}>
        {emblemLabel !== undefined && (
          <PlaceholderArt
            width={compact ? 38 : 48}
            height={compact ? 38 : 48}
            label={emblemLabel}
            title={title}
          />
        )}
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
            <h2
              style={{
                margin: 0,
                fontFamily: "var(--ttd-font-heading)",
                fontSize: compact ? "var(--ttd-text-large)" : "var(--ttd-text-heading)",
                fontWeight: 600,
                color: "var(--ttd-brass)",
                letterSpacing: "0.025em",
                lineHeight: 1.15,
              }}
            >
              {title}
            </h2>
            {badge}
          </div>
          {subtitle !== undefined && (
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
              {subtitle}
            </div>
          )}
        </div>
        {headerAction}
      </header>

      <div style={ruleStyle} aria-hidden="true" />

      <div style={wellStyle}>{children}</div>
    </section>
  );
}
