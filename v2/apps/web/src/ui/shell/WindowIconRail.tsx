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

import { useState, type CSSProperties } from "react";
import { useSimSession } from "../hud/use_world_session.js";

export interface RailLauncherItem {
  readonly kind: string;
  readonly label: string;
  readonly hotkey?: string;
  readonly icon: string;
  readonly surface: "panel" | "full_screen";
}

/** Exact v1 `01_map.png` 15 primary buttons in exact 2-column row order & hotkeys. */
export const PRIMARY_RAIL_ITEMS: readonly RailLauncherItem[] = [
  { kind: "character", label: "Character", hotkey: "C", icon: "/assets/icons/ui/win_character.png", surface: "panel" },
  { kind: "inventory", label: "Inventory", hotkey: "I", icon: "/assets/icons/ui/win_inventory.png", surface: "panel" },
  { kind: "dao_do", label: "Đạo Đồ", hotkey: "D", icon: "/assets/icons/ui/win_dao_do.png", surface: "full_screen" },
  { kind: "abode", label: "Abode", hotkey: "A", icon: "/assets/icons/ui/win_abode.png", surface: "full_screen" },
  { kind: "places", label: "Places", hotkey: "P", icon: "/assets/icons/ui/win_places.png", surface: "panel" },
  { kind: "provinces", label: "Provinces", hotkey: "V", icon: "/assets/icons/ui/win_provinces.png", surface: "panel" },
  { kind: "economy", label: "Economy", hotkey: "E", icon: "/assets/icons/ui/win_economy.png", surface: "panel" },
  { kind: "sect", label: "Sect", hotkey: "S", icon: "/assets/icons/ui/win_sect.png", surface: "panel" },
  { kind: "relationships", label: "Relationships", hotkey: "R", icon: "/assets/icons/ui/win_relationships.png", surface: "panel" },
  { kind: "quests", label: "Quests", hotkey: "J", icon: "/assets/icons/ui/win_quests.png", surface: "panel" },
  { kind: "news", label: "News", hotkey: "N", icon: "/assets/icons/ui/win_news.png", surface: "panel" },
  { kind: "rankings", label: "Rankings", hotkey: "K", icon: "/assets/icons/ui/win_rankings.png", surface: "panel" },
  { kind: "world_legends", label: "World Legends", hotkey: "L", icon: "/assets/icons/ui/badge_world_legends.png", surface: "panel" },
  { kind: "codex", label: "Codex", hotkey: "X", icon: "/assets/icons/ui/win_codex.png", surface: "panel" },
  { kind: "outliner", label: "Outliner", hotkey: "O", icon: "/assets/icons/ui/badge_biography_scroll.png", surface: "panel" },
];

/** Remaining 11 v2 windows accessible 1-click from the expandable "More..." drawer. */
export const MORE_RAIL_ITEMS: readonly RailLauncherItem[] = [
  { kind: "barter", label: "Barter", icon: "/assets/icons/ui/bubble_market.png", surface: "panel" },
  { kind: "character_finder", label: "Finder", icon: "/assets/icons/ui/badge_search_lens.png", surface: "panel" },
  { kind: "market", label: "Market", icon: "/assets/icons/ui/medallion_trade_flow.png", surface: "panel" },
  { kind: "wiki", label: "Wiki", hotkey: "F1", icon: "/assets/icons/ui/win_wiki.png", surface: "panel" },
  { kind: "beasts", label: "Beasts", icon: "/assets/icons/ui/win_beasts.png", surface: "panel" },
  { kind: "fight", label: "Fight", icon: "/assets/icons/ui/status_combat.png", surface: "full_screen" },
  { kind: "auction", label: "Auction", icon: "/assets/icons/ui/medallion_auction_bell.png", surface: "full_screen" },
  { kind: "refining", label: "Refining", icon: "/assets/icons/symbols/sym_alchemy.png", surface: "full_screen" },
  { kind: "talismans", label: "Talismans", icon: "/assets/icons/symbols/sym_talisman.png", surface: "full_screen" },
  { kind: "tribulation", label: "Tribulation", icon: "/assets/icons/symbols/sym_tribulation.png", surface: "full_screen" },
  { kind: "succession", label: "Succession", icon: "/assets/icons/ui/tp_than_hon.png", surface: "full_screen" },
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
  zIndex: 24,
  pointerEvents: "auto",
};

const RAIL_GRID_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "repeat(2, 44px)",
  gap: 5,
};

const MEDALLION_STYLE: CSSProperties = {
  position: "relative",
  width: 44,
  height: 44,
  padding: 0,
  borderRadius: "50%",
  background: "radial-gradient(circle at 50% 35%, var(--ttd-lacquer-elevated), var(--ttd-lacquer-deep))",
  border: "2px solid var(--ttd-brass-bright)",
  boxShadow: "inset 0 0 0 1px var(--ttd-brass-dim), 0 3px 8px var(--ttd-shadow)",
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  cursor: "pointer",
};

