/**
 * Right-edge 2-column circular gilt medallion icon rail matching v1 `01_map.png`.
 *
 * Shows v1's exact 15 primary buttons in exact 2-column order (`44x44` circular gilt
 * medallions with exact v1 hotkeys: C, I, D, A, P, V, E, S, R, J, N, K, L, X, O)
 * plus a compact "More..." toggle button in slot 16 revealing the remaining 11 v2 windows
 * in a clean expandable drawer so every window stays 1-click accessible.
 *
 * Zero raw `#hex`, zero `three` imports. Preserves `data-testid="shell-window-launchers"`
 * and `btn-open-window-<kind>`.
 */

import { useEffect, useState, type CSSProperties } from "react";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { useWindowLocale } from "../components/window_runtime.js";
import { useSimSession } from "../hud/use_world_session.js";
import {
  isCoveredByHigherSurface,
  isImeComposingEvent,
  isTextInputActive,
  isTopHudPopoverEsc,
  registerHudPopoverEsc,
} from "../input/input_guards.js";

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

/** Exact v1 `01_map.png` 15 primary buttons in exact 2-column row order & hotkeys. */
export const PRIMARY_RAIL_ITEMS: readonly RailLauncherItem[] = [
  { kind: "character", label: "Character", labelVi: "Nhân vật", labelZh: "人物", hotkey: "C", icon: "/assets/icons/ui/win_character.png", surface: "panel" },
  { kind: "inventory", label: "Inventory", labelVi: "Hành trang", labelZh: "行囊", hotkey: "I", icon: "/assets/icons/ui/win_inventory.png", surface: "panel" },
  { kind: "dao_do", label: "Đạo Đồ", labelVi: "Đạo Đồ", labelZh: "道图", hotkey: "D", icon: "/assets/icons/ui/win_dao_do.png", surface: "full_screen" },
  { kind: "abode", label: "Abode", labelVi: "Động phủ", labelZh: "洞府", hotkey: "A", icon: "/assets/icons/ui/win_abode.png", surface: "full_screen" },
  { kind: "places", label: "Places", labelVi: "Địa điểm", labelZh: "地点", hotkey: "P", icon: "/assets/icons/ui/win_places.png", surface: "panel" },
  { kind: "provinces", label: "Provinces", labelVi: "Châu quận", labelZh: "州郡", hotkey: "V", icon: "/assets/icons/ui/win_provinces.png", surface: "panel" },
  { kind: "economy", label: "Economy", labelVi: "Kinh tế", labelZh: "经济", hotkey: "E", icon: "/assets/icons/ui/win_economy.png", surface: "panel" },
  { kind: "sect", label: "Sect", labelVi: "Tông môn", labelZh: "宗门", hotkey: "S", icon: "/assets/icons/ui/win_sect.png", surface: "panel" },
  { kind: "relationships", label: "Relationships", labelVi: "Quan hệ", labelZh: "关系", hotkey: "R", icon: "/assets/icons/ui/win_relationships.png", surface: "panel" },
  { kind: "quests", label: "Quests", labelVi: "Nhiệm vụ", labelZh: "任务", hotkey: "J", icon: "/assets/icons/ui/win_quests.png", surface: "panel" },
  { kind: "news", label: "News", labelVi: "Tin tức", labelZh: "消息", hotkey: "N", icon: "/assets/icons/ui/win_news.png", surface: "panel" },
  { kind: "rankings", label: "Rankings", labelVi: "Bảng xếp hạng", labelZh: "排行", hotkey: "K", icon: "/assets/icons/ui/win_rankings.png", surface: "panel" },
  { kind: "world_legends", label: "World Legends", labelVi: "Truyền kỳ", labelZh: "世间传说", hotkey: "L", icon: "/assets/icons/ui/badge_world_legends.png", surface: "panel" },
  { kind: "codex", label: "Codex", labelVi: "Điển tịch", labelZh: "图鉴", hotkey: "X", icon: "/assets/icons/ui/win_codex.png", surface: "panel" },
  { kind: "outliner", label: "Outliner", labelVi: "Sổ ghi nhớ", labelZh: "速览", hotkey: "O", icon: "/assets/icons/ui/badge_biography_scroll.png", surface: "panel" },
];

