/**
 * Rosewood Map Lens & Traveler Filter popover controlling `FrontendBlock::observer_map_lens`
 * and `FrontendBlock::map_traveler_filter` via `Command::UpdateFrontend`.
 *
 * Exposes all 10 canonical lenses matching `render/map/map_palettes.ts` (`IC-X01`, `RC607-P1-08`),
 * honors optional `locale` prop (`IC-M4-01`), outside-pointerdown dismissal, and modal focus trap
 * with active-lens initial focus & focus restoration (`RC607-P2-02`).
 */

import { useEffect, useRef, type CSSProperties } from "react";
import type { TravelerScope } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform, trUiText, type L10nStore, type SupportedUiLocale } from "../../l10n/index.js";
import { MAP_BOTTOM_SAFE_MARGIN_PX } from "../../render/map/map_camera.js";
import { normalizeLensId } from "../../render/map/map_palettes.js";
import { useModalFocusTrap } from "../overlays/modal_focus.js";

export const MAP_LENS_POPOVER_ID = "ttd-map-lens-popover";

export interface LensOption {
  readonly id: string;
  readonly label: string;
  readonly labelVi: string;
  readonly labelZh: string;
  readonly hint: string;
  readonly hintVi: string;
  readonly hintZh: string;
}

export const MAP_LENS_OPTIONS: readonly LensOption[] = [
  {
    id: "sect_realms",
    label: "Political / Sects",
    labelVi: "Chính trị / Tông môn",
    labelZh: "政治 / 宗门",
    hint: "Sect territories & borders",
    hintVi: "Lãnh địa và biên giới tông môn",
    hintZh: "宗门疆域与边界",
  },
  {
    id: "geography",
    label: "Geography",
    labelVi: "Địa lý",
    labelZh: "地形地貌",
    hint: "Elevation, rivers & relief",
    hintVi: "Địa hình, sông ngòi và núi non",
    hintZh: "海拔、山川与水系",
  },
  {
    id: "qi_density",
    label: "Qi Density",
    labelVi: "Linh khí",
    labelZh: "灵气浓度",
    hint: "Spiritual qi across land",
    hintVi: "Phân bố linh khí trên đại lục",
    hintZh: "大陆灵脉与灵气分布",
  },
  {
    id: "population",
    label: "Population",
    labelVi: "Dân số",
    labelZh: "人口",
    hint: "Living demographic heat map",
    hintVi: "Mật độ cư dân các châu",
    hintZh: "各州郡人口热力图",
  },
  {
    id: "tax_base",
    label: "Prosperity / Tax",
    labelVi: "Phát triển / Thuế",
    labelZh: "繁荣 / 赋税",
    hint: "Provincial economic output",
    hintVi: "Sản lượng kinh tế châu quận",
    hintZh: "州郡经济与灵石产出",
  },
  {
    id: "great_projects",
    label: "Great Projects",
    labelVi: "Đại công trình",
    labelZh: "大型工程",
    hint: "Monuments & active builds",
    hintVi: "Kỳ quan và công trình đang xây",
    hintZh: "宗门奇观与在建工程",
  },
  {
    id: "danger_beasts",
    label: "Danger & Beasts",
    labelVi: "Hiểm họa & Yêu thú",
    labelZh: "险境与妖兽",
    hint: "Beast danger tiers & threats",
    hintVi: "Cấp độ nguy hiểm và yêu thú",
    hintZh: "妖兽危险等级与威胁",
  },
  {
    id: "trade_routes",
    label: "Trade Routes",
    labelVi: "Thương lộ",
    labelZh: "商路贸易",
    hint: "Caravan roads & trade hubs",
    hintVi: "Quan đạo và trung tâm thương mại",
    hintZh: "官道商路与交易枢纽",
  },
  {
    id: "diplomatic",
    label: "Diplomatic",
    labelVi: "Ngoại giao",
    labelZh: "外交势力",
    hint: "Sect relations & alignment",
    hintVi: "Quan hệ và thế lực tông môn",
    hintZh: "宗门战事、仇怨与邦交",
  },
  {
    id: "calamity",
    label: "Calamity & Era",
    labelVi: "Thiên tai & Kỷ nguyên",
    labelZh: "天灾与纪元",
    hint: "World calamities & scarred provinces",
    hintVi: "Đại kiếp nạn và vùng đất bị tàn phá",
    hintZh: "大劫降临与劫痕州郡",
  },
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
  width: 440,
  maxWidth: "calc(100vw - 24px)",
  maxHeight: "calc(100vh - 180px)",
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

const SECTION_LABEL_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-xs)",
  color: "var(--ttd-bone-muted)",
  textTransform: "uppercase",
  letterSpacing: "0.05em",
  margin: "8px 0 4px 0",
};

