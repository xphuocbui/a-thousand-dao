/**
 * Bottom-center 3-row Rosewood map lens, filter, and camera bar matching v1 `01_map.png`.
 *
 * Row 1: Quick filter lenses (`Terrain | Seats & Cities | Trade Hub | Wilds & Realms`)
 * Row 2: Strategic map modes (`Terrain | Dev | Goods | War | Lenses`)
 * Row 3: Slim utility bar (`Region view | - | + | ⌖ | Borders | Travelers | Names`)
 */

import type { CSSProperties } from "react";
import type { TravelerScope } from "@ttd/bridge-types";

export interface MapBottomBarProps {
  readonly activeLens: string;
  readonly travelerScope: TravelerScope;
  readonly showBorders: boolean;
  readonly showNames: boolean;
  readonly lensMenuOpen: boolean;
  readonly disabled: boolean;
  readonly locale: string;
  readonly onSelectLens: (lensId: string) => void;
  readonly onToggleLensMenu: () => void;
  readonly onCycleTravelers: () => void;
  readonly onToggleBorders: () => void;
  readonly onToggleNames: () => void;
  readonly onRegionView: () => void;
  readonly onZoomIn: () => void;
  readonly onZoomOut: () => void;
  readonly onResetView: () => void;
}

const WRAP_STYLE: CSSProperties = {
  position: "absolute",
  bottom: 8,
  left: "50%",
  transform: "translateX(-50%)",
  display: "flex",
  flexDirection: "column",
  alignItems: "center",
  gap: 3,
  zIndex: 22,
  pointerEvents: "none",
};

const ROW_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  gap: 3,
  pointerEvents: "auto",
};

function iconStyle(size = 13): CSSProperties {
  return {
    width: size,
    height: size,
    objectFit: "contain",
    flexShrink: 0,
  };
}

function travelerLabel(scope: TravelerScope, locale: string): string {
  if (locale === "vi") {
    if (scope === "all") return "Khách: Tất cả";
    if (scope === "watched") return "Khách: Theo dõi";
    return "Khách: Tắt";
  }
  if (scope === "all") return "Travelers: All";
  if (scope === "watched") return "Travelers: Watched";
  return "Travelers: Off";
}

