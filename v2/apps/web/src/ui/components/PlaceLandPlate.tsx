/**
 * Reusable geomantic land plate mirroring `place_land_plate.gd`.
 *
 * Displays province/place landscape placeholder plate, Qi density tier badge,
 * danger rating, controlling faction badge, market/famous flags, and resident count.
 * Uses semantic CSS variables from `src/theme/rosewood.css` (zero raw `#hex`).
 */

import type { CSSProperties } from "react";
import type { PlaceDetailView } from "@ttd/bridge-types";
import { EntityLink } from "./EntityLink.js";
import { PlaceholderArt } from "./PlaceholderArt.js";
import {
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatNum,
  humanizeSlug,
  uiText,
  type UiLang,
} from "./panel_styles.js";

export interface PlaceLandPlateProps {
  readonly place: PlaceDetailView;
  readonly lang?: UiLang;
  readonly testId?: string;
}

function qiTier(density: number, lang: UiLang): {
  readonly label: string;
  readonly colorVar: string;
  readonly pct: number;
} {
  const clamped = Math.max(0, Math.min(100, (density / 5.0) * 100));
  if (density >= 3.5) {
    return {
      label: uiText(lang, "Apex Vein", "Thượng Phẩm"),
      colorVar: "var(--ttd-amber-wood)",
      pct: Math.max(15, clamped),
    };
  }
  if (density >= 2.0) {
    return {
      label: uiText(lang, "Rich Qi", "Dồi Dào"),
      colorVar: "var(--ttd-jade)",
      pct: Math.max(15, clamped),
    };
  }
  if (density >= 1.0) {
    return {
      label: uiText(lang, "Ordinary", "Bình Thường"),
      colorVar: "var(--ttd-brass)",
      pct: Math.max(15, clamped),
    };
  }
  return {
    label: uiText(lang, "Thin Qi", "Bạc Nhược"),
    colorVar: "var(--ttd-bone-muted)",
    pct: Math.max(8, clamped),
  };
}

/** Geomantic landscape plate summarizing a live `PlaceDetailView`. */
export function PlaceLandPlate({
  place,
  lang = "en",
  testId = "place-land-plate",
}: PlaceLandPlateProps) {
  const tier = qiTier(place.qi_density, lang);
  const dangerHigh = place.danger >= 3.0;

  const containerStyle: CSSProperties = {
    display: "flex",
    flexDirection: "column",
    gap: 8,
    padding: 9,
    border: "1px solid var(--ttd-gilt)",
    borderRadius: 4,
    backgroundColor: "var(--ttd-recess)",
  };

  return (
    <article style={containerStyle} data-testid={testId}>
      <div style={{ display: "flex", gap: 10, alignItems: "flex-start" }}>
        <PlaceholderArt
          width={92}
          height={64}
          label="LAND"
          title={`${place.name} (${humanizeSlug(place.place_kind)})`}
        />
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
          <div style={{ display: "flex", alignItems: "baseline", justifyContent: "space-between", gap: 6 }}>
            <strong
              style={{
                fontFamily: "var(--ttd-font-heading)",
                fontSize: "var(--ttd-text-large)",
                color: "var(--ttd-brass)",
                overflow: "hidden",
                textOverflow: "ellipsis",
                whiteSpace: "nowrap",
              }}
            >
              {place.name}
            </strong>
            <span style={SUBTLE_LABEL_STYLE}>{place.place_id}</span>
          </div>

          <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
            <span style={PILL_BADGE_STYLE}>{humanizeSlug(place.place_kind)}</span>
            <span
              style={{
                ...PILL_BADGE_STYLE,
                borderColor: tier.colorVar,
                color: tier.colorVar,
              }}
            >
              {tier.label}
            </span>
            {place.has_market && (
              <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-amber-wood)", color: "var(--ttd-amber-wood)" }}>
                {uiText(lang, "Market", "Phường Thị")}
              </span>
            )}
            {place.is_famous && (
              <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass)", color: "var(--ttd-brass)" }}>
                {uiText(lang, "Famous", "Danh Thắng")}
              </span>
            )}
            {place.owner_sect_id !== null && (
              <EntityLink
                entityKey={place.owner_sect_id}
                label={place.owner_sect_name ?? place.owner_sect_id}
                targetKind="sect"
                style={{ fontSize: "var(--ttd-text-xs)" }}
              />
            )}
          </div>
        </div>
      </div>

      <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
        <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)" }}>
          <span style={{ color: "var(--ttd-bone-muted)" }}>
            {uiText(lang, "Ambient Qi Density", "Mật Độ Linh Khí")}
          </span>
          <span style={{ color: tier.colorVar, fontVariantNumeric: "tabular-nums", fontWeight: 600 }}>
            {formatNum(place.qi_density, 2)}
          </span>
        </div>
        <div
          style={{
            height: 6,
            borderRadius: 3,
            backgroundColor: "var(--ttd-tile-edge)",
            overflow: "hidden",
            border: "1px solid var(--ttd-gilt)",
          }}
        >
          <div
            style={{
              height: "100%",
              width: `${tier.pct.toFixed(1)}%`,
              backgroundColor: tier.colorVar,
            }}
          />
        </div>
      </div>

      <div
        style={{
          display: "grid",
          gridTemplateColumns: "repeat(3, minmax(0, 1fr))",
          gap: 6,
          fontVariantNumeric: "tabular-nums",
        }}
      >
        <div style={KPI_BOX_STYLE}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Danger", "Nguy hiểm")}</span>
          <span
            style={{
              ...KPI_VALUE_STYLE,
              color: dangerHigh ? "var(--ttd-cinnabar-light)" : "var(--ttd-bone)",
            }}
          >
            {formatNum(place.danger, 1)}
          </span>
        </div>
        <div style={KPI_BOX_STYLE}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Residents", "Tu sĩ tại chỗ")}</span>
          <span style={KPI_VALUE_STYLE}>{place.resident_count}</span>
        </div>
        <div style={KPI_BOX_STYLE}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Coords", "Tọa độ")}</span>
          <span style={KPI_VALUE_STYLE}>
            {place.tile !== null ? `${place.tile[0]}, ${place.tile[1]}` : "—"}
          </span>
        </div>
      </div>
    </article>
  );
}