const LENS_GRID_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "1fr 1fr",
  gap: 4,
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
        if (out.length > 0 && !out.startsWith("[MISSING:")) {
          return out;
        }
      }
      return entry.msgstr;
    }
  }
  return trUiText(locale, en, vi, zh, l10n);
}

/** Popover menu for switching among all 10 campaign map lenses and traveler visibility. */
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

  // Shared LIFO focus trap so higher-z modals (`SettingsModal`, `EventDialogueModal`) keep Tab ownership (`RC15-7A-P2-02`).
  useModalFocusTrap(popoverRef, open);

  // Active-lens initial focus + outside-pointerdown dismissal (`RC607-P2-02`).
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
      if (target instanceof Element && target.closest('[data-testid="btn-lens-menu"]') !== null) {
        return;
      }
      onCloseRef.current();
    };

    document.addEventListener("pointerdown", onPointerDown, true);
    return () => {
      document.removeEventListener("pointerdown", onPointerDown, true);
    };
  }, [open]);

  if (!open) {
    return null;
  }

  const locale = resolveLocale(localeProp, l10n);
  const normalizedLens = normalizeLensId(activeLens);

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
        <span>{localized(l10n, locale, "ui.map.lens.title", "Map Lens", "Lớp Bản Đồ", "地图图层")}</span>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          onClick={onClose}
          aria-label={localized(l10n, locale, "ui.common.close", "Close", "Đóng", "关闭")}
        >
          ×
        </button>
      </div>

      <div style={LENS_GRID_STYLE}>
        {MAP_LENS_OPTIONS.map((opt, idx) => {
          const isActive = normalizedLens === opt.id;
          const shortcutHint = idx === 9 ? "Shift+0" : `Shift+${idx + 1}`;
          return (
            <button
              key={opt.id}
              type="button"
              disabled={disabled}
              aria-pressed={isActive}
              title={shortcutHint}
              data-testid={`lens-option-${opt.id}`}
              className={`ttd-btn ttd-btn-compact ${isActive ? "ttd-btn-active" : ""}`}
              style={{
                display: "flex",
                flexDirection: "column",
                alignItems: "flex-start",
                gap: 2,
                textAlign: "left",
                padding: "6px 9px",
                minWidth: 0,
                whiteSpace: "normal",
                lineHeight: 1.25,
              }}
              onClick={() => onSelectLens(opt.id)}
            >
              <div style={{ fontWeight: isActive ? 700 : 500, whiteSpace: "normal" }}>
                {localized(l10n, locale, `ui.map.lens.${opt.id}.label`, opt.label, opt.labelVi, opt.labelZh)}
              </div>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", whiteSpace: "normal", overflowWrap: "break-word", lineHeight: 1.3 }}>
                {localized(l10n, locale, `ui.map.lens.${opt.id}.hint`, opt.hint, opt.hintVi, opt.hintZh)}
              </div>
            </button>
          );
        })}
      </div>

      <div style={SECTION_LABEL_STYLE}>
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
