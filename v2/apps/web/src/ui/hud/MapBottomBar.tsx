/**
 * Bottom-center 2-row Rosewood map legend & combined lens/utility bar (`01_map.png`, `V02` F-16..F-18).
 *
 * At desktop widths (`>= 1500px`), renders v1's sleek 2-row stack (`bottom: 16px`):
 *   Row 1: Gold-headed Legend bar (painted Terrain icons, continuous Dev gradient ramp, Trade flow icon)
 *   Row 2: Single combined row of pinned modes + Lenses + Region view + Zoom + Borders + Travelers + Names
 * Below `1500px`, wraps cleanly into 3 compact rows (`bottom: 8px`) with zero horizontal overflow.
 *
 * Preserves all `btn-lens-*`, `legend-swatch-*`, `Shift+1..0`, ARIA & zero-hex contracts.
 */

import { useEffect, useRef, useState, type CSSProperties, type FocusEvent, type KeyboardEvent as ReactKeyboardEvent, type MouseEvent } from "react";
import type { TooltipView, TravelerScope } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform, trUiText, type L10nStore, type SupportedUiLocale } from "../../l10n/index.js";
import { isMapInputBlocked, resolveShiftDigitLens } from "../../render/map/map_input.js";
import {
  getActiveLensLegendSwatches,
  normalizeLensId,
  type MapLensId,
} from "../../render/map/map_palettes.js";
import {
  hoverWindowTooltip,
  leaveWindowTooltip,
  openWindowTooltipImmediate,
} from "../components/WindowTooltipPortal.js";
import { shouldSuppressHotkey } from "../input/index.js";
import { UI_COMPACT_WIDTH } from "../shell/ui_windows_config.js";
import { MAP_LENS_POPOVER_ID } from "./MapLensPopover.js";

/** Unobstructed bottom lane margins clearing `PlayerPortraitDock` (112px) and `TurnControls` (348px). */
export const MAP_BOTTOM_LANE_LEFT_PX = 112;
export const MAP_BOTTOM_LANE_RIGHT_PX = 348;

/** Centers `MapBottomBar` inside the unobstructed bottom lane between Portrait Dock and Turn Controls (`W21-04-06`). */
export function computeMapBottomBarLaneCenterPx(viewportWidth: number): {
  readonly centerX: number;
  readonly maxWidthPx: number;
} {
  const safeVw = Number.isFinite(viewportWidth) && viewportWidth > 0 ? viewportWidth : 1280;
  const rightEdge = Math.max(MAP_BOTTOM_LANE_LEFT_PX + 320, safeVw - MAP_BOTTOM_LANE_RIGHT_PX);
  return {
    centerX: Math.round((MAP_BOTTOM_LANE_LEFT_PX + rightEdge) * 0.5),
    maxWidthPx: Math.max(320, Math.round(rightEdge - MAP_BOTTOM_LANE_LEFT_PX - 16)),
  };
}

function makeHudTip(key: string, title: string, body: string): TooltipView {
  return { key, title, subtitle: null, body_markup: body, breakdown: null, wiki_slug: null };
}

function rosewoodTipHandlers(key: string, title: string, body: string) {
  const tip = makeHudTip(key, title, body);
  return {
    onMouseEnter: (ev: MouseEvent<HTMLElement>) => hoverWindowTooltip(key, ev.clientX, ev.clientY, tip),
    onMouseLeave: () => leaveWindowTooltip(),
    onFocus: (ev: FocusEvent<HTMLElement>) => {
      const r = ev.currentTarget.getBoundingClientRect();
      hoverWindowTooltip(key, Math.round(r.left + r.width * 0.5), Math.round(r.top), tip);
    },
    onBlur: () => leaveWindowTooltip(),
    onKeyDown: (ev: ReactKeyboardEvent<HTMLElement>) => {
      if (ev.key === "F2" || ev.key === "q" || ev.key === "Q") {
        ev.preventDefault();
        const r = ev.currentTarget.getBoundingClientRect();
        openWindowTooltipImmediate(key, Math.round(r.left + r.width * 0.5), Math.round(r.top), tip);
      }
    },
  };
}

