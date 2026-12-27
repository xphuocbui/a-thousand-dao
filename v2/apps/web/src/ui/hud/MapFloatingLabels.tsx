/**
 * Screen-space cartographic calligraphy labels projected from `MapScene`.
 *
 * Renders inline `<svg>` `<text strokeLinejoin="round" strokeLinecap="round" paintOrder="stroke fill">`
 * calligraphy matching `v1-1080p/mortal/01..04.png` (`V04 F06`): warm ivory fill with crisp rounded
 * dark-espresso engraved ink contour (zero CSS `-webkit-text-stroke` miter spikes under `U`/`T`/`N`)
 * plus dark rosewood brass-rimmed `"xx.xk LT"` trade hub pills. Strictly zero raw `#hex` literals.
 */

import type { CSSProperties } from "react";
import { computeEngravedStrokePx, computeSectHaloStrokePx, visualCharUnits } from "../../render/map/map_label_layout.js";
import type { MapFloatingLabel } from "../../render/map/map_labels.js";

export { computeEngravedStrokePx, computeSectHaloStrokePx };

export interface MapFloatingLabelsProps {
  readonly labels: readonly MapFloatingLabel[];
  /** Optional override for analytical lens polarity. */
  readonly analyticalLens?: boolean;
}

const LAYER_STYLE: CSSProperties = {
  position: "absolute",
  inset: 0,
  overflow: "hidden",
  pointerEvents: "none",
  zIndex: 6,
};

const LABEL_WRAP_STYLE: CSSProperties = {
  position: "absolute",
  left: 0,
  top: 0,
  pointerEvents: "none",
  overflow: "visible",
};

const TRADE_BADGE_STYLE: CSSProperties = {
  position: "absolute",
  left: 0,
  top: 0,
  fontFamily: "var(--ttd-font-body)",
  fontWeight: 700,
  fontSize: 11,
  lineHeight: 1.15,
  letterSpacing: "0.02em",
  whiteSpace: "nowrap",
  color: "var(--ttd-gold-text)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  border: "1.5px solid var(--ttd-brass-bright)",
  borderRadius: 999,
  padding: "2px 8px",
  boxShadow: "0 2px 6px var(--ttd-recess)",
  fontVariantNumeric: "tabular-nums",
};

function renderCalligraphySvg(label: MapFloatingLabel, analyticalLens: boolean) {
  const isSect = label.kind === "great_sect";
  const isRegion = label.kind === "region";
  const isAnalyticalSect = isSect && (label.analytical === true || analyticalLens);
  const fs = label.fontSize;
  const lineH = Math.round(fs * (isSect ? 1.18 : 1.2));
  const longest = label.lines.reduce((acc, ln) => Math.max(acc, visualCharUnits(ln)), 1);
  const padX = isSect ? 32 : 16;
  const padY = isSect ? 14 : 8;
  const width = Math.ceil(longest * fs * (isSect ? 0.92 : 0.78) + padX * 2);
  const height = Math.ceil(label.lines.length * lineH + padY * 2);
  // Oracle `map_view.gd:3227-3248` rounded calligraphy halo (`5..8px` terrain, `6..9px` analytical).
  const strokeWidth = isSect
    ? computeSectHaloStrokePx(fs, isAnalyticalSect)
    : isRegion
      ? 3.2
      : 2.6;
  const fillToken = isAnalyticalSect ? "var(--ttd-gold-tab)" : "var(--ttd-parchment-light)";
  const strokeToken = isAnalyticalSect ? "var(--ttd-recess)" : "var(--ttd-rail-glow-outer)";

  return (
    <div
      key={label.id}
      data-label-id={label.id}
      data-label-kind={label.kind}
      data-analytical={isAnalyticalSect ? "true" : "false"}
      style={{
        ...LABEL_WRAP_STYLE,
        ...(label.opacity !== undefined ? { opacity: label.opacity } : {}),
        transform: `translate(${label.screenX}px, ${label.screenY}px) translate(-50%, -50%)`,
      }}
    >
      <svg
        width={width}
        height={height}
        viewBox={`0 0 ${width} ${height}`}
        style={{
          display: "block",
          overflow: "visible",
          filter: "drop-shadow(0 1.4px 1.6px var(--ttd-recess))",
        }}
      >
        {label.lines.map((line, idx) => (
          <text
            key={idx}
            x={width * 0.5}
            y={padY + lineH * (idx + 0.78)}
            textAnchor="middle"
            fontFamily={isSect || isRegion ? "var(--ttd-font-heading)" : "var(--ttd-font-body)"}
            fontSize={fs}
            fontWeight={isSect ? 700 : 600}
            letterSpacing={isSect ? "0.08em" : isRegion ? "0.06em" : "0.02em"}
            fill={fillToken}
            stroke={strokeToken}
            strokeWidth={strokeWidth}
            strokeLinejoin="round"
            strokeLinecap="round"
            paintOrder="stroke fill"
          >
            {line}
          </text>
        ))}
      </svg>
    </div>
  );
}

/** Renders rounded SVG engraved calligraphy labels and trade hub `"xx.xk LT"` pills over the campaign map. */
export function MapFloatingLabels({ labels, analyticalLens = false }: MapFloatingLabelsProps) {
  if (labels.length === 0) return null;
  return (
    <div style={LAYER_STYLE} aria-hidden="true" data-testid="map-floating-labels">
      {labels.map((label) => {
        if (label.pillBadge === true) {
          return (
            <div
              key={label.id}
              data-label-id={label.id}
              data-label-kind="trade_badge"
              style={{
                ...TRADE_BADGE_STYLE,
                ...(label.opacity !== undefined ? { opacity: label.opacity } : {}),
                transform: `translate(${label.screenX}px, ${label.screenY}px) translate(-50%, -50%)`,
              }}
            >
              {label.text}
            </div>
          );
        }
        return renderCalligraphySvg(label, analyticalLens);
      })}
    </div>
  );
}
