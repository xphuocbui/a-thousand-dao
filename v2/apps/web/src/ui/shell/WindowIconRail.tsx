/**
 * Responsive right-edge navigation rail matching v1 `01_map.png` (`V03-01..V03-17`, `IC-W20-06`).
 *
 * - Desktop (`>= 1500px`): 1-column `220px` labeled rosewood rail (`34px` rows, `24px` icon +
 *   `"Label (K)"`), `14` mortal buttons grouped into 3 brass-divided clusters (`Self` / `World`
 *   / `Chronicles`), `9` observer buttons starting with `Character Finder (F)`, and an
 *   unobtrusive `18px` `More…` micro-tab opening the secondary drawer to the left (`right: 232`).
 * - Compact (`< 1500px`): 2-column `52x38px` icon grid with corner hotkey pills and
 *   `Outliner (O)` (`tooltip_pin_brass.png`) in slot #15 + `More…` in slot #16.
 * - Publishes `--ttd-rail-width` (`222px` / `109px`) and `--ttd-rail-bottom-y` on `:root`
 *   so `RightRailStack` (`FirstStepsCard` + `OutlinerPanel`) docks `6px` beneath cleanly.
 *
 * Strictly zero raw `#hex`, zero `three` imports. Preserves `PRIMARY_RAIL_ITEMS.length === 15`,
 * `MORE_RAIL_ITEMS.length === 11`, `OBSERVER_Z2_HIDDEN_KINDS`, `shell-window-launchers`,
 * `btn-open-window-<kind>`, and `btn-rail-more`.
 */

import { useEffect, useLayoutEffect, useRef, useState, type CSSProperties } from "react";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import {
  closeActiveWindowPanel,
  hasWindowNavigationHandler,
  navigateToWindow,
  useWindowLocale,
} from "../components/window_runtime.js";
import { useSimSession } from "../hud/use_world_session.js";
import {
  buildInlineTooltip,
  createTooltipTriggerProps,
  useTooltipTrigger,
} from "../tooltip/use_tooltip_trigger.js";
import {
  isCoveredByHigherSurface,
  isImeComposingEvent,
  isTextInputActive,
  isTopHudPopoverEsc,
  registerHudPopoverEsc,
} from "../input/input_guards.js";
import { UI_COMPACT_WIDTH } from "./ui_windows_config.js";

/** Minimum viewport height required for the tall 1-column labeled desktop rail (`W21-07-01`). */
export const DESKTOP_RAIL_MIN_HEIGHT = 980;

const LIFECYCLE_PREVIEW_KINDS: ReadonlySet<string> = new Set([
  "fight",
  "tribulation",
  "succession",
]);

/** Returns true when both viewport width and height can host the 1-col labeled desktop rail. */
export function shouldUseDesktopLabeledRail(
  viewportWidth: number,
  viewportHeight?: number,
): boolean {
  return (
    viewportWidth >= UI_COMPACT_WIDTH &&
    (viewportHeight === undefined || viewportHeight >= DESKTOP_RAIL_MIN_HEIGHT)
  );
}

/** Resolves mode-aware hotkey hint (Mortal binds `Ctrl+F` for Character Finder vs `F` for Refining). */
export function resolveRailHotkey(
  item: RailLauncherItem,
  observerMode: boolean,
): string | undefined {
  if (item.kind === "character_finder") {
    return observerMode ? "F" : "Ctrl+F";
  }
  return item.hotkey;
}

export interface RailLauncherItem {
  readonly kind: string;
  readonly label: string;
  readonly labelVi?: string;
  readonly labelZh?: string;
  readonly hotkey?: string;
  readonly icon: string;
  readonly surface: "panel" | "full_screen";
}

function localizedRailLabel(item: RailLauncherItem, locale: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(item.label);
  if (locale === "vi" && item.labelVi !== undefined) return item.labelVi;
  if (locale === "zh_CN" && item.labelZh !== undefined) return item.labelZh;
  return item.label;
}

