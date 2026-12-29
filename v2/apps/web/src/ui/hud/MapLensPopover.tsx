/**
 * Rosewood Map Lens & Traveler Filter popover controlling `FrontendBlock::observer_map_lens`
 * and `FrontendBlock::map_traveler_filter` via `Command::UpdateFrontend`.
 *
 * Groups all 10 canonical lenses into `GRAND-SIM` and `REGIONAL` sections matching v1
 * `map_lenses_popover.gd`, with 20x20 painted icons, `Shift+1..0` hotkey pills, active
 * lens legend swatch strip, and shared Rosewood hover tooltips (zero native `title=`).
 */

import { useEffect, useRef, type CSSProperties } from "react";
import type { TravelerScope } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform, trUiText, type L10nStore, type SupportedUiLocale } from "../../l10n/index.js";
import { MAP_BOTTOM_SAFE_MARGIN_PX } from "../../render/map/map_camera.js";
import { getActiveLensLegendSwatches, normalizeLensId, type MapLensId } from "../../render/map/map_palettes.js";
import { useModalFocusTrap } from "../overlays/modal_focus.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";
import { LENS_SPEC_BY_ID, type LensGroupId } from "./map_lens_specs.js";

export const MAP_LENS_POPOVER_ID = "ttd-map-lens-popover";

export interface LensOption {
  readonly id: MapLensId;
  readonly group: LensGroupId;
  readonly hotkey: string;
  readonly icon: string;
  readonly label: string;
  readonly labelVi: string;
  readonly labelZh: string;
  readonly hint: string;
  readonly hintVi: string;
  readonly hintZh: string;
}

export const MAP_LENS_OPTIONS: readonly LensOption[] = [
  { id: "sect_realms", group: "grand_sim", hotkey: "Shift+1", icon: LENS_SPEC_BY_ID.sect_realms.icon, label: "Sect Realms", labelVi: "Cương Vực Tông Môn", labelZh: "宗门疆域", hint: "Political territory shading by controlling sect with Great Power medallions.", hintVi: "Lãnh địa và biên giới tông môn.", hintZh: "宗门疆域与边界。" },
  { id: "calamity", group: "grand_sim", hotkey: "Shift+2", icon: LENS_SPEC_BY_ID.calamity.icon, label: "Live Dramas & Calamity", labelVi: "Biến Cố & Thiên Tai", labelZh: "风云与天劫", hint: "Hotspot rings on active emergent dramas, calamities, and scarred provinces.", hintVi: "Đại kiếp nạn và biến cố nổi bật.", hintZh: "活跃剧情与天劫州郡。" },
  { id: "great_projects", group: "grand_sim", hotkey: "Shift+3", icon: LENS_SPEC_BY_ID.great_projects.icon, label: "Titans & Great Projects", labelVi: "Đại Công Trình & Kỳ Quan", labelZh: "奇观与巨擘", hint: "Beacons marking monuments, active builds, and premier sect wonders.", hintVi: "Kỳ quan và công trình đang xây.", hintZh: "宗门奇观与在建工程。" },
  { id: "geography", group: "regional", hotkey: "Shift+4", icon: LENS_SPEC_BY_ID.geography.icon, label: "Terrain", labelVi: "Địa Hình", labelZh: "地形地貌", hint: "Default painted paper and relief continent view.", hintVi: "Địa hình, sông ngòi và núi non.", hintZh: "海拔、山川与水系。" },
  { id: "population", group: "grand_sim", hotkey: "Shift+5", icon: LENS_SPEC_BY_ID.population.icon, label: "Legacy & Population", labelVi: "Dân Cư & Di Sản", labelZh: "人烟与传承", hint: "Living demographic heat map and ancestral lineage settlements.", hintVi: "Mật độ cư dân các châu.", hintZh: "各州郡人口热力图。" },
  { id: "tax_base", group: "regional", hotkey: "Shift+6", icon: LENS_SPEC_BY_ID.tax_base.icon, label: "Development", labelVi: "Phát Triển / Thuế", labelZh: "发展 / 赋税", hint: "Province development tier choropleth across heartlands and wilds.", hintVi: "Sản lượng kinh tế châu quận.", hintZh: "州郡经济与灵石产出。" },
  { id: "trade_routes", group: "regional", hotkey: "Shift+7", icon: LENS_SPEC_BY_ID.trade_routes.icon, label: "Trade Goods & Routes", labelVi: "Thương Lộ & Đặc Sản", labelZh: "商路贸易", hint: "Caravan roads, specialty trade goods, and regional trade hubs.", hintVi: "Quan đạo và trung tâm thương mại.", hintZh: "官道商路与交易枢纽。" },
  { id: "diplomatic", group: "regional", hotkey: "Shift+8", icon: LENS_SPEC_BY_ID.diplomatic.icon, label: "Diplomatic & War", labelVi: "Ngoại Giao & Chiến Tranh", labelZh: "外交与战事", hint: "Active sect wars, alliances, feuds, truces, and contested fronts.", hintVi: "Quan hệ và thế lực tông môn.", hintZh: "宗门战事、仇怨与邦交。" },
  { id: "qi_density", group: "regional", hotkey: "Shift+9", icon: LENS_SPEC_BY_ID.qi_density.icon, label: "Qi Density", labelVi: "Linh Khí", labelZh: "灵气浓度", hint: "Spiritual qi across land and ambient vein concentration.", hintVi: "Phân bố linh khí trên đại lục.", hintZh: "大陆灵脉与灵气分布。" },
  { id: "danger_beasts", group: "regional", hotkey: "Shift+0", icon: LENS_SPEC_BY_ID.danger_beasts.icon, label: "Spirit Qi & Danger", labelVi: "Linh Khí & Hiểm Họa", labelZh: "灵气与妖兽险境", hint: "Effective Land Spirit Qi paired with frontier beast danger borders.", hintVi: "Cấp độ nguy hiểm và yêu thú.", hintZh: "妖兽危险等级与威胁。" },
];