export interface MapBottomBarProps {
  readonly activeLens: string;
  readonly travelerScope: TravelerScope;
  readonly showBorders: boolean;
  readonly showNames: boolean;
  readonly lensMenuOpen: boolean;
  readonly disabled: boolean;
  readonly locale: string;
  readonly viewportWidth?: number;
  readonly l10n?: L10nStore;
  readonly onSelectLens: (lensId: string) => void;
  readonly onToggleLensMenu: () => void;
  readonly onCycleTravelers: () => void;
  readonly onToggleBorders: () => void;
  readonly onToggleNames: () => void;
  readonly onRegionView: () => void;
  readonly onZoomIn: () => void;
  readonly onZoomOut: () => void;
  readonly onResetView: () => void;
  /** Emits measured bar height via `ResizeObserver` (`IC-W14-M4-INT-01`, `RC7A-P2-05`). */
  readonly onHeightChange?: (heightPx: number) => void;
}

const WRAP_BASE_STYLE: CSSProperties = {
  position: "absolute", transform: "translateX(-50%)", display: "flex", flexDirection: "column",
  alignItems: "center", gap: 5, zIndex: 22, pointerEvents: "none",
};
const ROW_STYLE: CSSProperties = { display: "flex", alignItems: "center", gap: 4, pointerEvents: "auto" };
const DIVIDER_STYLE: CSSProperties = {
  width: 1, height: 18, margin: "0 2px", backgroundColor: "var(--ttd-brass-bright)", opacity: 0.65, flexShrink: 0,
};
const iconStyle = (size = 15): CSSProperties => ({ width: size, height: size, objectFit: "contain", flexShrink: 0 });

const TRAVELER_SCOPE_TEXT: Readonly<
  Record<TravelerScope, { readonly key: string; readonly en: string; readonly vi: string; readonly zh: string }>
> = {
  off: { key: "ui.map.lens.traveler.off", en: "Off", vi: "Tắt", zh: "关" },
  watched: { key: "ui.map.lens.traveler.watched", en: "Watched", vi: "Theo dõi", zh: "关注" },
  arc_leads: { key: "ui.map.lens.traveler.arc_leads", en: "Arc Leads", vi: "Nhân vật chính", zh: "剧情主角" },
  elites: { key: "ui.map.lens.traveler.elites_short", en: "Elites", vi: "Cao thủ", zh: "精英" },
  all: { key: "ui.map.lens.traveler.all", en: "All", vi: "Tất cả", zh: "全部" },
};

const LEGEND_HEADERS: Readonly<Record<MapLensId, { readonly en: string; readonly vi: string; readonly zh: string }>> = {
  sect_realms: { en: "Realms", vi: "Cương vực", zh: "疆域" },
  geography: { en: "Terrain", vi: "Địa hình", zh: "地形" },
  tax_base: { en: "Prosperity / Dev:", vi: "Phát triển:", zh: "繁荣：" },
  trade_routes: { en: "Economy & Trade", vi: "Kinh tế & Thương mại", zh: "商路贸易" },
  danger_beasts: { en: "Qi Density / Danger", vi: "Linh khí / Hiểm họa", zh: "灵气与险境" },
  qi_density: { en: "Qi Density", vi: "Mật độ linh khí", zh: "灵气密度" },
  population: { en: "Population", vi: "Dân số", zh: "人口分布" },
  great_projects: { en: "Great Projects", vi: "Đại công trình", zh: "大型工程" },
  diplomatic: { en: "Diplomacy", vi: "Ngoại giao", zh: "外交格局" },
  calamity: { en: "Calamity", vi: "Thiên tai", zh: "天劫" },
};

const LEGEND_PAINTED_ICONS: Readonly<Record<string, string>> = {
  great_sect: "/assets/icons/ui/win_sect.png",
  seat: "/assets/map/symbols/great_seat.png",
  road: "/assets/icons/ui/medallion_trade_flow.png",
  hub: "/assets/icons/ui/medallion_prosperity.png",
};

function resolveLocale(locale: string, l10n: L10nStore | undefined): SupportedUiLocale {
  const raw = locale || l10n?.activeLocale() || "en";
  if (raw === PSEUDO_LOCALE || raw === "vi" || raw === "zh_CN") return raw;
  return "en";
}

