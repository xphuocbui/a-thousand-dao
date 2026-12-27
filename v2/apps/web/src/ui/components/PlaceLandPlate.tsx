/**
 * Reusable geomantic land plate mirroring `place_land_plate.gd`.
 *
 * Displays painted `/assets/art/places/1..1494.webp` landscape artwork, `bar_trough`
 * Qi density meter, `prov_access` / `status_star` badges, danger rating, controlling
 * faction link, and resident count. Zero `<PlaceholderArt>` and zero raw `#hex`.
 */

import type { CSSProperties } from "react";
import type { PlaceDetailView } from "@ttd/bridge-types";
import { EntityLink } from "./EntityLink.js";
import { resolvePlaceArt } from "./asset_resolvers.js";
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
  readonly onAfterNavigate?: () => void;
}

function qiTier(density: number, lang: UiLang): {
  readonly label: string;
  readonly colorVar: string;
  readonly pct: number;
} {
  // Continent scale matches v1 `place_land_plate.gd`: divisor 2.2, thresholds 0.80 / 1.20 / 1.65.
  const clamped = Math.max(0, Math.min(100, (density / 2.2) * 100));
  if (density >= 1.65) {
    return {
      label: uiText(lang, "Apex Vein", "Thượng Phẩm", "极品灵脉"),
      colorVar: "var(--ttd-amber-wood)",
      pct: Math.max(15, clamped),
    };
  }
  if (density >= 1.2) {
    return {
      label: uiText(lang, "Rich Qi", "Dồi Dào", "灵气充盈"),
      colorVar: "var(--ttd-jade)",
      pct: Math.max(15, clamped),
    };
  }
  if (density >= 0.8) {
    return {
      label: uiText(lang, "Ordinary", "Bình Thường", "寻常灵脉"),
      colorVar: "var(--ttd-brass)",
      pct: Math.max(15, clamped),
    };
  }
  return {
    label: uiText(lang, "Thin Qi", "Bạc Nhược", "灵气稀薄"),
    colorVar: "var(--ttd-surface-muted)",
    pct: Math.max(8, clamped),
  };
}

/** Geomantic landscape plate summarizing a live `PlaceDetailView` with real v1 art. */
export function PlaceLandPlate({
  place,
  lang = "en",
  testId = "place-land-plate",
  onAfterNavigate,
}: PlaceLandPlateProps) {
  const tier = qiTier(place.qi_density, lang);
  const dangerHigh = place.danger >= 3.0;
  const landArtUrl = resolvePlaceArt(place.place_id, place.place_kind, null);

  const containerStyle: CSSProperties = {
    display: "flex",
    flexDirection: "column",
    gap: 8,
    padding: 9,
    border: "1px solid var(--ttd-surface-border)",
    borderRadius: 4,
    backgroundColor: "var(--ttd-surface-card)",
    color: "var(--ttd-surface-ink)",
  };

  const plateFrameStyle: CSSProperties = {
    position: "relative",
    width: 96,
    height: 68,
    flexShrink: 0,
    borderRadius: 3,
    overflow: "hidden",
    border: "1.5px solid var(--ttd-brass-line)",
    backgroundColor: "var(--ttd-lacquer-deep)",
    boxShadow: "0 2px 8px var(--ttd-shadow)",
  };

  return (
    <article style={containerStyle} data-testid={testId} data-place-id={place.place_id}>
      <div style={{ display: "flex", gap: 10, alignItems: "flex-start" }}>
        <div style={plateFrameStyle}>
          <img
            src={landArtUrl}
            alt={`${place.name} (${humanizeSlug(place.place_kind)})`}
            style={{
              width: "100%",
              height: "100%",
              objectFit: "cover",
              objectPosition: "50% 42%",
              display: "block",
            }}
          />
          {place.is_famous && (
            <img
              src="/assets/icons/ui/status_star.png"
              alt=""
              aria-hidden="true"
              width={16}
              height={16}
              style={{ position: "absolute", top: 3, right: 3, objectFit: "contain" }}
            />
          )}
        </div>
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
          <div style={{ display: "flex", alignItems: "baseline", justifyContent: "space-between", gap: 6 }}>
            <strong
              style={{
                fontFamily: "var(--ttd-font-heading)",
                fontSize: "var(--ttd-text-large)",
                color: "var(--ttd-surface-heading)",
                overflow: "hidden",
                textOverflow: "ellipsis",
                whiteSpace: "nowrap",
              }}
            >
              {place.name}
            </strong>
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
            {place.has_market && place.place_kind.toLowerCase() !== "market" && (
              <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-amber-wood)", color: "var(--ttd-amber-wood)" }}>
                {uiText(lang, "Market", "Phường Thị", "坊市")}
              </span>
            )}
            {place.is_famous && (
              <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass)", color: "var(--ttd-brass)" }}>
                {uiText(lang, "Famous", "Danh Thắng", "名胜")}
              </span>
            )}
            {place.owner_sect_id !== null && (
              <EntityLink
                entityKey={place.owner_sect_id}
                label={place.owner_sect_name ?? place.owner_sect_id}
                targetKind="sect"
                style={{ fontSize: "var(--ttd-text-xs)" }}
                {...(onAfterNavigate !== undefined ? { onAfterNavigate } : {})}
              />
            )}
          </div>
        </div>
      </div>

      <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontSize: "var(--ttd-text-xs)" }}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 4, color: "var(--ttd-surface-muted)" }}>
            <img src="/assets/icons/hud/res_cultivation.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
            {uiText(lang, "Ambient Qi Density", "Mật Độ Linh Khí", "灵气浓度")}
          </span>
          <span style={{ color: tier.colorVar, fontVariantNumeric: "tabular-nums", fontWeight: 600 }}>
            {formatNum(place.qi_density, 2, lang)}
          </span>
        </div>
        <div className="ttd-kit-bar-trough" style={{ height: 10 }}>
          <div
            style={{
              height: "100%",
              width: `${tier.pct.toFixed(1)}%`,
              backgroundColor: tier.colorVar,
              borderRadius: 2,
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
          <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 3 }}>
            <img src="/assets/icons/ui/prov_access.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
            {uiText(lang, "Danger", "Nguy hiểm", "危险")}
          </span>
          <span
            style={{
              ...KPI_VALUE_STYLE,
              color: dangerHigh ? "var(--ttd-cinnabar-light)" : "var(--ttd-surface-ink)",
            }}
          >
            {formatNum(place.danger, 1, lang)}
          </span>
        </div>
        <div style={KPI_BOX_STYLE}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Residents", "Tu sĩ tại chỗ", "常驻修士")}</span>
          <span style={KPI_VALUE_STYLE}>{place.resident_count}</span>
        </div>
        <div style={KPI_BOX_STYLE}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Coords", "Tọa độ", "坐标")}</span>
          <span style={KPI_VALUE_STYLE}>
            {place.tile !== null ? `${place.tile[0]}, ${place.tile[1]}` : "—"}
          </span>
        </div>
      </div>
    </article>
  );
}