const TRAVELER_SCOPE_OPTIONS: readonly {
  readonly id: TravelerScope;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}[] = [
  { id: "off", en: "Off", vi: "Tắt", zh: "关闭" },
  { id: "watched", en: "Watched", vi: "Theo dõi", zh: "关注" },
  { id: "arc_leads", en: "Arc Leads", vi: "Nhân vật chính", zh: "剧情主角" },
  { id: "elites", en: "Elites & Masters", vi: "Cao thủ & Tông chủ", zh: "高阶与宗主" },
  { id: "all", en: "All", vi: "Tất cả", zh: "全部" },
];

export interface MapLensPopoverProps {
  readonly open: boolean;
  readonly activeLens: string;
  readonly travelerScope: TravelerScope;
  readonly disabled: boolean;
  readonly locale?: string;
  readonly l10n?: L10nStore;
  readonly onSelectLens: (lensId: string) => void;
  readonly onSelectTravelerScope: (scope: TravelerScope) => void;
  readonly onClose: () => void;
}

const POPOVER_STYLE: CSSProperties = {
  position: "absolute",
  bottom: `var(--ttd-map-bottom-safe, ${MAP_BOTTOM_SAFE_MARGIN_PX}px)`,
  left: "50%",
  transform: "translateX(-50%)",
  width: "max(492px, calc(492px * var(--ttd-ui-scale, 1)))",
  maxWidth: "calc(100vw - 24px)",
  maxHeight: "calc(100vh - 160px)",
  overflowY: "auto",
  padding: 12,
  zIndex: "var(--ttd-z-map-lens, 44)",
};

const TITLE_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  marginBottom: 6,
  fontFamily: "var(--ttd-font-heading)",
  fontSize: "var(--ttd-text-large)",
  color: "var(--ttd-brass)",
};

const GROUP_HEADER_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 700,
  color: "var(--ttd-brass-bright)",
  textTransform: "uppercase",
  letterSpacing: "0.08em",
  margin: "8px 0 4px 0",
  paddingBottom: 2,
  borderBottom: "1px solid var(--ttd-rail-divider)",
};