/** Exact v1 `01_map.png` 15 primary buttons in canonical cluster order & hotkeys. */
export const PRIMARY_RAIL_ITEMS: readonly RailLauncherItem[] = [
  { kind: "character", label: "Character", labelVi: "Nhân vật", labelZh: "人物", hotkey: "C", icon: "/assets/icons/ui/win_character.png", surface: "panel" },
  { kind: "inventory", label: "Inventory", labelVi: "Hành trang", labelZh: "行囊", hotkey: "I", icon: "/assets/icons/ui/win_inventory.png", surface: "panel" },
  { kind: "dao_do", label: "Đạo Đồ", labelVi: "Đạo Đồ", labelZh: "道图", hotkey: "D", icon: "/assets/icons/ui/win_dao_do.png", surface: "full_screen" },
  { kind: "abode", label: "Abode", labelVi: "Động phủ", labelZh: "洞府", hotkey: "A", icon: "/assets/icons/ui/win_abode.png", surface: "full_screen" },
  { kind: "places", label: "Places", labelVi: "Địa điểm", labelZh: "地点", hotkey: "P", icon: "/assets/icons/ui/win_places.png", surface: "panel" },
  { kind: "provinces", label: "Province", labelVi: "Châu quận", labelZh: "州郡", hotkey: "V", icon: "/assets/icons/ui/win_provinces.png", surface: "panel" },
  { kind: "economy", label: "Economy", labelVi: "Kinh tế", labelZh: "经济", hotkey: "E", icon: "/assets/icons/trade_goods/class_ore1.png", surface: "panel" },
  { kind: "sect", label: "Sect", labelVi: "Tông môn", labelZh: "宗门", hotkey: "S", icon: "/assets/icons/ui/win_sect.png", surface: "panel" },
  { kind: "relationships", label: "Relationships", labelVi: "Quan hệ", labelZh: "关系", hotkey: "R", icon: "/assets/icons/ui/win_relationships.png", surface: "panel" },
  { kind: "quests", label: "Quests", labelVi: "Nhiệm vụ", labelZh: "任务", hotkey: "J", icon: "/assets/icons/ui/win_quests.png", surface: "panel" },
  { kind: "news", label: "News", labelVi: "Tin tức", labelZh: "消息", hotkey: "N", icon: "/assets/icons/ui/win_news.png", surface: "panel" },
  { kind: "rankings", label: "Rankings", labelVi: "Bảng xếp hạng", labelZh: "排行", hotkey: "K", icon: "/assets/icons/ui/win_rankings.png", surface: "panel" },
  { kind: "world_legends", label: "World Legends", labelVi: "Truyền kỳ", labelZh: "世间传说", hotkey: "L", icon: "/assets/icons/ui/badge_world_legends.png", surface: "panel" },
  { kind: "codex", label: "Codex", labelVi: "Điển tịch", labelZh: "图鉴", hotkey: "X", icon: "/assets/icons/ui/win_codex.png", surface: "panel" },
  { kind: "outliner", label: "Outliner", labelVi: "Sổ ghi nhớ", labelZh: "速览", hotkey: "O", icon: "/assets/ui/ornaments/tooltip_pin_brass.png", surface: "panel" },
];

/** Remaining 11 v2 windows accessible 1-click from the expandable "More..." drawer. */
export const MORE_RAIL_ITEMS: readonly RailLauncherItem[] = [
  { kind: "barter", label: "Barter", labelVi: "Trao đổi", labelZh: "以物易物", icon: "/assets/icons/ui/bubble_market.png", surface: "panel" },
  { kind: "character_finder", label: "Character Finder", labelVi: "Tìm người", labelZh: "寻人", hotkey: "F", icon: "/assets/icons/ui/badge_search_lens.png", surface: "panel" },
  { kind: "market", label: "Market", labelVi: "Chợ", labelZh: "坊市", hotkey: "M", icon: "/assets/icons/ui/medallion_trade_flow.png", surface: "panel" },
  { kind: "wiki", label: "Wiki", labelVi: "Bách khoa", labelZh: "百科", hotkey: "F1", icon: "/assets/icons/ui/win_wiki.png", surface: "panel" },
  { kind: "beasts", label: "Beasts", labelVi: "Linh thú", labelZh: "灵兽", hotkey: "B", icon: "/assets/icons/ui/win_beasts.png", surface: "panel" },
  { kind: "fight", label: "Fight", labelVi: "Đấu pháp", labelZh: "斗法", icon: "/assets/icons/ui/status_combat.png", surface: "full_screen" },
  { kind: "auction", label: "Auction", labelVi: "Đấu giá", labelZh: "拍卖", hotkey: "U", icon: "/assets/icons/ui/medallion_auction_bell.png", surface: "full_screen" },
  { kind: "refining", label: "Refining", labelVi: "Luyện bảo", labelZh: "炼宝", hotkey: "F", icon: "/assets/icons/symbols/sym_alchemy.png", surface: "full_screen" },
  { kind: "talismans", label: "Talismans", labelVi: "Phù lục", labelZh: "符箓", hotkey: "T", icon: "/assets/icons/symbols/sym_talisman.png", surface: "full_screen" },
  { kind: "tribulation", label: "Tribulation", labelVi: "Thiên kiếp", labelZh: "天劫", icon: "/assets/icons/symbols/sym_tribulation.png", surface: "full_screen" },
  { kind: "succession", label: "Succession", labelVi: "Kế thừa", labelZh: "传承", icon: "/assets/icons/ui/tp_than_hon.png", surface: "full_screen" },
];