/** Remaining 11 v2 windows accessible 1-click from the expandable "More..." drawer (and hidden proxy buttons). */
export const MORE_RAIL_ITEMS: readonly RailLauncherItem[] = [
  { kind: "barter", label: "Barter", labelVi: "Trao đổi", labelZh: "以物易物", icon: "/assets/icons/ui/bubble_market.png", surface: "panel" },
  { kind: "character_finder", label: "Finder", labelVi: "Tìm người", labelZh: "寻人", icon: "/assets/icons/ui/badge_search_lens.png", surface: "panel" },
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

const WINDOW_ICON_BY_KIND: Readonly<Record<string, string>> = Object.fromEntries(
  SHELL_RAIL_ITEMS.map((item) => [item.kind, item.icon]),
);

/** Resolves the real painted v1 window emblem icon URL for any window/full-screen kind. */
export function resolveWindowIconUrl(kind: string): string {
  return WINDOW_ICON_BY_KIND[kind] ?? "/assets/icons/ui/win_wiki.png";
}

const WRAP_STYLE: CSSProperties = {
  position: "absolute",
  top: 88,
  right: 16,
  display: "flex",
  flexDirection: "column",
  alignItems: "flex-end",
  gap: 6,
  zIndex: 28,
  pointerEvents: "auto",
};

const RAIL_GRID_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "repeat(2, 52px)",
  gap: 5,
};

const MEDALLION_STYLE: CSSProperties = {
  position: "relative",
  width: 52,
  height: 38,
  padding: 0,
  borderRadius: 5,
  background: "linear-gradient(180deg, var(--ttd-lacquer-elevated), var(--ttd-lacquer-deep))",
  border: "1.5px solid var(--ttd-brass-bright)",
  boxShadow: "inset 0 0 0 1px var(--ttd-brass-dim), 0 3px 8px var(--ttd-shadow)",
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  cursor: "pointer",
};

const MEDALLION_ACTIVE_STYLE: CSSProperties = {
  boxShadow: "0 0 0 2px var(--ttd-gold-tab), 0 0 10px var(--ttd-brass-dim)",
};

const DRAWER_STYLE: CSSProperties = {
  position: "absolute",
  top: 0,
  right: 118,
  width: 164,
  maxHeight: "calc(100vh - 200px)",
  overflowY: "auto",
  padding: 6,
  display: "flex",
  flexDirection: "column",
  gap: 4,
  borderRadius: 5,
  backgroundColor: "var(--ttd-lacquer-translucent)",
  border: "1.5px solid var(--ttd-brass-bright)",
  boxShadow: "0 10px 24px var(--ttd-shadow)",
};

const DRAWER_BTN_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  gap: 7,
  width: "100%",
  padding: "4px 7px",
  borderRadius: 4,
  backgroundColor: "var(--ttd-lacquer-bg)",
  border: "1px solid var(--ttd-brass-line)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-compact)",
  textAlign: "left",
  cursor: "pointer",
};

export const OBSERVER_Z2_HIDDEN_KINDS: ReadonlySet<string> = new Set([
  "character",
  "inventory",
  "relationships",
  "quests",
  "dao_do",
  "abode",
  "barter",
  "beasts",
  "refining",
  "talismans",
  "tribulation",
  "succession",
]);

export interface WindowIconRailProps {
  readonly activePanelKind: string | null;
  readonly activeFullKind: string | null;
  readonly topOffsetPx?: number;
  readonly observerMode?: boolean;
  readonly outlinerOpen?: boolean;
  readonly selectedProvId?: number;
  readonly disabled?: boolean;
  readonly onToggleOutliner?: () => void;
  readonly onOpen: (kind: string, label: string, surface: "panel" | "full_screen") => void;
}

