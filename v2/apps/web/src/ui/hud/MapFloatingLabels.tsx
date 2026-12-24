/**
 * Screen-space cartographic atlas labels projected from `MapScene`.
 *
 * Strictly zero `three` imports and zero raw `#hex` values (Rosewood CSS variables only).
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
  padding: "2px 8px",
  borderRadius: 3,
  backgroundColor: "var(--ttd-recess-translucent)",
  border: "1px solid var(--ttd-brass)",
  boxShadow: "0 2px 8px var(--ttd-shadow)",
  fontFamily: "var(--ttd-font-heading)",
  fontSize: 13,
  fontWeight: 700,
  letterSpacing: "0.06em",
  textTransform: "uppercase",
  color: "var(--ttd-parchment)",
  whiteSpace: "nowrap",
  lineHeight: 1.2,
};

const REGION_LABEL_STYLE: CSSProperties = {
  position: "absolute",
  left: 0,
  top: 0,
  fontFamily: "var(--ttd-font-heading)",
  fontSize: 11,
  fontWeight: 600,
  letterSpacing: "0.05em",
  color: "var(--ttd-bone)",
  textShadow: "0 1px 3px var(--ttd-recess), 0 0 6px var(--ttd-recess)",
  whiteSpace: "nowrap",
  lineHeight: 1.1,
  opacity: 0.9,
};

const SEAT_LABEL_STYLE: CSSProperties = {
  position: "absolute",
  left: 0,
  top: 0,
  padding: "1px 5px",
  borderRadius: 2,
  backgroundColor: "var(--ttd-recess-translucent)",
  border: "1px solid var(--ttd-gilt)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-xs)",
  color: "var(--ttd-amber-wood)",
  whiteSpace: "nowrap",
  lineHeight: 1.15,
};

/** Renders decluttered great-sect, region, and zoomed-in seat labels over the campaign map. */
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
            {label.text}
          </div>
        );
      })}
    </div>
  );
}