const LENS_GRID_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "1fr 1fr",
  gap: 5,
};

const HOTKEY_PILL_STYLE: CSSProperties = {
  padding: "1px 5px",
  borderRadius: 3,
  backgroundColor: "var(--ttd-recess)",
  border: "1px solid var(--ttd-brass-line)",
  color: "var(--ttd-bone-muted)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 700,
  whiteSpace: "nowrap",
  flexShrink: 0,
};

const LEGEND_STRIP_STYLE: CSSProperties = {
  display: "flex",
  flexWrap: "wrap",
  alignItems: "center",
  gap: 8,
  marginTop: 8,
  padding: "5px 8px",
  borderRadius: 3,
  backgroundColor: "var(--ttd-recess)",
  border: "1px solid var(--ttd-brass-line)",
  fontSize: "var(--ttd-text-xs)",
  color: "var(--ttd-gold-text)",
};

function resolveLocale(locale: string | undefined, l10n: L10nStore | undefined): SupportedUiLocale {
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

/** Popover menu for switching among all 10 grouped campaign map lenses and traveler visibility. */
export function MapLensPopover({
  open,
  activeLens,
  travelerScope,
  disabled,
  locale: localeProp,
  l10n,
  onSelectLens,
  onSelectTravelerScope,
  onClose,
}: MapLensPopoverProps) {
  const popoverRef = useRef<HTMLDivElement | null>(null);
  const onCloseRef = useRef(onClose);
  onCloseRef.current = onClose;

  useModalFocusTrap(popoverRef, open);

  useEffect(() => {
    if (!open || typeof document === "undefined") return undefined;
    const container = popoverRef.current;
    if (container !== null) {
      const activeBtn = container.querySelector<HTMLButtonElement>(
        '[data-testid^="lens-option-"][aria-pressed="true"]:not([disabled])',
      );
      activeBtn?.focus({ preventScroll: true });
    }
    const onPointerDown = (ev: PointerEvent): void => {
      const node = popoverRef.current;
      const target = ev.target;
      if (node === null || !(target instanceof Node)) return;
      if (node.contains(target)) return;
      if (target instanceof Element && target.closest('[data-testid="btn-lens-menu"]') !== null) return;
      onCloseRef.current();
    };
    document.addEventListener("pointerdown", onPointerDown, true);
    return () => { document.removeEventListener("pointerdown", onPointerDown, true); };
  }, [open]);

  if (!open) return null;

  const locale = resolveLocale(localeProp, l10n);
  const normalizedLens = normalizeLensId(activeLens);
  const activeSwatches = getActiveLensLegendSwatches(normalizedLens);
  const grandSimOpts = MAP_LENS_OPTIONS.filter((o) => o.group === "grand_sim");
  const regionalOpts = MAP_LENS_OPTIONS.filter((o) => o.group === "regional");

  const renderLensButton = (opt: LensOption) => {
    const isActive = normalizedLens === opt.id;
    const nameText = localized(l10n, locale, `ui.map.lens.${opt.id}.label`, opt.label, opt.labelVi, opt.labelZh);
    const hintText = localized(l10n, locale, `ui.map.lens.${opt.id}.hint`, opt.hint, opt.hintVi, opt.hintZh);
    const tipProps = createTooltipTriggerProps<HTMLButtonElement>({
      entityKey: `ui:map_lens:${opt.id}`,
      inlineFallback: buildInlineTooltip(`ui:map_lens:${opt.id}`, `${nameText} (${opt.hotkey})`, hintText),
    });
    return (
      <button
        key={opt.id}
        type="button"
        disabled={disabled}
        aria-pressed={isActive}
        data-testid={`lens-option-${opt.id}`}
        className={`ttd-btn ttd-btn-compact ${isActive ? "ttd-btn-active" : ""}`}
        style={{
          display: "flex",
          alignItems: "center",
          gap: 7,
          textAlign: "left",
          padding: "5px 8px",
          minWidth: 0,
          whiteSpace: "normal",
          lineHeight: 1.25,
        }}
        onClick={() => onSelectLens(opt.id)}
        {...tipProps}
      >
        <img src={opt.icon} alt="" width={20} height={20} style={{ objectFit: "contain", flexShrink: 0 }} />
        <span style={{ flex: 1, minWidth: 0, fontWeight: isActive ? 700 : 500, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
          {nameText}
        </span>
        <span style={HOTKEY_PILL_STYLE} data-testid={`lens-hotkey-${opt.id}`}>
          {opt.hotkey}
        </span>
      </button>
    );
  };

  return (
    <div
      ref={popoverRef}
      id={MAP_LENS_POPOVER_ID}
      tabIndex={-1}
      className="ttd-panel"
      style={POPOVER_STYLE}
      role="dialog"
      aria-modal="true"
      aria-label={localized(l10n, locale, "ui.map.lens.dialog_label", "Map Lens Selector", "Bộ chọn lớp bản đồ", "地图图层选择")}
      data-testid="map-lens-popover"
    >
      <div style={TITLE_STYLE}>
        <span>{localized(l10n, locale, "ui.map.lens.title", "Map Lenses", "Lớp Bản Đồ", "地图图层")}</span>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          onClick={onClose}
          aria-label={localized(l10n, locale, "ui.common.close", "Close", "Đóng", "关闭")}
        >
          ×
        </button>
      </div>

      <div style={GROUP_HEADER_STYLE} data-testid="lens-group-grand_sim">
        {localized(l10n, locale, "ui.map.lens.group_grand_sim", "GRAND-SIM", "ĐẠI CHIẾN LƯỢC", "大战略图层")}
      </div>
      <div style={LENS_GRID_STYLE}>{grandSimOpts.map(renderLensButton)}</div>

      <div style={GROUP_HEADER_STYLE} data-testid="lens-group-regional">
        {localized(l10n, locale, "ui.map.lens.group_regional", "REGIONAL", "KHU VỰC & KINH TẾ", "区域与经济")}
      </div>
      <div style={LENS_GRID_STYLE}>{regionalOpts.map(renderLensButton)}</div>

      <div style={LEGEND_STRIP_STYLE} data-testid="lens-popover-legend">
        <span style={{ color: "var(--ttd-brass-bright)", fontWeight: 700 }}>
          {localized(l10n, locale, "ui.map.lens.active_legend", "Legend:", "Chú giải:", "图例：")}
        </span>
        {activeSwatches.map((sw) => (
          <span key={sw.id} style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
            <span
              aria-hidden="true"
              style={{
                width: 9,
                height: 9,
                borderRadius: 2,
                backgroundColor: sw.swatchVar,
                border: "1px solid var(--ttd-brass-line)",
                flexShrink: 0,
              }}
            />
            <span>{localized(l10n, locale, sw.key, sw.en, sw.vi, sw.zh)}</span>
          </span>
        ))}
      </div>

      <div style={GROUP_HEADER_STYLE}>
        {localized(l10n, locale, "ui.map.lens.travelers_heading", "Traveler Markers", "Dấu Du Hành", "行旅标记")}
      </div>
      <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
        {TRAVELER_SCOPE_OPTIONS.map((scope) => {
          const isActive = travelerScope === scope.id;
          return (
            <button
              key={scope.id}
              type="button"
              disabled={disabled}
              aria-pressed={isActive}
              data-testid={`traveler-scope-${scope.id}`}
              className={`ttd-btn ttd-btn-compact ${isActive ? "ttd-btn-active" : ""}`}
              style={{ flex: 1 }}
              onClick={() => onSelectTravelerScope(scope.id)}
            >
              {localized(l10n, locale, `ui.map.lens.traveler.${scope.id}`, scope.en, scope.vi, scope.zh)}
            </button>
          );
        })}
      </div>
    </div>
  );
}