/** Authentic 3-row bottom-center map filter & lens control dock. */
export function MapBottomBar({
  activeLens,
  travelerScope,
  showBorders,
  showNames,
  lensMenuOpen,
  disabled,
  locale,
  onSelectLens,
  onToggleLensMenu,
  onCycleTravelers,
  onToggleBorders,
  onToggleNames,
  onRegionView,
  onZoomIn,
  onZoomOut,
  onResetView,
}: MapBottomBarProps) {
  const row1 = [
    {
      id: "sect_realms",
      label: locale === "vi" ? "Địa hình" : "Terrain",
      icon: "/assets/icons/ui/win_places.png",
    },
    {
      id: "population",
      label: locale === "vi" ? "Châu thành" : "Seats & Cities",
      icon: "/assets/icons/ui/win_provinces.png",
    },
    {
      id: "tax_base",
      label: locale === "vi" ? "Thương trấn" : "Trade Hub",
      icon: "/assets/icons/ui/bubble_market.png",
    },
    {
      id: "qi_density",
      label: locale === "vi" ? "Bí cảnh" : "Wilds & Realms",
      icon: "/assets/icons/ui/bubble_explore.png",
    },
  ] as const;

  const row2 = [
    {
      id: "sect_realms",
      label: locale === "vi" ? "Địa hình" : "Terrain",
      icon: "/assets/icons/ui/win_places.png",
    },
    {
      id: "population",
      label: locale === "vi" ? "Phát triển" : "Dev",
      icon: "/assets/icons/ui/prov_dev.png",
    },
    {
      id: "tax_base",
      label: locale === "vi" ? "Hàng hóa" : "Goods",
      icon: "/assets/icons/ui/medallion_trade_flow.png",
    },
    {
      id: "qi_density",
      label: locale === "vi" ? "Chiến sự" : "War",
      icon: "/assets/icons/ui/badge_war_banner.png",
    },
  ] as const;

  return (
    <div
      style={WRAP_STYLE}
      role="toolbar"
      aria-label={locale === "vi" ? "Thanh lọc bản đồ" : "Map Lenses and Filters"}
      data-testid="map-bottom-bar"
    >
      {/* Row 1: Quick filter lenses */}
      <div style={ROW_STYLE}>
        {row1.map((item) => (
          <button
            key={`r1-${item.label}`}
            type="button"
            disabled={disabled}
            className={`ttd-map-pill ${activeLens === item.id ? "ttd-map-pill-active" : ""}`}
            onClick={() => onSelectLens(item.id)}
          >
            <img src={item.icon} alt="" style={iconStyle(13)} />
            <span>{item.label}</span>
          </button>
        ))}
      </div>

      {/* Row 2: Strategic lenses + Lenses popover trigger */}
      <div style={ROW_STYLE}>
        {row2.map((item) => (
          <button
            key={`r2-${item.label}`}
            type="button"
            disabled={disabled}
            className={`ttd-map-pill ${activeLens === item.id ? "ttd-map-pill-active" : ""}`}
            onClick={() => onSelectLens(item.id)}
          >
            <img src={item.icon} alt="" style={iconStyle(13)} />
            <span>{item.label}</span>
          </button>
        ))}
        <button
          type="button"
          disabled={disabled}
          className={`ttd-map-pill ${lensMenuOpen ? "ttd-map-pill-active" : ""}`}
          onClick={onToggleLensMenu}
          data-testid="btn-lens-menu"
        >
          <img src="/assets/icons/ui/badge_search_lens.png" alt="" style={iconStyle(13)} />
          <span>{locale === "vi" ? "Bộ lọc" : "Lenses"}</span>
        </button>
      </div>

      {/* Row 3: Slim map camera & visibility toggles */}
      <div style={ROW_STYLE}>
        <button
          type="button"
          className="ttd-map-pill"
          onClick={onRegionView}
          data-testid="btn-region-view"
        >
          <span>{locale === "vi" ? "Vùng" : "Region view"}</span>
        </button>

        <button
          type="button"
          className="ttd-map-pill"
          style={{ padding: "3px 8px" }}
          onClick={onZoomOut}
          aria-label="Zoom out"
          data-testid="btn-zoom-out"
        >
          −
        </button>

        <button
          type="button"
          className="ttd-map-pill"
          style={{ padding: "3px 8px" }}
          onClick={onZoomIn}
          aria-label="Zoom in"
          data-testid="btn-zoom-in"
        >
          +
        </button>

        <button
          type="button"
          className="ttd-map-pill"
          style={{ padding: "3px 7px" }}
          onClick={onResetView}
          aria-label="Reset camera"
          data-testid="btn-zoom-reset"
          title={locale === "vi" ? "Đưa về giữa bản đồ" : "Reset camera"}
        >
          <img
            src="/assets/icons/ui/zoom_fit.png"
            alt=""
            style={{ ...iconStyle(13), filter: "brightness(1.55) contrast(1.1)" }}
          />
        </button>

        <button
          type="button"
          className={`ttd-map-pill ${showBorders ? "ttd-map-pill-active" : ""}`}
          onClick={onToggleBorders}
          aria-pressed={showBorders}
          data-testid="btn-toggle-borders"
          title={
            locale === "vi"
              ? "Bật/tắt ranh giới (chờ đồng bộ shader bản đồ)"
              : "Toggle borders"
          }
        >
          <span>{locale === "vi" ? "Biên giới" : "Borders"}</span>
        </button>

        <button
          type="button"
          className={`ttd-map-pill ${travelerScope !== "off" ? "ttd-map-pill-active" : ""}`}
          disabled={disabled}
          onClick={onCycleTravelers}
          data-testid="btn-cycle-travelers"
        >
          <span>{travelerLabel(travelerScope, locale)}</span>
        </button>

        <button
          type="button"
          className={`ttd-map-pill ${showNames ? "ttd-map-pill-active" : ""}`}
          onClick={onToggleNames}
          aria-pressed={showNames}
          data-testid="btn-toggle-names"
        >
          <span>{locale === "vi" ? "Tên gọi" : "Names"}</span>
        </button>
      </div>
    </div>
  );
}
