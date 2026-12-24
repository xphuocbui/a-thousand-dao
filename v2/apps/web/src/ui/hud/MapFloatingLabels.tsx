/**
 * Screen-space cartographic calligraphy labels projected from `MapScene`.
 *
 * Matches `v1/01_map.png` (`map_view.gd:_realm_name_style`): bold luminous ivory serif
 * lettering with crisp dark-ink `paint-order: stroke fill` halo directly over the map —
 * zero opaque rectangular boxes, zero `three` imports, zero raw `#hex` literals.
 */

import type { CSSProperties } from "react";
import type { MapFloatingLabel } from "../../render/map/map_labels.js";

export interface MapFloatingLabelsProps {
  readonly labels: readonly MapFloatingLabel[];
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
  fontSize: 21,
  fontWeight: 700,
  letterSpacing: "0.06em",
  textTransform: "uppercase",
  textAlign: "center",
  color: "var(--ttd-parchment-light)",
  WebkitTextStroke: "4.5px var(--ttd-recess)",
  paintOrder: "stroke fill",
  textShadow: "0 2px 3px var(--ttd-recess), 0 0 8px var(--ttd-shadow)",
  whiteSpace: "nowrap",
  lineHeight: 1.08,
};

const REGION_LABEL_STYLE: CSSProperties = {
  position: "absolute",
  left: 0,
  top: 0,
  fontFamily: "var(--ttd-font-heading)",
  fontSize: 13,
  fontWeight: 600,
  letterSpacing: "0.06em",
  textAlign: "center",
  color: "var(--ttd-gold-text)",
  WebkitTextStroke: "3px var(--ttd-recess)",
  paintOrder: "stroke fill",
  textShadow: "0 1px 3px var(--ttd-recess)",
  whiteSpace: "nowrap",
  lineHeight: 1.12,
  opacity: 0.94,
};

const SEAT_LABEL_STYLE: CSSProperties = {
  position: "absolute",
  left: 0,
  top: 0,
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-caption)",
  fontWeight: 600,
  letterSpacing: "0.02em",
  textAlign: "center",
  color: "var(--ttd-gold-tab)",
  WebkitTextStroke: "2.5px var(--ttd-recess)",
  paintOrder: "stroke fill",
  textShadow: "0 1px 2px var(--ttd-recess)",
  whiteSpace: "nowrap",
  lineHeight: 1.15,
};

/** Renders box-free calligraphic great-sect, region, and zoomed-in seat labels over the map. */
export function MapFloatingLabels({ labels }: MapFloatingLabelsProps) {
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
        return (
          <div
            key={label.id}
            data-label-kind={label.kind}
            style={{
              ...base,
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
