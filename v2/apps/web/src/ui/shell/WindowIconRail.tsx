/**
 * Right-edge 2-column vertical gilt icon rail matching v1 `01_map.png`.
 *
 * Every tile displays a real painted v1 icon from `/assets/icons/ui/` framed in
 * dark lacquered rosewood + antique brass with a tiny gold corner hotkey badge.
 * Preserves `data-testid="shell-window-launchers"` and `btn-open-window-<kind>`.
 */

import type { CSSProperties } from "react";

export interface RailLauncherItem {
  readonly kind: string;
  readonly label: string;
  readonly hotkey?: string;
  readonly icon: string;
  readonly surface: "panel" | "full_screen";
}

/** Canonical 2-column icon rail matching v1's exact layout order and real painted icons. */
export const SHELL_RAIL_ITEMS: readonly RailLauncherItem[] = [
  { kind: "character", label: "Character", hotkey: "C", icon: "/assets/icons/ui/win_character.png", surface: "panel" },
  { kind: "inventory", label: "Inventory", hotkey: "I", icon: "/assets/icons/ui/win_inventory.png", surface: "panel" },
  { kind: "dao_do", label: "Dao Do", hotkey: "T", icon: "/assets/icons/ui/win_dao_do.png", surface: "full_screen" },
  { kind: "abode", label: "Abode", hotkey: "A", icon: "/assets/icons/ui/win_abode.png", surface: "full_screen" },
  { kind: "provinces", label: "Provinces", hotkey: "P", icon: "/assets/icons/ui/win_provinces.png", surface: "panel" },
  { kind: "barter", label: "Barter", hotkey: "V", icon: "/assets/icons/ui/bubble_market.png", surface: "panel" },
  { kind: "economy", label: "Economy", hotkey: "E", icon: "/assets/icons/ui/win_economy.png", surface: "panel" },
  { kind: "sect", label: "Sect", hotkey: "S", icon: "/assets/icons/ui/win_sect.png", surface: "panel" },
  { kind: "rankings", label: "Rankings", hotkey: "R", icon: "/assets/icons/ui/win_rankings.png", surface: "panel" },
  { kind: "quests", label: "Quests", hotkey: "J", icon: "/assets/icons/ui/win_quests.png", surface: "panel" },
  { kind: "news", label: "News", hotkey: "N", icon: "/assets/icons/ui/win_news.png", surface: "panel" },
  { kind: "character_finder", label: "Finder", hotkey: "K", icon: "/assets/icons/ui/badge_search_lens.png", surface: "panel" },
  { kind: "relationships", label: "Ties", hotkey: "L", icon: "/assets/icons/ui/win_relationships.png", surface: "panel" },
  { kind: "codex", label: "Codex", hotkey: "X", icon: "/assets/icons/ui/win_codex.png", surface: "panel" },
  { kind: "market", label: "Market", hotkey: "M", icon: "/assets/icons/ui/medallion_trade_flow.png", surface: "panel" },
  { kind: "wiki", label: "Wiki", hotkey: "F1", icon: "/assets/icons/ui/win_wiki.png", surface: "panel" },
  { kind: "beasts", label: "Beasts", hotkey: "B", icon: "/assets/icons/ui/win_beasts.png", surface: "panel" },
  { kind: "fight", label: "Fight", icon: "/assets/icons/ui/status_combat.png", surface: "full_screen" },
];

const WINDOW_ICON_BY_KIND: Readonly<Record<string, string>> = {
  character: "/assets/icons/ui/win_character.png",
  inventory: "/assets/icons/ui/win_inventory.png",
  relationships: "/assets/icons/ui/win_relationships.png",
  sect: "/assets/icons/ui/win_sect.png",
  provinces: "/assets/icons/ui/win_provinces.png",
  economy: "/assets/icons/ui/win_economy.png",
  barter: "/assets/icons/ui/bubble_market.png",
  market: "/assets/icons/ui/bubble_market.png",
  quests: "/assets/icons/ui/win_quests.png",
  rankings: "/assets/icons/ui/win_rankings.png",
  news: "/assets/icons/ui/win_news.png",
  dao_do: "/assets/icons/ui/win_dao_do.png",
  abode: "/assets/icons/ui/win_abode.png",
  codex: "/assets/icons/ui/win_codex.png",
  beasts: "/assets/icons/ui/win_beasts.png",
  wiki: "/assets/icons/ui/win_wiki.png",
  character_finder: "/assets/icons/ui/badge_search_lens.png",
  world_legends: "/assets/icons/ui/badge_world_legends.png",
  auction: "/assets/icons/ui/medallion_auction_bell.png",
  refining: "/assets/icons/symbols/sym_alchemy.png",
  talismans: "/assets/icons/symbols/sym_talisman.png",
  tribulation: "/assets/icons/symbols/sym_tribulation.png",
  succession: "/assets/icons/ui/tp_than_hon.png",
  fight: "/assets/icons/ui/status_combat.png",
};

/** Resolves the real painted v1 window emblem icon URL for any window/full-screen kind. */
export function resolveWindowIconUrl(kind: string): string {
  return WINDOW_ICON_BY_KIND[kind] ?? "/assets/icons/ui/win_wiki.png";
}

const RAIL_STYLE: CSSProperties = {
  position: "absolute",
  top: 62,
  right: 10,
  display: "grid",
  gridTemplateColumns: "repeat(2, 40px)",
  gap: 5,
  padding: 0,
  background: "transparent",
  border: "none",
  boxShadow: "none",
  zIndex: 24,
  pointerEvents: "auto",
};

export interface WindowIconRailProps {
  readonly activePanelKind: string | null;
  readonly activeFullKind: string | null;
  readonly topOffsetPx?: number;
  readonly onOpen: (kind: string, label: string, surface: "panel" | "full_screen") => void;
}

/** Vertical 2-column brass-framed icon rail docked along the right edge of the map. */
export function WindowIconRail({
  activePanelKind,
  activeFullKind,
  topOffsetPx = 62,
  onOpen,
}: WindowIconRailProps) {
  return (
    <nav
      style={{ ...RAIL_STYLE, top: topOffsetPx }}
      aria-label="Window Launchers"
      data-testid="shell-window-launchers"
    >
      {SHELL_RAIL_ITEMS.map((item) => {
        const isActive =
          item.surface === "full_screen"
            ? activeFullKind === item.kind
            : activePanelKind === item.kind;
        const tooltip =
          item.hotkey !== undefined ? `${item.label} (${item.hotkey})` : item.label;
        return (
          <button
            key={item.kind}
            type="button"
            className={`ttd-rail-btn ${isActive ? "ttd-rail-btn-active" : ""}`}
            onClick={() => onOpen(item.kind, item.label, item.surface)}
            title={tooltip}
            aria-label={item.label}
            aria-pressed={isActive}
            data-testid={`btn-open-window-${item.kind}`}
          >
            <img
              src={item.icon}
              alt=""
              width={32}
              height={32}
              style={{
                width: 32,
                height: 32,
                objectFit: "contain",
                display: "block",
              }}
            />
            {item.hotkey !== undefined && (
              <span className="ttd-rail-hotkey" aria-hidden="true">
                {item.hotkey}
              </span>
            )}
          </button>
        );
      })}
    </nav>
  );
}
