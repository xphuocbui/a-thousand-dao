/**
 * Screen-space cartographic calligraphy labels projected from `MapScene`.
 *
 * Matches `v1/01_map.png` (`map_view.gd:_realm_name_style`): dark calligraphic ink
 * with soft cream parchment `paint-order: stroke fill` halo directly over the map —
 * zero opaque rectangular boxes, zero `three` imports, zero raw `#hex` literals.
 */

import type { CSSProperties } from "react";
import { computeSectHaloStrokePx } from "../../render/map/map_label_layout.js";
import type { MapFloatingLabel } from "../../render/map/map_labels.js";

export { computeSectHaloStrokePx };

export interface MapFloatingLabelsProps {
  readonly labels: readonly MapFloatingLabel[];
  /** Optional override for ivory-on-espresso great-sect polarity on dark analytical choropleths. */
  readonly analyticalLens?: boolean;
}

const LAYER_STYLE: CSSProperties = {
  position: "absolute",
  inset: 0,
  overflow: "hidden",
  pointerEvents: "none",
  zIndex: 6,
};

const SECT_LABEL_STYLE: CSSProperties = {
  position: "absolute",
  left: 0,
  top: 0,
  fontFamily: "var(--ttd-font-heading)",
  fontWeight: 700,
  letterSpacing: "0.08em",
  textTransform: "uppercase",
  textAlign: "center",
  color: "var(--ttd-recess)",
  WebkitTextStroke: "4.5px var(--ttd-parchment-light)",
  paintOrder: "stroke fill",
  textShadow: "0 1px 2px var(--ttd-parchment-light), 0 0 6px var(--ttd-parchment-light)",
  whiteSpace: "nowrap",
  lineHeight: 1.08,
};

const REGION_LABEL_STYLE: CSSProperties = {
  position: "absolute",
  left: 0,
  top: 0,
  fontFamily: "var(--ttd-font-heading)",
  fontWeight: 600,
  letterSpacing: "0.06em",
  textAlign: "center",
  color: "var(--ttd-ink-dark)",
  WebkitTextStroke: "3px var(--ttd-parchment-light)",
  paintOrder: "stroke fill",
  textShadow: "0 1px 2px var(--ttd-parchment-light)",
  whiteSpace: "nowrap",
  lineHeight: 1.12,
};

const SEAT_LABEL_STYLE: CSSProperties = {
  position: "absolute",
  left: 0,
  top: 0,
  fontFamily: "var(--ttd-font-body)",
  fontWeight: 600,
  letterSpacing: "0.02em",
  textAlign: "center",
  color: "var(--ttd-ink-dark)",
  WebkitTextStroke: "2.5px var(--ttd-parchment-light)",
  paintOrder: "stroke fill",
  textShadow: "0 1px 2px var(--ttd-parchment-light)",
  whiteSpace: "nowrap",
  lineHeight: 1.15,
};

/** Renders box-free dark-ink (or ivory on analytical lenses) great-sect, region, and zoomed-in seat labels. */
export function MapFloatingLabels({ labels, analyticalLens = false }: MapFloatingLabelsProps) {
  if (labels.length === 0) return null;
  return (
    <div style={LAYER_STYLE} aria-hidden="true" data-testid="map-floating-labels">
      {labels.map((label) => {
        const base =
          label.kind === "great_sect"
            ? SECT_LABEL_STYLE
            : label.kind === "region"
              ? REGION_LABEL_STYLE
              : SEAT_LABEL_STYLE;
        const isAnalyticalSect = label.kind === "great_sect" && (label.analytical === true || analyticalLens);
        const strokeWidth =
          label.kind === "great_sect"
            ? `${computeSectHaloStrokePx(label.fontSize, isAnalyticalSect).toFixed(1)}px`
            : undefined;
        const haloToken = isAnalyticalSect ? "var(--ttd-recess)" : "var(--ttd-parchment-light)";
        return (
          <div
            key={label.id}
            data-label-id={label.id}
            data-label-kind={label.kind}
            style={{
              ...base,
              fontSize: label.fontSize,
              ...(label.opacity !== undefined ? { opacity: label.opacity } : {}),
              ...(isAnalyticalSect
                ? {
                    color: "var(--ttd-parchment-light)",
                    textShadow: `0 1px 3px ${haloToken}, 0 0 6px ${haloToken}`,
                  }
                : {}),
              ...(strokeWidth !== undefined ? { WebkitTextStroke: `${strokeWidth} ${haloToken}` } : {}),
              transform: `translate(${label.screenX}px, ${label.screenY}px) translate(-50%, -50%)`,
            }}
          >
            {label.lines.map((line, idx) => (
              <div key={idx}>{line}</div>
            ))}
          </div>
        );
      })}
    </div>
  );
}
