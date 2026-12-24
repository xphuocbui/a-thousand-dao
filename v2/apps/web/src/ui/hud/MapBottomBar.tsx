/**
 * Bottom-center 3-row Rosewood map legend, lens mode, and camera bar matching v1 `01_map.png`.
 *
 * Row 1: `Terrain | Seats & Cities | Trade Hub | Wilds & Realms`
 * Row 2: `Terrain | Dev | Goods | War | Lenses`
 * Row 3: `Region view | - | + | [zoom_fit] | Borders | Travelers: Off | Names`
 *
 * Zero raw `#hex`, zero `three` imports. Preserves all existing `data-testid`s.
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

const DIVIDER_STYLE: CSSProperties = {
  width: 1,
  height: 18,
  margin: "0 2px",
  backgroundColor: "var(--ttd-brass-bright)",
  opacity: 0.65,
  flexShrink: 0,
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

/** Authentic v1 3-row bottom-center map legend, pinned lenses, and camera utility dock. */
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
  const legendItems = [
    {
      key: "terrain",
      label: locale === "vi" ? "Địa hình" : "Terrain",
      icon: "/assets/icons/ui/win_places.png",
      lensId: "sect_realms",
    },
    {
      key: "seats",
      label: locale === "vi" ? "Tông & Thành" : "Seats & Cities",
      icon: "/assets/icons/ui/win_sect.png",
      lensId: "great_projects",
    },
    {
      key: "trade",
      label: locale === "vi" ? "Thương trấn" : "Trade Hub",
      icon: "/assets/icons/ui/medallion_trade_flow.png",
      lensId: "trade_routes",
    },
    {
      key: "wilds",
      label: locale === "vi" ? "Hoang dã & Vực" : "Wilds & Realms",
      icon: "/assets/icons/ui/badge_war_banner.png",
      lensId: "danger_beasts",
    },
  ] as const;

  const pinnedModes = [
    {
      id: "sect_realms",
      label: locale === "vi" ? "Địa hình" : "Terrain",
      hint: locale === "vi" ? "Lãnh địa tông môn trên bản đồ sơn thủy" : "Painted parchment terrain with Great Sect realms",
      icon: "/assets/icons/ui/win_places.png",
    },
    {
      id: "tax_base",
      label: locale === "vi" ? "Phát triển" : "Dev",
      hint: locale === "vi" ? "Sản lượng linh thạch và thịnh vượng" : "Development, tax base, and economic output",
      icon: "/assets/icons/ui/prov_dev.png",
    },
    {
      id: "trade_routes",
      label: locale === "vi" ? "Hàng hóa" : "Goods",
      hint: locale === "vi" ? "Mạng lưới quan đạo và thương lộ" : "Trade routes, goods, and caravan hubs",
      icon: "/assets/icons/ui/medallion_trade_flow.png",
    },
    {
      id: "danger_beasts",
      label: locale === "vi" ? "Chiến tranh" : "War",
      hint: locale === "vi" ? "Yêu thú, sát khí và vùng giao tranh" : "War zones, beast danger, and conflicts",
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
      {/* Row 1: Authentic v1 map legend bar */}
      <div
        style={{
          ...ROW_STYLE,
          padding: "2px 8px",
          borderRadius: 4,
          backgroundColor: "var(--ttd-lacquer-translucent)",
          border: "1px solid var(--ttd-brass-line)",
          gap: 10,
        }}
        data-testid="map-legend-row"
      >
        {legendItems.map((item) => (
          <button
            key={item.key}
            type="button"
            disabled={disabled}
            onClick={() => onSelectLens(item.lensId)}
            style={{
              display: "inline-flex",
              alignItems: "center",
              gap: 4,
              padding: "1px 2px",
              background: "transparent",
              border: "none",
              color: "var(--ttd-gold-text)",
              fontFamily: "var(--ttd-font-body)",
              fontSize: 11,
              cursor: "pointer",
              whiteSpace: "nowrap",
            }}
          >
            <img src={item.icon} alt="" style={iconStyle(13)} />
            <span>{item.label}</span>
          </button>
        ))}
      </div>

      {/* Row 2: v1 pinned modes + Lenses popover */}
      <div style={ROW_STYLE}>
        {pinnedModes.map((item) => (
          <button
            key={item.id}
            type="button"
            disabled={disabled}
            title={item.hint}
            aria-pressed={activeLens === item.id}
            data-testid={`btn-lens-${item.id}`}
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

        <span style={DIVIDER_STYLE} aria-hidden="true" />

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
              ? "Bật/tắt ranh giới tỉnh và vùng"
              : "Toggle region and province borders"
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