/** Combined canonical launcher list preserving legacy exports. */
export const SHELL_RAIL_ITEMS: readonly RailLauncherItem[] = [
  ...PRIMARY_RAIL_ITEMS,
  ...MORE_RAIL_ITEMS,
];

const ITEM_BY_KIND: Readonly<Record<string, RailLauncherItem>> = Object.fromEntries(
  SHELL_RAIL_ITEMS.map((item) => [item.kind, item]),
);

const WINDOW_ICON_BY_KIND: Readonly<Record<string, string>> = Object.fromEntries(
  SHELL_RAIL_ITEMS.map((item) => [item.kind, item.icon]),
);

/** Exact v1 detached Observer Z2 9-item order (`map_screen.gd:453-458`, `IC-W20-06`). */
export const OBSERVER_Z2_SHOWN_ORDER: readonly string[] = [
  "character_finder", "sect", "provinces", "rankings", "news",
  "places", "codex", "economy", "world_legends",
];

/** Cluster divider insertion points after index 3 (`abode`) and index 8 (`relationships`). */
const DESKTOP_DIVIDER_AFTER_KINDS: ReadonlySet<string> = new Set(["abode", "relationships"]);

/** Resolves the real painted v1 window emblem icon URL for any window/full-screen kind. */
export function resolveWindowIconUrl(kind: string): string {
  return WINDOW_ICON_BY_KIND[kind] ?? "/assets/icons/ui/win_wiki.png";
}

const WRAP_STYLE: CSSProperties = {
  position: "absolute", top: 90, right: 16, display: "flex", flexDirection: "column",
  alignItems: "flex-end", gap: 3, zIndex: 28, pointerEvents: "auto",
};
const RAIL_COL_STYLE: CSSProperties = { display: "flex", flexDirection: "column", alignItems: "stretch", gap: 3, width: 220 };
const RAIL_GRID_STYLE: CSSProperties = { display: "grid", gridTemplateColumns: "repeat(2, 52px)", gap: 3 };
const MEDALLION_STYLE: CSSProperties = {
  position: "relative", width: 52, height: 38, padding: 0, borderRadius: 5,
  background: "linear-gradient(180deg, var(--ttd-lacquer-elevated), var(--ttd-lacquer-deep))",
  border: "1.5px solid var(--ttd-brass-bright)", boxShadow: "inset 0 0 0 1px var(--ttd-brass-dim), 0 3px 8px var(--ttd-shadow)",
  display: "inline-flex", alignItems: "center", justifyContent: "center", cursor: "pointer",
};
const MEDALLION_ACTIVE_STYLE: CSSProperties = { boxShadow: "0 0 0 2px var(--ttd-gold-tab), 0 0 10px var(--ttd-brass-dim)" };
const DRAWER_STYLE: CSSProperties = {
  position: "absolute", top: 0, right: 232, width: 174, maxHeight: "calc(100vh - 200px)", overflowY: "auto",
  padding: 6, display: "flex", flexDirection: "column", gap: 4, borderRadius: 5,
  backgroundColor: "var(--ttd-lacquer-translucent)", border: "1.5px solid var(--ttd-brass-bright)", boxShadow: "0 10px 24px var(--ttd-shadow)",
};
const DRAWER_BTN_STYLE: CSSProperties = {
  display: "flex", alignItems: "center", gap: 7, width: "100%", padding: "4px 7px", borderRadius: 4,
  backgroundColor: "var(--ttd-lacquer-bg)", border: "1px solid var(--ttd-brass-line)", color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-compact)", textAlign: "left", cursor: "pointer",
};

