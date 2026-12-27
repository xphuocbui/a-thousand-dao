/**
 * Song-Ming silk/rosewood illustrated header and card frame mirroring `illustrated.gd`.
 *
 * Uses `kit.json` ornament pieces (`corner_flourish_brass` on all 4 corners,
 * `header_ribbon_wood`, `divider_brass_filigree`, `crest_socket_realm`), real painted
 * banners/emblems via `resolveBannerArt` with aspect clamping (`960/260`), and
 * semantic CSS variables (zero `<PlaceholderArt>`, zero raw `#hex`).
 */

import type { CSSProperties, ReactNode } from "react";
import { resolveBannerArt } from "./asset_resolvers.js";

export interface IllustratedFrameProps {
  readonly title: string;
  readonly subtitle?: string;
  readonly badge?: ReactNode;
  readonly emblemLabel?: string;
  readonly iconUrl?: string;
  readonly bannerId?: string;
  readonly realmTone?: number;
  readonly compact?: boolean;
  readonly headerAction?: ReactNode;
  readonly children: ReactNode;
  readonly style?: CSSProperties;
  readonly testId?: string;
}

const CORNER_URL = "/assets/ui/ornaments/corner_flourish_brass.png";

function realmBorderVar(realmTone?: number): string {
  if (realmTone === undefined) return "var(--ttd-brass)";
  if (realmTone >= 4) return "var(--ttd-cinnabar-light)";
  if (realmTone >= 3) return "var(--ttd-player-wood)";
  if (realmTone >= 2) return "var(--ttd-amber-wood)";
  if (realmTone >= 1) return "var(--ttd-jade)";
  return "var(--ttd-brass)";
}

/** Framed Song-Ming illustrated Rosewood & antique-brass card container with real art. */
export function IllustratedFrame({
  title,
  subtitle,
  badge,
  emblemLabel,
  iconUrl,
  bannerId,
  realmTone,
  compact = false,
  headerAction,
  children,
  style,
  testId = "illustrated-frame",
}: IllustratedFrameProps) {
  const accentBorder = realmBorderVar(realmTone);
  const emblemSrc =
    iconUrl ?? (emblemLabel !== undefined ? resolveBannerArt(emblemLabel) : null);
  const bannerSrc = bannerId !== undefined ? resolveBannerArt(bannerId) : null;

  const outerStyle: CSSProperties = {
    position: "relative",
    display: "flex",
    flexDirection: "column",
    flexShrink: 0,
    gap: compact ? 6 : 8,
    padding: compact ? 8 : 11,
    border: `1.5px solid ${accentBorder}`,
    borderRadius: 2,
    backgroundColor: "var(--ttd-surface-card)",
    color: "var(--ttd-surface-ink)",
    boxShadow: "0 4px 14px var(--ttd-shadow)",
    overflow: "hidden",
    ...style,
  };

  const wellStyle: CSSProperties = {
    display: "flex",
    flexDirection: "column",
    flexShrink: 0,
    gap: compact ? 6 : 8,
    padding: compact ? 7 : 9,
    border: "1px solid var(--ttd-surface-divider)",
    borderRadius: 2,
    backgroundColor: "var(--ttd-surface-recess)",
  };

  return (
    <section className="ttd-kit-card-framed" style={outerStyle} data-testid={testId}>
      <img src={CORNER_URL} alt="" aria-hidden="true" className="ttd-kit-corner-tl" />
      <img src={CORNER_URL} alt="" aria-hidden="true" className="ttd-kit-corner-tr" />
      <img src={CORNER_URL} alt="" aria-hidden="true" className="ttd-kit-corner-bl" />
      <img src={CORNER_URL} alt="" aria-hidden="true" className="ttd-kit-corner-br" />

      {bannerSrc !== null && (
        <div
          style={{
            width: "100%",
            maxWidth: 960,
            aspectRatio: "960 / 260",
            minHeight: compact ? 84 : 96,
            maxHeight: compact ? 120 : 150,
            margin: "0 auto",
            borderRadius: 2,
            overflow: "hidden",
            border: "1px solid var(--ttd-brass-line)",
            backgroundColor: "var(--ttd-lacquer-deep)",
          }}
        >
          <img
            src={bannerSrc}
            alt={title}
            style={{
              width: "100%",
              height: "100%",
              objectFit: "cover",
              objectPosition: "center",
              display: "block",
            }}
          />
        </div>
      )}

      <header
        className="ttd-kit-header-ribbon"
        style={{
          display: "flex",
          alignItems: "center",
          gap: 10,
          padding: compact ? "3px 6px" : "4px 8px",
        }}
      >
        {emblemSrc !== null && (
          <span
            className="ttd-kit-crest-socket"
            style={{
              width: compact ? 38 : 46,
              height: compact ? 38 : 46,
              flexShrink: 0,
            }}
          >
            <img
              src={emblemSrc}
              alt={title}
              style={{
                width: "100%",
                height: "100%",
                objectFit: "cover",
                borderRadius: 2,
                display: "block",
              }}
            />
          </span>
        )}
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
            <h2
              className="ttd-heading-on-wood"
              style={{
                margin: 0,
                fontFamily: "var(--ttd-font-heading)",
                fontSize: compact ? "var(--ttd-text-large)" : "var(--ttd-text-heading)",
                fontWeight: 600,
                color: "var(--ttd-gold-text)",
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

      <img
        src="/assets/ui/ornaments/divider_brass_filigree.png"
        alt=""
        aria-hidden="true"
        style={{ width: "100%", height: 10, objectFit: "contain", opacity: 0.9, display: "block" }}
      />

      <div style={wellStyle}>{children}</div>
    </section>
  );
}
