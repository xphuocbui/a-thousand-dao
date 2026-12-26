/**
 * Bottom-center 3-row Rosewood map legend, lens mode, and camera bar.
 *
 * Row 1 renders the dynamic active-lens swatch legend (`RC607-P1-08`), Row 2 renders canonical
 * pinned lenses + the 10-lens popover trigger (`RC607-P2-02` ARIA attributes), Row 3 renders
 * camera & visibility toggles (`RC607-P2-09` dedicated keys), and `Shift+1..0` strategic lens
 * hotkeys bind globally while respecting `MODAL_BLOCKER_SELECTOR` & `shouldSuppressHotkey`.
 * Zero raw `#hex`, zero `three` imports, fonts `>= 11px`.
 */

import { useEffect, useRef, type CSSProperties } from "react";
import type { TravelerScope } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform, trUiText, type L10nStore, type SupportedUiLocale } from "../../l10n/index.js";
import { isMapInputBlocked, resolveShiftDigitLens } from "../../render/map/map_input.js";
import {
  getActiveLensLegendSwatches,
  normalizeLensId,
  type MapLensId,
} from "../../render/map/map_palettes.js";
import { shouldSuppressHotkey } from "../input/index.js";
import { MAP_LENS_POPOVER_ID } from "./MapLensPopover.js";

