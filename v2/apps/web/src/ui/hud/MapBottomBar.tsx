/**
 * Bottom-center 2-row Rosewood map legend & combined lens/utility bar (`01_map.png`, `V02` F-16..F-18).
 *
 * Swaps the 4 pinned lenses cleanly between Observer Mode and Mortal Play (`map_lenses_popover.gd:160-172`),
 * attaches shared Rosewood tooltips to every Z4 control, and toggles `Region view` <-> `Continent view`.
 */

import { useEffect, useLayoutEffect, useRef, useState, type CSSProperties, type FocusEvent, type KeyboardEvent as ReactKeyboardEvent, type MouseEvent } from "react";
import type { TooltipView, TravelerScope } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform, trUiText, type L10nStore, type SupportedUiLocale } from "../../l10n/index.js";
import { isMapInputBlocked, resolveShiftDigitLens } from "../../render/map/map_input.js";
import { getActiveLensLegendSwatches, normalizeLensId, type MapLensId } from "../../render/map/map_palettes.js";
import { hoverWindowTooltip, leaveWindowTooltip, openWindowTooltipImmediate } from "../components/WindowTooltipPortal.js";
import { shouldSuppressHotkey } from "../input/index.js";
import { UI_COMPACT_WIDTH } from "../shell/ui_windows_config.js";
import { MAP_LENS_POPOVER_ID } from "./MapLensPopover.js";
import { getPinnedLensesForMode, LENS_SPEC_BY_ID } from "./map_lens_specs.js";

export const MAP_BOTTOM_LANE_LEFT_PX = 112;
export const MAP_BOTTOM_LANE_RIGHT_PX = 348;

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

/** One-line width of a toolbar group, summed from its children so it stays right after the group wraps. */
function naturalRowWidthPx(row: HTMLElement): number {
  const widths = Array.from(row.children, (c) => {
    const cs = getComputedStyle(c);
    return c.getBoundingClientRect().width + parseFloat(cs.marginLeft) + parseFloat(cs.marginRight);
  });
  return widths.reduce((sum, w) => sum + w, Math.max(0, widths.length - 1) * ROW_GAP_PX);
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
  readonly observerMode?: boolean;
  readonly isNearZoom?: boolean;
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
  readonly onHeightChange?: (heightPx: number) => void;
}

const WRAP_BASE_STYLE: CSSProperties = {
  position: "absolute", transform: "translateX(-50%)", display: "flex", flexDirection: "column",
  alignItems: "center", gap: 5, zIndex: 22, width: "max-content", pointerEvents: "none",
};
const ROW_GAP_PX = 4;
const ROW_STYLE: CSSProperties = {
  display: "flex", alignItems: "center", justifyContent: "center", flexWrap: "wrap", gap: ROW_GAP_PX,
  maxWidth: "100%", boxSizing: "border-box", pointerEvents: "auto",
};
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
  calamity: { en: "Live Dramas & Calamity", vi: "Biến cố & Thiên tai", zh: "风云与天劫" },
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
        if (out.length > 0 && !out.startsWith("[MISSING:")) return out;
      }
      return entry.msgstr;
    }
  }
  return trUiText(locale, en, vi, zh, l10n);
}