export const OBSERVER_Z2_HIDDEN_KINDS: ReadonlySet<string> = new Set([
  "character", "inventory", "relationships", "quests", "dao_do", "abode",
  "outliner", "barter", "beasts", "refining", "talismans", "tribulation", "succession",
]);

const DAO_UNSPENT_BADGE_STYLE: CSSProperties = {
  backgroundColor: "var(--ttd-lacquer-elevated)",
  borderColor: "var(--ttd-amber-wood)",
  color: "var(--ttd-gold-tab)",
};

export interface WindowIconRailProps {
  readonly activePanelKind: string | null;
  readonly activeFullKind: string | null;
  readonly topOffsetPx?: number;
  readonly observerMode?: boolean;
  readonly outlinerOpen?: boolean;
  readonly selectedProvId?: number;
  readonly disabled?: boolean;
  readonly viewportWidth?: number;
  readonly viewportHeight?: number;
  readonly newsUnreadCount?: number;
  readonly unspentDaoPoints?: number;
  readonly onToggleOutliner?: () => void;
  readonly onOpen: (kind: string, label: string, surface: "panel" | "full_screen") => void;
}

/** Resolves the exact visible primary rail items for desktop/compact & mortal/observer modes. */
export function resolveVisiblePrimaryRailItems(
  observerMode: boolean,
  isDesktop: boolean,
): readonly RailLauncherItem[] {
  if (observerMode) {
    return OBSERVER_Z2_SHOWN_ORDER
      .map((kind) => ITEM_BY_KIND[kind])
      .filter((item): item is RailLauncherItem => item !== undefined);
  }
  if (isDesktop) {
    return PRIMARY_RAIL_ITEMS.filter((item) => item.kind !== "outliner");
  }
  return PRIMARY_RAIL_ITEMS;
}