export interface MapBottomBarProps {
  readonly activeLens: string;
  readonly travelerScope: TravelerScope;
  readonly showBorders: boolean;
  readonly showNames: boolean;
  readonly lensMenuOpen: boolean;
  readonly disabled: boolean;
  readonly locale: string;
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

const TRAVELER_SCOPE_TEXT: Readonly<
  Record<TravelerScope, { readonly key: string; readonly en: string; readonly vi: string; readonly zh: string }>
> = {
  off: { key: "ui.map.lens.traveler.off", en: "Off", vi: "Tắt", zh: "关" },
  watched: { key: "ui.map.lens.traveler.watched", en: "Watched", vi: "Theo dõi", zh: "关注" },
  arc_leads: { key: "ui.map.lens.traveler.arc_leads", en: "Arc Leads", vi: "Nhân vật chính", zh: "剧情主角" },
  elites: { key: "ui.map.lens.traveler.elites_short", en: "Elites", vi: "Cao thủ", zh: "精英" },
  all: { key: "ui.map.lens.traveler.all", en: "All", vi: "Tất cả", zh: "全部" },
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

/** 3-row bottom-center map legend, canonical pinned lenses, and camera utility dock. */
export function MapBottomBar({
  activeLens,
  travelerScope,
  showBorders,
  showNames,
  lensMenuOpen,
  disabled,
  locale,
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

  // Bind oracle `Shift+1..0` strategic lens hotkeys once; exempt `map-lens-popover` so its own advertised shortcuts work (`RC15-7A-P2-02`).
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

  // Measure bar height + `bottom: 8` offset only when consumer subscribes (`IC-W15-M4-INT-03`, `RC15-7A-P2-02`).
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
  const normalizedLens = normalizeLensId(activeLens);
  const activeSwatches = getActiveLensLegendSwatches(normalizedLens);

  const pinnedModes: readonly {
    readonly id: MapLensId;
    readonly label: string;
    readonly hint: string;
    readonly icon: string;
  }[] = [
    {
      id: "sect_realms",
      label: localized(l10n, uiLocale, "ui.map.lens.sect_realms.label", "Political / Sects", "Chính trị / Tông môn", "政治 / 宗门"),
      hint: localized(l10n, uiLocale, "ui.map.lens.sect_realms.hint", "Sect territories & borders", "Lãnh địa và biên giới tông môn", "宗门疆域与边界"),
      icon: "/assets/icons/ui/win_sect.png",
    },
    {
      id: "geography",
      label: localized(l10n, uiLocale, "ui.map.lens.geography.label", "Geography", "Địa lý", "地形地貌"),
      hint: localized(l10n, uiLocale, "ui.map.lens.geography.hint", "Elevation, rivers & relief", "Địa hình, sông ngòi và núi non", "海拔、山川与水系"),
      icon: "/assets/icons/ui/win_places.png",
    },
    {
      id: "tax_base",
      label: localized(l10n, uiLocale, "ui.map.lens.tax_base.label", "Prosperity / Tax", "Phát triển / Thuế", "繁荣 / 赋税"),
      hint: localized(l10n, uiLocale, "ui.map.lens.tax_base.hint", "Provincial economic output", "Sản lượng kinh tế châu quận", "州郡经济与灵石产出"),
      icon: "/assets/icons/ui/prov_dev.png",
    },
    {
      id: "trade_routes",
      label: localized(l10n, uiLocale, "ui.map.lens.trade_routes.label", "Trade Routes", "Thương lộ", "商路贸易"),
      hint: localized(l10n, uiLocale, "ui.map.lens.trade_routes.hint", "Caravan roads & trade hubs", "Quan đạo và trung tâm thương mại", "官道商路与交易枢纽"),
      icon: "/assets/icons/ui/medallion_trade_flow.png",
    },
    {
      id: "danger_beasts",
      label: localized(l10n, uiLocale, "ui.map.lens.danger_beasts.label", "Danger & Beasts", "Hiểm họa & Yêu thú", "险境与妖兽"),
      hint: localized(l10n, uiLocale, "ui.map.lens.danger_beasts.hint", "Beast danger tiers & threats", "Cấp độ nguy hiểm và yêu thú", "妖兽危险等级与威胁"),
      icon: "/assets/icons/ui/badge_war_banner.png",
    },
  ];

  const tScope = TRAVELER_SCOPE_TEXT[travelerScope];
  const scopeLabel = localized(l10n, uiLocale, tScope.key, tScope.en, tScope.vi, tScope.zh);
  const travelerPrefix = localized(l10n, uiLocale, "ui.map.lens.travelers_short", "Travelers", "Khách", "行旅");
  const zoomOutLabel = localized(l10n, uiLocale, "ui.map.zoom_out_or_the_wheel", "Zoom out", "Thu nhỏ", "缩小");
  const zoomInLabel = localized(l10n, uiLocale, "ui.map.zoom_in_or_the_wheel", "Zoom in", "Phóng to", "放大");
  const resetCamLabel = localized(l10n, uiLocale, "ui.map.continent_view", "Reset camera", "Đưa về giữa bản đồ", "重置视角");

  return (
    <div
      ref={barRef}
      style={WRAP_STYLE}
      role="toolbar"
      aria-label={localized(l10n, uiLocale, "ui.map.bottom_bar.label", "Map Controls & Lenses", "Thanh điều khiển bản đồ", "地图控制与图层")}
      data-testid="map-bottom-bar"
    >
      {/* Row 1: Dynamic active-lens swatch legend (`RC607-P1-08`, no Row 2 duplication) */}
      <div
        style={{
          ...ROW_STYLE,
          padding: "2px 10px",
          borderRadius: 4,
          backgroundColor: "var(--ttd-lacquer-translucent)",
          border: "1px solid var(--ttd-brass-line)",
          gap: 10,
        }}
        data-testid="map-legend-row"
        data-legend-lens={normalizedLens}
      >
        {activeSwatches.map((swatch) => (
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
            <span>{localized(l10n, uiLocale, swatch.key, swatch.en, swatch.vi, swatch.zh)}</span>
          </span>
        ))}
      </div>

      {/* Row 2: Canonical pinned lens modes + Lenses popover */}
      <div style={ROW_STYLE}>
        {pinnedModes.map((item) => {
          const isActive = normalizedLens === item.id;
          return (
            <button
              key={item.id}
              type="button"
              disabled={disabled}
              title={item.hint}
              aria-pressed={isActive}
              data-testid={`btn-lens-${item.id}`}
              className={`ttd-map-pill ${isActive ? "ttd-map-pill-active" : ""}`}
              onClick={() => onSelectLens(item.id)}
            >
              <img src={item.icon} alt="" style={iconStyle(13)} />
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
          <img src="/assets/icons/ui/badge_search_lens.png" alt="" style={iconStyle(13)} />
          <span>{localized(l10n, uiLocale, "ui.map.lens.title", "Lenses", "Bộ lọc", "图层")}</span>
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
          <span>{localized(l10n, uiLocale, "ui.map.region_view", "Region view", "Vùng", "区域视图")}</span>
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
          title={resetCamLabel}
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
          title={localized(
            l10n,
            uiLocale,
            "ui.map.region_and_province_borders_on_the_map_a_set",
            "Toggle region and province borders",
            "Bật/tắt ranh giới tỉnh và vùng",
            "切换区域与州郡边界",
          )}
        >
          <span>{localized(l10n, uiLocale, "ui.map.borders", "Borders", "Biên giới", "边界")}</span>
        </button>

        <button
          type="button"
          className={`ttd-map-pill ${travelerScope !== "off" ? "ttd-map-pill-active" : ""}`}
          disabled={disabled}
          onClick={onCycleTravelers}
          data-testid="btn-cycle-travelers"
        >
          <span>{`${travelerPrefix}: ${scopeLabel}`}</span>
        </button>

        <button
          type="button"
          className={`ttd-map-pill ${showNames ? "ttd-map-pill-active" : ""}`}
          onClick={onToggleNames}
          aria-pressed={showNames}
          data-testid="btn-toggle-names"
          title={localized(
            l10n,
            uiLocale,
            "ui.map.place_names_on_the_map",
            "Toggle village and mine place names",
            "Bật/tắt tên thôn làng và mỏ khoáng",
            "切换村落与矿脉地名",
          )}
        >
          <span>{localized(l10n, uiLocale, "ui.map.names", "Names", "Tên gọi", "地名")}</span>
        </button>
      </div>
    </div>
  );
}