/** 2-row desktop (3-row compact) bottom-center map legend, mode-aware pinned lenses & utility dock. */
export function MapBottomBar({
  activeLens,
  travelerScope,
  showBorders,
  showNames,
  lensMenuOpen,
  observerMode = false,
  isNearZoom = false,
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
  const modesRef = useRef<HTMLDivElement | null>(null);
  const utilsRef = useRef<HTMLDivElement | null>(null);
  const [combinedWidthPx, setCombinedWidthPx] = useState(0);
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

  useEffect(() => { setOptimisticLens(null); }, [activeLens]);
  useEffect(() => {
    if (viewportWidthProp !== undefined) { setMeasuredVw(viewportWidthProp); return undefined; }
    if (typeof window === "undefined") return undefined;
    const onResize = (): void => setMeasuredVw(window.innerWidth);
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, [viewportWidthProp]);

  const lane = computeMapBottomBarLaneCenterPx(measuredVw);
  // Vietnamese labels run wider than the lane at some desktop widths, so the shared row also has to fit.
  const isDesktop = measuredVw >= UI_COMPACT_WIDTH && combinedWidthPx <= lane.maxWidthPx;

  useLayoutEffect(() => {
    const groups = [modesRef.current, utilsRef.current].filter((el) => el !== null);
    if (groups.length < 2) return undefined;
    const measure = (): void => {
      // Divider (1px + 4px margins) and the two gaps around it.
      setCombinedWidthPx(Math.ceil(groups.reduce((sum, el) => sum + naturalRowWidthPx(el), 5 + ROW_GAP_PX * 2)));
    };
    measure();
    if (typeof ResizeObserver === "undefined") return undefined;
    const obs = new ResizeObserver(measure);
    for (const group of groups) for (const child of Array.from(group.children)) obs.observe(child);
    return () => obs.disconnect();
  }, [isDesktop, observerMode, locale]);

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onKeyDown = (ev: KeyboardEvent): void => {
      if (disabledRef.current || ev.defaultPrevented || shouldSuppressHotkey(ev) || isMapInputBlocked('[data-testid="map-lens-popover"]')) return;
      const nextLens = resolveShiftDigitLens(ev);
      if (nextLens === null) return;
      ev.preventDefault();
      onSelectLensRef.current(nextLens);
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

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
  const handleSelectLens = (lensId: string): void => { setOptimisticLens(lensId); onSelectLens(lensId); };

  const pinnedIds = getPinnedLensesForMode(observerMode);
  const pinnedModes = pinnedIds.map((id) => {
    const spec = LENS_SPEC_BY_ID[id];
    return {
      id,
      label: trUiText(uiLocale, spec.shortEn, spec.shortVi, spec.shortZh, l10n),
      hint: localized(l10n, uiLocale, `ui.map.lens.${id}.hint`, spec.hintEn, spec.hintVi, spec.hintZh),
      icon: spec.icon,
    };
  });

  const tScope = TRAVELER_SCOPE_TEXT[travelerScope];
  const scopeLabel = localized(l10n, uiLocale, tScope.key, tScope.en, tScope.vi, tScope.zh);
  const travelerPrefix = localized(l10n, uiLocale, "ui.map.lens.travelers_short", "Travelers", "Khách", "行旅");
  const lensesLabel = trUiText(uiLocale, "Lenses", "Lớp Bản Đồ", "图层", l10n);
  const lensesTip = trUiText(uiLocale, "Open all 10 map lenses & traveler filters (Shift+1..0)", "Mở toàn bộ 10 lớp bản đồ & bộ lọc hành khách (Shift+1..0)", "打开全部 10 种地图图层与行旅筛选 (Shift+1..0)", l10n);
  const regionToggleLabel = isNearZoom
    ? localized(l10n, uiLocale, "ui.map.continent_view", "Continent view", "Góc nhìn đại lục", "大陆视图")
    : localized(l10n, uiLocale, "ui.map.region_view", "Region view", "Góc nhìn khu vực", "区域视图");
  const regionToggleTip = isNearZoom
    ? trUiText(uiLocale, "Zoom back out to the full continent view", "Thu nhỏ về toàn cảnh đại lục", "缩回大陆全景视图", l10n)
    : trUiText(uiLocale, "Zoom in to your current region or selected province", "Phóng to khu vực hiện tại hoặc châu đã chọn", "缩放至当前区域或已选州郡", l10n);
  const zoomOutLabel = localized(l10n, uiLocale, "ui.map.zoom_out_or_the_wheel", "Zoom out (−, or the wheel)", "Thu nhỏ (−, hoặc con lăn chuột)", "缩小");
  const zoomInLabel = localized(l10n, uiLocale, "ui.map.zoom_in_or_the_wheel", "Zoom in (+, or the wheel)", "Phóng to (+, hoặc con lăn chuột)", "放大");
  const resetCamLabel = localized(l10n, uiLocale, "ui.map.continent_view", "Continent view", "Góc nhìn đại lục", "重置视角");
  const travelersTip = trUiText(uiLocale, "Cycle traveler markers shown on the campaign map (Off / Watched / Arc Leads / Elites / All)", "Xoay vòng phạm vi hiển thị hành khách trên bản đồ", "切换地图行旅标记显示范围（关闭/关注/主角/精英/全部）", l10n);
  const bordersTip = localized(l10n, uiLocale, "ui.map.region_and_province_borders_on_the_map_a_set", "Region and province borders on the map (a setting for all saves); the great sects' borders always show", "Hiển thị ranh giới vùng và châu trên bản đồ; ranh giới đại tông môn luôn hiển thị", "切换区域与州郡边界");
  const namesTip = localized(l10n, uiLocale, "ui.map.place_names_on_the_map", "Toggle village and mine place names", "Bật/tắt tên thôn làng và mỏ khoáng", "切换村落与矿脉地名");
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
        {...rosewoodTipHandlers("hud:map:lenses", lensesLabel, lensesTip)}
      >
        <img src="/assets/icons/ui/badge_observer_eye.png" alt="" style={iconStyle(15)} />
        <span>{lensesLabel}</span>
      </button>
    </>
  );

  const utilityButtons = (
    <>
      <button
        type="button"
        className={`ttd-map-pill ${isNearZoom ? "ttd-map-pill-active" : ""}`}
        onClick={onRegionView}
        data-testid="btn-region-view"
        data-zoom-mode={isNearZoom ? "continent" : "region"}
        {...rosewoodTipHandlers("hud:map:region_view", regionToggleLabel, regionToggleTip)}
      >
        <img src="/assets/icons/symbols/sym_travel.png" alt="" style={iconStyle(15)} />
        <span>{regionToggleLabel}</span>
      </button>

      <span style={DIVIDER_STYLE} aria-hidden="true" />

      <button
        type="button"
        className="ttd-map-pill"
        style={{ padding: "3px 8px" }}
        onClick={onZoomOut}
        aria-label={zoomOutLabel}
        data-testid="btn-zoom-out"
        {...rosewoodTipHandlers("hud:map:zoom_out", zoomOutLabel, zoomOutLabel)}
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
        {...rosewoodTipHandlers("hud:map:zoom_in", zoomInLabel, zoomInLabel)}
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
        <img src="/assets/icons/ui/zoom_fit.png" alt="" style={{ ...iconStyle(14), filter: "brightness(1.55) contrast(1.1)" }} />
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
        {...rosewoodTipHandlers("hud:map:travelers", `${travelerPrefix}: ${scopeLabel}`, travelersTip)}
      >
        <img src="/assets/icons/ui/bubble_people.png" alt="" style={iconStyle(15)} />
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
      data-pinned-mode={observerMode ? "observer" : "mortal"}
    >
      <div
        style={{
          ...ROW_STYLE,
          padding: "3px 10px",
          borderRadius: 4,
          backgroundColor: "var(--ttd-lacquer-translucent)",
          border: "1px solid var(--ttd-brass-line)",
          gap: "2px 10px",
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
              <span data-testid={`legend-swatch-${activeSwatches[0].id}`} style={{ color: "var(--ttd-gold-text)", fontSize: "var(--ttd-text-xs)", whiteSpace: "nowrap" }}>
                {trUiText(uiLocale, "Low", "Thấp", "低", l10n)}
              </span>
            )}
            <span className="ttd-legend-ramp" data-testid="legend-dev-ramp" aria-hidden="true" />
            {activeSwatches[1] !== undefined && (
              <span data-testid={`legend-swatch-${activeSwatches[1].id}`} style={{ color: "var(--ttd-gold-text)", fontSize: "var(--ttd-text-xs)", whiteSpace: "nowrap" }}>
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
                  <span aria-hidden="true" style={{ width: 9, height: 9, borderRadius: 2, backgroundColor: swatch.swatchVar, border: "1px solid var(--ttd-brass-line)", flexShrink: 0 }} />
                )}
                <span>{localized(l10n, uiLocale, swatch.key, swatch.en, swatch.vi, swatch.zh)}</span>
              </span>
            );
          })
        )}
      </div>

      {isDesktop ? (
        <div style={{ ...ROW_STYLE, flexWrap: "nowrap" }} data-testid="map-toolbar-combined-row">
          <div ref={modesRef} style={ROW_STYLE}>{modeButtons}</div>
          <span style={DIVIDER_STYLE} aria-hidden="true" />
          <div ref={utilsRef} style={ROW_STYLE}>{utilityButtons}</div>
        </div>
      ) : (
        <>
          <div ref={modesRef} style={ROW_STYLE}>{modeButtons}</div>
          <div ref={utilsRef} style={ROW_STYLE}>{utilityButtons}</div>
        </>
      )}
    </div>
  );
}