/** Right-edge 15-button circular gilt medallion rail plus expandable "More..." drawer for remaining windows. */
export function WindowIconRail({
  activePanelKind,
  activeFullKind,
  topOffsetPx = 88,
  observerMode = false,
  outlinerOpen = false,
  selectedProvId = 0,
  disabled = false,
  onToggleOutliner,
  onOpen,
}: WindowIconRailProps) {
  const { openOverlay, closeOverlay, activeOverlays } = useSimSession();
  const locale = useWindowLocale();
  const [moreOpen, setMoreOpen] = useState(false);

  // Auto-close "More..." drawer when disabled (e.g. a hotkey opened a full screen) (`RC508-P3-04`).
  useEffect(() => {
    if (disabled && moreOpen) {
      setMoreOpen(false);
    }
  }, [disabled, moreOpen]);

  // Close "More..." drawer on Escape in capture phase before `useShellHotkeys` when uncovered & topmost (`RC8A-P1-02`, `RC15-8A-P1-08`).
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
    window.addEventListener("keydown", onEsc, { capture: true });
    return () => {
      unregister();
      window.removeEventListener("keydown", onEsc, { capture: true });
    };
  }, [moreOpen]);

  const placesActive = activeOverlays.some((o) => o.id === "places_panel");

  const handleClick = (item: RailLauncherItem): void => {
    if (item.kind === "places") {
      if (placesActive) closeOverlay("places_panel");
      else openOverlay("places_panel", selectedProvId > 0 ? `v${selectedProvId}` : "");
      return;
    }
    if (item.kind === "outliner") {
      onToggleOutliner?.();
      return;
    }
    onOpen(item.kind, localizedRailLabel(item, locale), item.surface);
  };

  const visiblePrimary = observerMode
    ? PRIMARY_RAIL_ITEMS.filter((item) => !OBSERVER_Z2_HIDDEN_KINDS.has(item.kind))
    : PRIMARY_RAIL_ITEMS;
  const visibleMore = observerMode
    ? MORE_RAIL_ITEMS.filter((item) => !OBSERVER_Z2_HIDDEN_KINDS.has(item.kind))
    : MORE_RAIL_ITEMS;
  const hasActiveMore = visibleMore.some((item) =>
    item.surface === "full_screen" ? activeFullKind === item.kind : activePanelKind === item.kind,
  );

  const txRail = (en: string, vi: string, zh: string): string =>
    locale === PSEUDO_LOCALE ? pseudoTransform(en) : locale === "vi" ? vi : locale === "zh_CN" ? zh : en;

  return (
    <nav
      style={{ ...WRAP_STYLE, top: topOffsetPx }}
      aria-label={txRail("Window Launchers", "Thanh cửa sổ", "窗口导航")}
      aria-hidden={disabled ? true : undefined}
      data-testid="shell-window-launchers"
    >
      <div style={RAIL_GRID_STYLE}>
        {visiblePrimary.map((item) => {
          const isActive =
            item.kind === "places"
              ? placesActive
              : item.kind === "outliner"
                ? outlinerOpen
                : item.surface === "full_screen"
                  ? activeFullKind === item.kind
                  : activePanelKind === item.kind;
          const displayLabel = localizedRailLabel(item, locale);
          const tooltip = item.hotkey !== undefined ? `${displayLabel} (${item.hotkey})` : displayLabel;
          return (
            <button
              key={item.kind}
              type="button"
              disabled={disabled}
              className={`ttd-rail-btn ${isActive ? "ttd-rail-btn-active" : ""}`}
              style={{ ...MEDALLION_STYLE, ...(isActive ? MEDALLION_ACTIVE_STYLE : undefined) }}
              onClick={() => handleClick(item)}
              title={tooltip}
              aria-label={displayLabel}
              aria-pressed={isActive}
              data-testid={`btn-open-window-${item.kind}`}
            >
              <img
                src={item.icon}
                alt=""
                width={26}
                height={26}
                style={{ width: 26, height: 26, objectFit: "contain", display: "block" }}
              />
              {item.hotkey !== undefined && (
                <span className="ttd-rail-hotkey" aria-hidden="true">
                  {item.hotkey}
                </span>
              )}
            </button>
          );
        })}

        <button
          type="button"
          disabled={disabled}
          className={`ttd-rail-btn ${moreOpen || hasActiveMore ? "ttd-rail-btn-active" : ""}`}
          style={{
            ...MEDALLION_STYLE,
            ...(moreOpen || hasActiveMore ? MEDALLION_ACTIVE_STYLE : undefined),
            color: "var(--ttd-gold-tab)",
            fontFamily: "var(--ttd-font-body)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 700,
          }}
          onClick={() => setMoreOpen((prev) => !prev)}
          title={txRail("More windows", "Thêm cửa sổ", "更多窗口")}
          aria-label={txRail("More windows", "Thêm cửa sổ", "更多窗口")}
          aria-expanded={moreOpen}
          data-testid="btn-rail-more"
        >
          {txRail("More…", "Thêm…", "更多…")}
        </button>
      </div>

      {moreOpen && (
        <div
          style={DRAWER_STYLE}
          role="menu"
          aria-label={txRail("More Windows", "Cửa sổ khác", "更多窗口")}
          data-testid="rail-more-drawer"
        >
          {visibleMore.map((item) => {
            const isActive =
              item.surface === "full_screen"
                ? activeFullKind === item.kind
                : activePanelKind === item.kind;
            const displayLabel = localizedRailLabel(item, locale);
            return (
              <button
                key={item.kind}
                type="button"
                role="menuitem"
                disabled={disabled}
                style={{
                  ...DRAWER_BTN_STYLE,
                  ...(isActive
                    ? {
                        backgroundColor: "var(--ttd-lacquer-elevated)",
                        borderColor: "var(--ttd-brass-bright)",
                        color: "var(--ttd-gold-tab)",
                      }
                    : undefined),
                }}
                onClick={() => {
                  handleClick(item);
                  setMoreOpen(false);
                }}
                data-testid={`btn-open-window-${item.kind}`}
              >
                <img src={item.icon} alt="" width={18} height={18} style={{ objectFit: "contain", flexShrink: 0 }} />
                <span style={{ flex: 1 }}>{displayLabel}</span>
                {item.hotkey !== undefined && (
                  <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>{item.hotkey}</span>
                )}
              </button>
            );
          })}
        </div>
      )}
    </nav>
  );
}