/** Right-edge v1 1-column labeled rail (`>= 1500px`) / 2-column compact grid (`< 1500px`). */
export function WindowIconRail({
  activePanelKind,
  activeFullKind,
  topOffsetPx = 88,
  observerMode = false,
  outlinerOpen = false,
  selectedProvId = 0,
  disabled = false,
  viewportWidth: viewportWidthProp,
  viewportHeight: viewportHeightProp,
  newsUnreadCount = 0,
  unspentDaoPoints,
  onToggleOutliner,
  onOpen,
}: WindowIconRailProps) {
  const { closeOverlay, activeOverlays, unspentDaoPoints: sessionUnspentDaoPoints = 0 } = useSimSession();
  const locale = useWindowLocale();
  const effectiveUnspentDao = observerMode ? 0 : Math.max(0, Math.floor(unspentDaoPoints ?? sessionUnspentDaoPoints));
  const daoBadgeLabel = effectiveUnspentDao > 99 ? "99+" : String(effectiveUnspentDao);
  const [moreOpen, setMoreOpen] = useState(false);
  const navRef = useRef<HTMLElement | null>(null);
  const [measuredVw, setMeasuredVw] = useState<number>(() =>
    viewportWidthProp ?? (typeof window !== "undefined" ? window.innerWidth : 1920),
  );
  const [measuredVh, setMeasuredVh] = useState<number>(() =>
    viewportHeightProp ?? (typeof window !== "undefined" ? window.innerHeight : 1080),
  );

  useEffect(() => {
    if (viewportWidthProp !== undefined) setMeasuredVw(viewportWidthProp);
    if (viewportHeightProp !== undefined) setMeasuredVh(viewportHeightProp);
    if (viewportWidthProp !== undefined && viewportHeightProp !== undefined) return undefined;
    if (typeof window === "undefined") return undefined;
    const onResize = (): void => {
      if (viewportWidthProp === undefined) setMeasuredVw(window.innerWidth);
      if (viewportHeightProp === undefined) setMeasuredVh(window.innerHeight);
    };
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, [viewportHeightProp, viewportWidthProp]);

  const isDesktop = shouldUseDesktopLabeledRail(
    measuredVw,
    viewportWidthProp !== undefined && viewportHeightProp === undefined ? undefined : measuredVh,
  );
  const resolvedTopPx = topOffsetPx > 88 ? topOffsetPx + 20 : isDesktop ? 90 : 88;

  // Publish live `--ttd-rail-width` (`IC-W20-06`) & `--ttd-rail-bottom-y` so RightRailStack docks 6px below.
  useLayoutEffect(() => {
    if (typeof document === "undefined") return undefined;
    const rootStyle = document.documentElement.style;
    const nextWidth = isDesktop ? "222px" : "109px";
    if (rootStyle.getPropertyValue("--ttd-rail-width") !== nextWidth) {
      rootStyle.setProperty("--ttd-rail-width", nextWidth);
    }
    const el = navRef.current;
    if (el === null) return undefined;
    const syncBottom = (): void => {
      const rect = el.getBoundingClientRect();
      if (Number.isFinite(rect.bottom) && rect.bottom > 0) {
        const nextBottom = `${Math.ceil(rect.bottom)}px`;
        if (rootStyle.getPropertyValue("--ttd-rail-bottom-y") !== nextBottom) {
          rootStyle.setProperty("--ttd-rail-bottom-y", nextBottom);
        }
      }
    };
    syncBottom();
    if (typeof ResizeObserver === "undefined") return undefined;
    const obs = new ResizeObserver(syncBottom);
    obs.observe(el);
    return () => obs.disconnect();
  }, [isDesktop, observerMode, resolvedTopPx]);

  useEffect(() => {
    if (disabled && moreOpen) {
      setMoreOpen(false);
    }
  }, [disabled, moreOpen]);

  // Close "More..." drawer on Escape or capture-phase outside click (`W21-07-03`).
  useEffect(() => {
    if (!moreOpen || typeof window === "undefined") return undefined;
    const unregister = registerHudPopoverEsc("rail-more", 28, () => setMoreOpen(false));
    const onEsc = (ev: KeyboardEvent): void => {
      if (ev.key !== "Escape" || ev.defaultPrevented) return;
      if (isImeComposingEvent(ev) || isTextInputActive(ev) || isCoveredByHigherSurface()) return;
      if (!isTopHudPopoverEsc("rail-more")) return;
      ev.preventDefault();
      ev.stopPropagation();
      setMoreOpen(false);
    };
    const onOutsidePointerDown = (ev: PointerEvent): void => {
      const target = ev.target;
      if (target instanceof Node && navRef.current?.contains(target)) return;
      setMoreOpen(false);
    };
    window.addEventListener("keydown", onEsc, { capture: true });
    document.addEventListener("pointerdown", onOutsidePointerDown, { capture: true });
    return () => {
      unregister();
      window.removeEventListener("keydown", onEsc, { capture: true });
      document.removeEventListener("pointerdown", onOutsidePointerDown, { capture: true });
    };
  }, [moreOpen]);

  const placesDocked = activeOverlays.some((o) => o.id === "places_panel");
  const placesActive = activePanelKind === "places" || placesDocked;

  const handleClick = (item: RailLauncherItem): void => {
    if (item.kind === "places") {
      if (placesDocked) closeOverlay("places_panel");
      if (activePanelKind === "places") closeActiveWindowPanel();
      else if (!placesDocked && hasWindowNavigationHandler()) {
        navigateToWindow("places", selectedProvId > 0 ? `v${selectedProvId}` : "");
      } else if (!placesDocked) onOpen("places", localizedRailLabel(item, locale), "panel");
      return;
    }
    if (item.kind === "outliner") {
      onToggleOutliner?.();
      return;
    }
    onOpen(item.kind, localizedRailLabel(item, locale), item.surface);
  };

  const visiblePrimary = resolveVisiblePrimaryRailItems(observerMode, isDesktop);
  const shownPrimaryKinds = new Set(visiblePrimary.map((item) => item.kind));
  const visibleMore = observerMode
    ? MORE_RAIL_ITEMS.filter((item) => !OBSERVER_Z2_HIDDEN_KINDS.has(item.kind) && !shownPrimaryKinds.has(item.kind))
    : MORE_RAIL_ITEMS;
  const hasActiveMore = visibleMore.some((item) =>
    item.surface === "full_screen" ? activeFullKind === item.kind : activePanelKind === item.kind,
  );

  const txRail = (en: string, vi: string, zh: string): string =>
    locale === PSEUDO_LOCALE ? pseudoTransform(en) : locale === "vi" ? vi : locale === "zh_CN" ? zh : en;
  const unreadLabel = newsUnreadCount > 9 ? "9+" : String(newsUnreadCount);
  const moreLabel = txRail("More windows", "Thêm cửa sổ", "更多窗口");
  const hotkeyWord = txRail("Hotkey", "Phím tắt", "快捷键");
  const moreTipProps = useTooltipTrigger<HTMLSpanElement>({
    entityKey: "ui:rail:more",
    inlineFallback: buildInlineTooltip(
      "ui:rail:more",
      moreLabel,
      txRail("Open secondary windows and lifecycle screens.", "Mở cửa sổ phụ và màn hình vòng đời.", "打开次要窗口与历程界面。"),
    ),
    disabled,
    placement: "top-left",
  });
  const isItemActive = (item: RailLauncherItem): boolean =>
    item.kind === "places"
      ? placesActive
      : item.kind === "outliner"
        ? outlinerOpen
        : item.surface === "full_screen"
          ? activeFullKind === item.kind
          : activePanelKind === item.kind;
  const itemTip = (item: RailLauncherItem, displayLabel: string, hk: string | undefined) =>
    createTooltipTriggerProps<HTMLSpanElement>({
      entityKey: `ui:rail:${item.kind}`,
      inlineFallback: buildInlineTooltip(`ui:rail:${item.kind}`, displayLabel, hk !== undefined ? `${hotkeyWord}: ${hk}` : displayLabel),
      disabled,
      placement: "top-left",
    });
  const routineMore = visibleMore.filter((i) => !LIFECYCLE_PREVIEW_KINDS.has(i.kind));
  const lifecycleMore = visibleMore.filter((i) => LIFECYCLE_PREVIEW_KINDS.has(i.kind));
  const renderMoreItem = (item: RailLauncherItem) => {
    const isActive = isItemActive(item);
    const displayLabel = localizedRailLabel(item, locale);
    const hk = resolveRailHotkey(item, observerMode);
    return (
      <button
        key={item.kind}
        type="button"
        role="menuitem"
        disabled={disabled}
        style={{
          ...DRAWER_BTN_STYLE,
          ...(isActive
            ? { backgroundColor: "var(--ttd-lacquer-elevated)", borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-gold-tab)" }
            : undefined),
        }}
        onClick={() => { handleClick(item); setMoreOpen(false); }}
        data-testid={`btn-open-window-${item.kind}`}
      >
        <img src={item.icon} alt="" width={18} height={18} style={{ objectFit: "contain", flexShrink: 0 }} />
        <span style={{ flex: 1 }}>{displayLabel}</span>
        {hk !== undefined && <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>{hk}</span>}
      </button>
    );
  };

  return (
    <nav
      ref={navRef}
      style={{ ...WRAP_STYLE, top: resolvedTopPx }}
      aria-label={txRail("Window Launchers", "Thanh cửa sổ", "窗口导航")}
      aria-hidden={disabled ? true : undefined}
      data-testid="shell-window-launchers"
      data-rail-mode={isDesktop ? "desktop-labeled" : "compact-grid"}
    >
      {isDesktop ? (
        <div style={RAIL_COL_STYLE}>
          {visiblePrimary.map((item) => {
            const isActive = isItemActive(item);
            const displayLabel = localizedRailLabel(item, locale);
            const hk = resolveRailHotkey(item, observerMode);
            const fullText = hk !== undefined ? `${displayLabel} (${hk})` : displayLabel;
            const showDivider = !observerMode && DESKTOP_DIVIDER_AFTER_KINDS.has(item.kind);
            return (
              <div key={item.kind} style={{ display: "flex", flexDirection: "column", gap: 3 }}>
                <span style={{ display: "flex", width: "100%" }} {...itemTip(item, displayLabel, hk)}>
                  <button
                    type="button"
                    disabled={disabled}
                    className={`ttd-rail-btn-full ${isActive ? "ttd-rail-btn-active" : ""}`}
                    onClick={() => handleClick(item)}
                    aria-label={displayLabel}
                    aria-pressed={isActive}
                    data-testid={`btn-open-window-${item.kind}`}
                  >
                    <img src={item.icon} alt="" width={24} height={24} style={{ width: 24, height: 24, objectFit: "contain", flexShrink: 0 }} />
                    <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{fullText}</span>
                    {item.kind === "news" && newsUnreadCount > 0 && (
                      <span className="ttd-news-unread-badge" data-testid="news-unread-badge">{unreadLabel}</span>
                    )}
                    {item.kind === "dao_do" && effectiveUnspentDao > 0 && (
                      <span className="ttd-news-unread-badge" style={DAO_UNSPENT_BADGE_STYLE} data-testid="dao-unspent-rail-badge">{daoBadgeLabel}</span>
                    )}
                  </button>
                </span>
                {showDivider && <div className="ttd-rail-cluster-divider" aria-hidden="true" />}
              </div>
            );
          })}
          <span style={{ display: "flex", width: "100%" }} {...moreTipProps}>
            <button
              type="button"
              disabled={disabled}
              className={`ttd-rail-more-micro ${moreOpen || hasActiveMore ? "ttd-rail-btn-active" : ""}`}
              onClick={() => setMoreOpen((prev) => !prev)}
              aria-label={moreLabel}
              aria-expanded={moreOpen}
              data-testid="btn-rail-more"
            >
              <span>{txRail("More…", "Thêm…", "更多…")}</span>
            </button>
          </span>
        </div>
      ) : (
        <div style={RAIL_GRID_STYLE}>
          {visiblePrimary.map((item) => {
            const isActive = isItemActive(item);
            const displayLabel = localizedRailLabel(item, locale);
            const hk = resolveRailHotkey(item, observerMode);
            return (
              <span key={item.kind} style={{ display: "inline-flex" }} {...itemTip(item, displayLabel, hk)}>
                <button
                  type="button"
                  disabled={disabled}
                  className={`ttd-rail-btn ${isActive ? "ttd-rail-btn-active" : ""}`}
                  style={{ ...MEDALLION_STYLE, ...(isActive ? MEDALLION_ACTIVE_STYLE : undefined) }}
                  onClick={() => handleClick(item)}
                  aria-label={displayLabel}
                  aria-pressed={isActive}
                  data-testid={`btn-open-window-${item.kind}`}
                >
                  <img src={item.icon} alt="" width={26} height={26} style={{ width: 26, height: 26, objectFit: "contain", display: "block" }} />
                  {hk !== undefined && <span className="ttd-rail-hotkey" aria-hidden="true">{hk}</span>}
                  {item.kind === "news" && newsUnreadCount > 0 && (
                    <span className="ttd-news-unread-badge" data-testid="news-unread-badge">{unreadLabel}</span>
                  )}
                  {item.kind === "dao_do" && effectiveUnspentDao > 0 && (
                    <span className="ttd-news-unread-badge" style={DAO_UNSPENT_BADGE_STYLE} data-testid="dao-unspent-rail-badge">{daoBadgeLabel}</span>
                  )}
                </button>
              </span>
            );
          })}
          <span style={{ display: "inline-flex" }} {...moreTipProps}>
            <button
              type="button"
              disabled={disabled}
              className={`ttd-rail-btn ${moreOpen || hasActiveMore ? "ttd-rail-btn-active" : ""}`}
              style={{
                ...MEDALLION_STYLE,
                ...(moreOpen || hasActiveMore ? MEDALLION_ACTIVE_STYLE : undefined),
                color: "var(--ttd-gold-tab)", fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-xs)", fontWeight: 700,
              }}
              onClick={() => setMoreOpen((prev) => !prev)}
              aria-label={moreLabel}
              aria-expanded={moreOpen}
              data-testid="btn-rail-more"
            >
              {txRail("More…", "Thêm…", "更多…")}
            </button>
          </span>
        </div>
      )}

      {moreOpen && (
        <div
          style={
            observerMode
              ? { ...DRAWER_STYLE, top: "calc(100% + 6px)", right: 0 }
              : { ...DRAWER_STYLE, top: 0, right: isDesktop ? 232 : 118 }
          }
          role="menu"
          aria-label={txRail("More Windows", "Cửa sổ khác", "更多窗口")}
          data-testid="rail-more-drawer"
        >
          {routineMore.map(renderMoreItem)}
          {lifecycleMore.length > 0 && (
            <>
              <div
                data-testid="rail-more-lifecycle-divider"
                style={{
                  display: "flex", alignItems: "center", gap: 6, margin: "3px 2px 1px",
                  fontSize: "var(--ttd-text-xs)", color: "var(--ttd-brass-bright)", textTransform: "uppercase", letterSpacing: "0.06em",
                }}
              >
                <span style={{ flex: 1, height: 1, backgroundColor: "var(--ttd-rail-divider)" }} aria-hidden="true" />
                <span>{txRail("Lifecycle", "Vòng đời", "历程")}</span>
                <span style={{ flex: 1, height: 1, backgroundColor: "var(--ttd-rail-divider)" }} aria-hidden="true" />
              </div>
              {lifecycleMore.map(renderMoreItem)}
            </>
          )}
        </div>
      )}
    </nav>
  );
}