const MEDALLION_ACTIVE_STYLE: CSSProperties = {
  boxShadow: "0 0 0 2px var(--ttd-gold-tab), 0 0 10px var(--ttd-brass-dim)",
};

const HOTKEY_BADGE_STYLE: CSSProperties = {
  position: "absolute",
  right: -1,
  bottom: -2,
  minWidth: 15,
  height: 15,
  padding: "0 3px",
  borderRadius: 8,
  backgroundColor: "var(--ttd-lacquer-deep)",
  border: "1px solid var(--ttd-brass-bright)",
  color: "var(--ttd-gold-tab)",
  fontSize: 9,
  fontWeight: 700,
  lineHeight: "13px",
  textAlign: "center",
  pointerEvents: "none",
};

const DRAWER_STYLE: CSSProperties = {
  position: "absolute",
  top: 0,
  right: 102,
  width: 156,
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

export interface WindowIconRailProps {
  readonly activePanelKind: string | null;
  readonly activeFullKind: string | null;
  readonly topOffsetPx?: number;
  readonly onOpen: (kind: string, label: string, surface: "panel" | "full_screen") => void;
}

/** Right-edge 15-button circular gilt medallion rail plus expandable "More..." drawer for remaining windows. */
export function WindowIconRail({
  activePanelKind,
  activeFullKind,
  topOffsetPx = 88,
  onOpen,
}: WindowIconRailProps) {
  const { openOverlay, activeOverlays } = useSimSession();
  const [moreOpen, setMoreOpen] = useState(false);

  const handleClick = (item: RailLauncherItem): void => {
    if (item.kind === "places") {
      openOverlay("places_panel");
      return;
    }
    if (item.kind === "outliner") {
      const toggle = document.querySelector<HTMLButtonElement>('[data-testid="btn-toggle-outliner-bar"]');
      toggle?.click();
      return;
    }
    onOpen(item.kind, item.label, item.surface);
  };

  const placesActive = activeOverlays.some((o) => o.id === "places_panel");
  const hasActiveMore = MORE_RAIL_ITEMS.some((item) =>
    item.surface === "full_screen" ? activeFullKind === item.kind : activePanelKind === item.kind,
  );

  return (
    <nav
      style={{ ...WRAP_STYLE, top: topOffsetPx }}
      aria-label="Window Launchers"
      data-testid="shell-window-launchers"
    >
      <div style={RAIL_GRID_STYLE}>
        {PRIMARY_RAIL_ITEMS.map((item) => {
          const isActive =
            item.kind === "places"
              ? placesActive
              : item.surface === "full_screen"
                ? activeFullKind === item.kind
                : activePanelKind === item.kind;
          const tooltip = item.hotkey !== undefined ? `${item.label} (${item.hotkey})` : item.label;
          return (
            <button
              key={item.kind}
              type="button"
              className={`ttd-rail-btn ${isActive ? "ttd-rail-btn-active" : ""}`}
              style={{ ...MEDALLION_STYLE, ...(isActive ? MEDALLION_ACTIVE_STYLE : undefined) }}
              onClick={() => handleClick(item)}
              title={tooltip}
              aria-label={item.label}
              aria-pressed={isActive}
              data-testid={`btn-open-window-${item.kind}`}
            >
              <img
                src={item.icon}
                alt=""
                width={26}
                height={26}
                style={{ width: 26, height: 26, objectFit: "contain", borderRadius: "50%", display: "block" }}
              />
              {item.hotkey !== undefined && (
                <span style={HOTKEY_BADGE_STYLE} aria-hidden="true">
                  {item.hotkey}
                </span>
              )}
            </button>
          );
        })}

        <button
          type="button"
          className={`ttd-rail-btn ${moreOpen || hasActiveMore ? "ttd-rail-btn-active" : ""}`}
          style={{
            ...MEDALLION_STYLE,
            ...(moreOpen || hasActiveMore ? MEDALLION_ACTIVE_STYLE : undefined),
            color: "var(--ttd-gold-tab)",
            fontFamily: "var(--ttd-font-body)",
            fontSize: 10,
            fontWeight: 700,
          }}
          onClick={() => setMoreOpen((prev) => !prev)}
          title="More windows"
          aria-label="More windows"
          aria-expanded={moreOpen}
          data-testid="btn-rail-more"
        >
          More…
        </button>
      </div>

      {moreOpen && (
        <div style={DRAWER_STYLE} role="menu" aria-label="More Windows" data-testid="rail-more-drawer">
          {MORE_RAIL_ITEMS.map((item) => {
            const isActive =
              item.surface === "full_screen"
                ? activeFullKind === item.kind
                : activePanelKind === item.kind;
            return (
              <button
                key={item.kind}
                type="button"
                role="menuitem"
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
                <span style={{ flex: 1 }}>{item.label}</span>
                {item.hotkey !== undefined && (
                  <span style={{ fontSize: 10, color: "var(--ttd-bone-muted)" }}>{item.hotkey}</span>
                )}
              </button>
            );
          })}
        </div>
      )}
    </nav>
  );
}