function localized(
  l10n: L10nStore | undefined,
  locale: SupportedUiLocale,
  key: string,
  en: string,
  vi: string,
  zh: string,
): string {
  if (l10n !== undefined) {
    const targetCatalog = l10n.getCatalog(locale === PSEUDO_LOCALE ? "en" : locale);
    const entry = targetCatalog?.entries.get(key);
    if (entry !== undefined && entry.msgstr.length > 0) {
      if (locale === PSEUDO_LOCALE) {
        return l10n.activeLocale() === PSEUDO_LOCALE ? l10n.t(key) : pseudoTransform(entry.msgstr);
      }
      if (l10n.activeLocale() === locale) {
        const out = l10n.t(key);
        if (out.length > 0 && !out.startsWith("[MISSING:")) {
          return out;
        }
      }
      return entry.msgstr;
    }
  }
  return trUiText(locale, en, vi, zh, l10n);
}

/** 2-row desktop (3-row compact) bottom-center map legend, pinned lenses & utility dock. */
export function MapBottomBar({
  activeLens,
  travelerScope,
  showBorders,
  showNames,
  lensMenuOpen,
  disabled,
  locale,
  viewportWidth: viewportWidthProp,
  l10n,
  onSelectLens,
  onToggleLensMenu,
  onCycleTravelers,
  onToggleBorders,
  onToggleNames,
  onRegionView,
  onZoomIn,
  onZoomOut,
  onResetView,
  onHeightChange,
}: MapBottomBarProps) {
  const barRef = useRef<HTMLDivElement | null>(null);
  const onSelectLensRef = useRef(onSelectLens);
  onSelectLensRef.current = onSelectLens;
  const disabledRef = useRef(disabled);
  disabledRef.current = disabled;
  const onHeightChangeRef = useRef(onHeightChange);
  onHeightChangeRef.current = onHeightChange;
  const [measuredVw, setMeasuredVw] = useState<number>(() =>
    viewportWidthProp ?? (typeof window !== "undefined" ? window.innerWidth : 1920),
  );
  const [optimisticLens, setOptimisticLens] = useState<string | null>(null);

  useEffect(() => {
    setOptimisticLens(null);
  }, [activeLens]);

  useEffect(() => {
    if (viewportWidthProp !== undefined) {
      setMeasuredVw(viewportWidthProp);
      return undefined;
    }
    if (typeof window === "undefined") return undefined;
    const onResize = (): void => setMeasuredVw(window.innerWidth);
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, [viewportWidthProp]);

  const isDesktop = measuredVw >= UI_COMPACT_WIDTH;
  const lane = computeMapBottomBarLaneCenterPx(measuredVw);

  // Bind oracle `Shift+1..0` strategic lens hotkeys once; exempt `map-lens-popover` (`RC15-7A-P2-02`).
  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onKeyDown = (ev: KeyboardEvent): void => {
      if (
        disabledRef.current ||
        ev.defaultPrevented ||
        shouldSuppressHotkey(ev) ||
        isMapInputBlocked('[data-testid="map-lens-popover"]')
      ) {
        return;
      }
      const nextLens = resolveShiftDigitLens(ev);
      if (nextLens === null) return;
      ev.preventDefault();
      onSelectLensRef.current(nextLens);
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  // Measure bar height + bottom offset only when consumer subscribes (`IC-W15-M4-INT-03`, `RC15-7A-P2-02`).
  const hasHeightCallback = onHeightChange !== undefined;
  useEffect(() => {
    if (!hasHeightCallback) return undefined;
    const el = barRef.current;
    if (el === null) return undefined;
    const emit = (): void => {
      const h = el.getBoundingClientRect().height;
      if (Number.isFinite(h) && h > 0) onHeightChangeRef.current?.(Math.ceil(h) + 8);
    };
    emit();
    if (typeof ResizeObserver === "undefined") return undefined;
    const obs = new ResizeObserver(emit);
    obs.observe(el);
    return () => obs.disconnect();
  }, [hasHeightCallback]);

  const uiLocale = resolveLocale(locale, l10n);
  const normalizedLens = normalizeLensId(optimisticLens ?? activeLens);
  const activeSwatches = getActiveLensLegendSwatches(normalizedLens);
  const legendHeader = LEGEND_HEADERS[normalizedLens];
  const legendHeaderText = trUiText(uiLocale, legendHeader.en, legendHeader.vi, legendHeader.zh, l10n);
  const handleSelectLens = (lensId: string): void => {
    setOptimisticLens(lensId);
    onSelectLens(lensId);
  };

  const pinnedModes: readonly {
    readonly id: MapLensId;
    readonly label: string;
    readonly hint: string;
    readonly icon: string;
  }[] = [
    {
      id: "sect_realms",
      label: trUiText(uiLocale, "Realms", "Tông môn", "宗门", l10n),
      hint: localized(l10n, uiLocale, "ui.map.lens.sect_realms.hint", "Sect territories & borders", "Lãnh địa và biên giới tông môn", "宗门疆域与边界"),
      icon: "/assets/icons/ui/win_sect.png",
    },
    {
      id: "geography",
      label: trUiText(uiLocale, "Terrain", "Địa hình", "地形", l10n),
      hint: localized(l10n, uiLocale, "ui.map.lens.geography.hint", "Elevation, rivers & relief", "Địa hình, sông ngòi và núi non", "海拔、山川与水系"),
      icon: "/assets/icons/ui/win_places.png",
    },
    {
      id: "tax_base",
      label: trUiText(uiLocale, "Dev", "Phát triển", "繁荣", l10n),
      hint: localized(l10n, uiLocale, "ui.map.lens.tax_base.hint", "Provincial economic output", "Sản lượng kinh tế châu quận", "州郡经济与灵石产出"),
      icon: "/assets/icons/ui/prov_dev.png",
    },
    {
      id: "trade_routes",
      label: trUiText(uiLocale, "Goods", "Thương lộ", "商贸", l10n),
      hint: localized(l10n, uiLocale, "ui.map.lens.trade_routes.hint", "Caravan roads & trade hubs", "Quan đạo và trung tâm thương mại", "官道商路与交易枢纽"),
      icon: "/assets/icons/ui/bubble_market.png",
    },
    {
      id: "danger_beasts",
      label: trUiText(uiLocale, "Danger", "Hiểm họa", "险境", l10n),
      hint: localized(l10n, uiLocale, "ui.map.lens.danger_beasts.hint", "Beast danger tiers & threats", "Cấp độ nguy hiểm và yêu thú", "妖兽危险等级与威胁"),
      icon: "/assets/icons/ui/win_beasts.png",
    },
  ];

  const tScope = TRAVELER_SCOPE_TEXT[travelerScope];
  const scopeLabel = localized(l10n, uiLocale, tScope.key, tScope.en, tScope.vi, tScope.zh);
  const travelerPrefix = localized(l10n, uiLocale, "ui.map.lens.travelers_short", "Travelers", "Khách", "行旅");
  const zoomOutLabel = localized(l10n, uiLocale, "ui.map.zoom_out_or_the_wheel", "Zoom out (−, or the wheel)", "Thu nhỏ (−, hoặc con lăn chuột)", "缩小");
  const zoomInLabel = localized(l10n, uiLocale, "ui.map.zoom_in_or_the_wheel", "Zoom in (+, or the wheel)", "Phóng to (+, hoặc con lăn chuột)", "放大");
  const resetCamLabel = localized(l10n, uiLocale, "ui.map.continent_view", "Continent view", "Góc nhìn đại lục", "重置视角");

  const bordersTip = localized(
    l10n,
    uiLocale,
    "ui.map.region_and_province_borders_on_the_map_a_set",
    "Region and province borders on the map (a setting for all saves); the great sects' borders always show",
    "Hiển thị ranh giới vùng và châu trên bản đồ (áp dụng cho mọi bản lưu); ranh giới của các đại tông môn luôn hiển thị",
    "切换区域与州郡边界",
  );
  const namesTip = localized(
    l10n,
    uiLocale,
    "ui.map.place_names_on_the_map",
    "Toggle village and mine place names",
    "Bật/tắt tên thôn làng và mỏ khoáng",
    "切换村落与矿脉地名",
  );
  const bordersLabel = localized(l10n, uiLocale, "ui.map.borders", "Borders", "Biên giới", "边界");
  const namesLabel = localized(l10n, uiLocale, "ui.map.names", "Names", "Tên gọi", "地名");

  const modeButtons = (
    <>
      {pinnedModes.map((item) => {
        const isActive = normalizedLens === item.id;
        return (
          <button
            key={item.id}
            type="button"
            disabled={disabled}
            aria-pressed={isActive}
            aria-label={`${item.label} — ${item.hint}`}
            data-testid={`btn-lens-${item.id}`}
            className={`ttd-map-pill ${isActive ? "ttd-map-pill-active" : ""}`}
            onClick={() => handleSelectLens(item.id)}
            {...rosewoodTipHandlers(`hud:lens:${item.id}`, item.label, item.hint)}
          >
            <img src={item.icon} alt="" style={iconStyle(15)} />
            <span>{item.label}</span>
          </button>
        );
      })}
      <button
        type="button"
        disabled={disabled}
        aria-expanded={lensMenuOpen}
        aria-haspopup="dialog"
        aria-controls={MAP_LENS_POPOVER_ID}
        className={`ttd-map-pill ${lensMenuOpen ? "ttd-map-pill-active" : ""}`}
        onClick={onToggleLensMenu}
        data-testid="btn-lens-menu"
      >
        <img src="/assets/icons/ui/badge_observer_eye.png" alt="" style={iconStyle(15)} />
        <span>{trUiText(uiLocale, "Lenses", "Lớp Bản Đồ", "图层", l10n)}</span>
      </button>
    </>
  );

  const utilityButtons = (
    <>
      <button
        type="button"
        className="ttd-map-pill"
        onClick={onRegionView}
        data-testid="btn-region-view"
      >
        <img src="/assets/icons/symbols/sym_travel.png" alt="" style={iconStyle(15)} />
        <span>{localized(l10n, uiLocale, "ui.map.region_view", "Region view", "Góc nhìn khu vực", "区域视图")}</span>
      </button>

      <span style={DIVIDER_STYLE} aria-hidden="true" />

      <button
        type="button"
        className="ttd-map-pill"
        style={{ padding: "3px 8px" }}
        onClick={onZoomOut}
        aria-label={zoomOutLabel}
        data-testid="btn-zoom-out"
      >
        −
      </button>

      <button
        type="button"
        className="ttd-map-pill"
        style={{ padding: "3px 8px" }}
        onClick={onZoomIn}
        aria-label={zoomInLabel}
        data-testid="btn-zoom-in"
      >
        +
      </button>

      <button
        type="button"
        className="ttd-map-pill"
        style={{ padding: "3px 7px" }}
        onClick={onResetView}
        aria-label={resetCamLabel}
        data-testid="btn-zoom-reset"
        {...rosewoodTipHandlers("hud:map:reset", resetCamLabel, resetCamLabel)}
      >
        <img
          src="/assets/icons/ui/zoom_fit.png"
          alt=""
          style={{ ...iconStyle(14), filter: "brightness(1.55) contrast(1.1)" }}
        />
      </button>

      <button
        type="button"
        className={`ttd-map-pill ${showBorders ? "ttd-map-pill-active" : ""}`}
        onClick={onToggleBorders}
        aria-pressed={showBorders}
        data-testid="btn-toggle-borders"
        {...rosewoodTipHandlers("hud:map:borders", bordersLabel, bordersTip)}
      >
        <img src="/assets/icons/ui/win_provinces.png" alt="" style={iconStyle(15)} />
        <span>{bordersLabel}</span>
      </button>

      <button
        type="button"
        className={`ttd-map-pill ${travelerScope !== "off" ? "ttd-map-pill-active" : ""}`}
        disabled={disabled}
        onClick={onCycleTravelers}
        data-testid="btn-cycle-travelers"
      >
        <img src="/assets/icons/symbols/sym_travel.png" alt="" style={iconStyle(15)} />
        <span>{`${travelerPrefix}: ${scopeLabel}`}</span>
      </button>

      <button
        type="button"
        className={`ttd-map-pill ${showNames ? "ttd-map-pill-active" : ""}`}
        onClick={onToggleNames}
        aria-pressed={showNames}
        data-testid="btn-toggle-names"
        {...rosewoodTipHandlers("hud:map:names", namesLabel, namesTip)}
      >
        <img src="/assets/icons/symbols/sym_scroll.png" alt="" style={iconStyle(15)} />
        <span>{namesLabel}</span>
      </button>
    </>
  );

  return (
    <div
      ref={barRef}
      style={{ ...WRAP_BASE_STYLE, left: lane.centerX, maxWidth: lane.maxWidthPx, bottom: isDesktop ? 16 : 8 }}
      role="toolbar"
      aria-label={localized(l10n, uiLocale, "ui.map.bottom_bar.label", "Map Controls & Lenses", "Thanh điều khiển bản đồ", "地图控制与图层")}
      data-testid="map-bottom-bar"
      data-layout-rows={isDesktop ? "2" : "3"}
    >
      {/* Row 1: Dynamic active-lens Legend bar with gold header, painted icons & Dev gradient ramp */}
      <div
        style={{
          ...ROW_STYLE,
          padding: "3px 10px",
          borderRadius: 4,
          backgroundColor: "var(--ttd-lacquer-translucent)",
          border: "1px solid var(--ttd-brass-line)",
          gap: 10,
        }}
        data-testid="map-legend-row"
        data-legend-lens={normalizedLens}
      >
        <span
          data-testid="map-legend-header"
          style={{
            color: "var(--ttd-gold-underline)",
            fontFamily: "var(--ttd-font-body)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 700,
            whiteSpace: "nowrap",
          }}
        >
          {legendHeaderText}
        </span>

        {normalizedLens === "tax_base" ? (
          <>
            {activeSwatches[0] !== undefined && (
              <span
                data-testid={`legend-swatch-${activeSwatches[0].id}`}
                style={{
                  color: "var(--ttd-gold-text)",
                  fontSize: "var(--ttd-text-xs)",
                  whiteSpace: "nowrap",
                }}
              >
                {trUiText(uiLocale, "Low", "Thấp", "低", l10n)}
              </span>
            )}
            <span className="ttd-legend-ramp" data-testid="legend-dev-ramp" aria-hidden="true" />
            {activeSwatches[1] !== undefined && (
              <span
                data-testid={`legend-swatch-${activeSwatches[1].id}`}
                style={{
                  color: "var(--ttd-gold-text)",
                  fontSize: "var(--ttd-text-xs)",
                  whiteSpace: "nowrap",
                }}
              >
                {trUiText(uiLocale, "High", "Cao", "高", l10n)}
              </span>
            )}
          </>
        ) : (
          activeSwatches.map((swatch) => {
            const paintedIcon = LEGEND_PAINTED_ICONS[swatch.id];
            return (
              <span
                key={swatch.id}
                data-testid={`legend-swatch-${swatch.id}`}
                style={{
                  display: "inline-flex",
                  alignItems: "center",
                  gap: 5,
                  color: "var(--ttd-gold-text)",
                  fontFamily: "var(--ttd-font-body)",
                  fontSize: "var(--ttd-text-xs)",
                  whiteSpace: "nowrap",
                }}
              >
                {paintedIcon !== undefined ? (
                  <img src={paintedIcon} alt="" style={iconStyle(15)} />
                ) : (
                  <span
                    aria-hidden="true"
                    style={{
                      width: 9,
                      height: 9,
                      borderRadius: 2,
                      backgroundColor: swatch.swatchVar,
                      border: "1px solid var(--ttd-brass-line)",
                      flexShrink: 0,
                    }}
                  />
                )}
                <span>{localized(l10n, uiLocale, swatch.key, swatch.en, swatch.vi, swatch.zh)}</span>
              </span>
            );
          })
        )}
      </div>

      {/* Row 2: Desktop combines Modes + Utilities in 1 sleek row; Compact (<1500px) wraps cleanly */}
      {isDesktop ? (
        <div style={ROW_STYLE} data-testid="map-toolbar-combined-row">
          {modeButtons}
          <span style={DIVIDER_STYLE} aria-hidden="true" />
          {utilityButtons}
        </div>
      ) : (
        <>
          <div style={ROW_STYLE}>{modeButtons}</div>
          <div style={ROW_STYLE}>{utilityButtons}</div>
        </>
      )}
    </div>
  );
}
