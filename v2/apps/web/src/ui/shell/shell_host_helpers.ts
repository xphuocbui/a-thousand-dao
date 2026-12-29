/**
 * Extracted helper definitions & route loader hook for `ShellWindowHosts.tsx`.
 * Keeps `ShellWindowHosts.tsx` compact and provides the single canonical hotkey map,
 * host frame/layout kind sets (`IC-W20-04`), and localized static window titles.
 */

import { useEffect, useState, type CSSProperties, type ComponentType } from "react";
import type { TravelerScope } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform, type L10nStore } from "../../l10n/index.js";
import type { UiLang } from "../components/panel_styles.js";
import { windowRegistry, type WindowRouteProps } from "./window_registry.js";

const RAW_TOKEN_RE = /\{[A-Za-z_][A-Za-z0-9_]*\}/;

/** Side-panel kinds that render their own custom outer frame instead of `frame_window` + parchment padding (`IC-W20-04`). */
export const CUSTOM_FRAME_KINDS: ReadonlySet<string> = new Set(["world_legends"]);

/** Side-panel kinds whose body uses `display: flex; flex-direction: column; overflow: hidden` so internal split panes avoid double-scroll (`IC-W20-04`). */
export const FLEX_FILL_KINDS: ReadonlySet<string> = new Set([
  "wiki",
  "quests",
  "news",
  "codex",
  "rankings",
  "character_finder",
  "sect",
  "inventory",
  "beasts",
  "market",
  "barter",
  "places",
]);

/** Full-screen kinds that own their own top bar / full viewport and omit `FullScreenTopBar` (`IC-W20-03`). */
export const NO_FULLSCREEN_HEADER_KINDS: ReadonlySet<string> = new Set([
  "dao_do",
  "fight",
]);

/** `WindowHost` side-drawer geometry (`top` and `width` are overridden per render). */
export const DRAWER_STYLE: CSSProperties = {
  position: "absolute",
  top: "var(--ttd-window-top, 84px)",
  left: 18,
  bottom: 134,
  width: 580,
  display: "flex",
  flexDirection: "column",
  overflow: "visible",
  zIndex: "var(--ttd-z-drawer, 40)",
};

/** `FullScreenHost` surface geometry. */
export const FULLSCREEN_STYLE: CSSProperties = {
  position: "absolute",
  inset: 0,
  zIndex: "var(--ttd-z-fullscreen, 45)",
  display: "flex",
  flexDirection: "column",
  backgroundColor: "var(--ttd-lacquer-deep)",
  pointerEvents: "auto",
};

/** Drawer body for `FLEX_FILL_KINDS`, whose panes scroll themselves. */
export const FLEX_BODY_STYLE: CSSProperties = {
  flex: 1,
  minHeight: 0,
  display: "flex",
  flexDirection: "column",
  overflow: "hidden",
  padding: 10,
};

/** Default scrolling drawer body. */
export const SCROLL_BODY_STYLE: CSSProperties = {
  flex: 1,
  minHeight: 0,
  overflowY: "auto",
  padding: 10,
};

interface FullScreenTitleSpec {
  readonly l10nKey?: string;
  readonly en: string;
  readonly vi: string;
  readonly zh_CN: string;
}

export const FULL_SCREEN_TITLES: Readonly<Record<string, FullScreenTitleSpec>> = {
  abode: { en: "Cave Abode", vi: "Động Phủ", zh_CN: "洞府" },
  auction: {
    l10nKey: "ui.auction.auction_house",
    en: "Grand Auction House",
    vi: "Đấu Giá Hành",
    zh_CN: "拍卖行",
  },
  barter: { en: "Barter", vi: "Trao Đổi", zh_CN: "以物易物" },
  beasts: {
    en: "Companions — Spirit Beasts & Spirit Insects",
    vi: "Đồng Hành — Linh Thú & Linh Trùng",
    zh_CN: "灵兽与灵虫",
  },
  character: { en: "Character", vi: "Nhân Vật", zh_CN: "人物" },
  character_finder: { en: "Character Finder", vi: "Tìm Nhân Vật", zh_CN: "寻人" },
  codex: { en: "Codex: Recipes", vi: "Điển Tịch: Đan Phương", zh_CN: "图鉴：丹方" },
  dao_do: { l10nKey: "ui.dao_do.ao_o", en: "Đạo Đồ", vi: "Đạo Đồ", zh_CN: "道图" },
  economy: {
    en: "World Economy · Trade Goods",
    vi: "Kinh Tế Thế Giới · Hàng Hóa",
    zh_CN: "世界经济 · 商贸",
  },
  fight: { en: "Fight Arena", vi: "Đấu Pháp Trường", zh_CN: "斗法场" },
  inventory: { en: "Inventory", vi: "Hành Trang", zh_CN: "行囊" },
  market: { en: "Market", vi: "Phường Thị", zh_CN: "坊市" },
  news: { en: "News & Chronicles", vi: "Tin Tức & Biên Niên", zh_CN: "消息与编年" },
  places: { en: "Places", vi: "Địa Điểm", zh_CN: "地点" },
  provinces: { en: "Provinces", vi: "Châu Quận", zh_CN: "州郡" },
  quests: { en: "Quests", vi: "Nhiệm Vụ", zh_CN: "任务" },
  rankings: { en: "Rankings", vi: "Bảng Xếp Hạng", zh_CN: "排行" },
  refining: {
    en: "Artifact Refining Workbench (Khí Đạo)",
    vi: "Lò Luyện Bảo (Khí Đạo)",
    zh_CN: "炼宝工坊（器道）",
  },
  relationships: { en: "Relationships", vi: "Quan Hệ", zh_CN: "关系" },
  sect: { en: "Sect", vi: "Tông Môn", zh_CN: "宗门" },
  succession: { en: "Succession", vi: "Luân Hồi Kế Thừa", zh_CN: "轮回传承" },
  talismans: {
    en: "Talisman Desk (Phù Đạo Workbench)",
    vi: "Án Vẽ Phù (Phù Đạo)",
    zh_CN: "画符案台（符道）",
  },
  tribulation: {
    l10nKey: "ui.dyn.heavenly_tribulation",
    en: "Heavenly Tribulation",
    vi: "Thiên Kiếp",
    zh_CN: "天劫",
  },
  wiki: { en: "Wiki", vi: "Bách Khoa", zh_CN: "百科" },
  world_legends: { en: "World Legends", vi: "Truyền Kỳ", zh_CN: "世间传说" },
};

/** Resolves a localized display title for a window or full-screen route kind (never raw snake_case). */
export function resolveFullScreenTitle(
  kind: string,
  locale: UiLang,
  l10n?: L10nStore,
): string {
  const spec = FULL_SCREEN_TITLES[kind];
  if (spec === undefined) {
    return kind
      .split(/[._-]+/)
      .filter((part) => part.length > 0)
      .map((part) => part.charAt(0).toUpperCase() + part.slice(1))
      .join(" ");
  }
  if (spec.l10nKey !== undefined && l10n !== undefined) {
    const exact = l10n.tExact(spec.l10nKey);
    if (exact !== null && !exact.startsWith("[MISSING:") && !RAW_TOKEN_RE.test(exact)) {
      return exact;
    }
    if (locale === PSEUDO_LOCALE) {
      const out = l10n.t(spec.l10nKey);
      if (out.length > 0 && !out.startsWith("[MISSING:") && !RAW_TOKEN_RE.test(out)) {
        return out;
      }
    }
  }
  if (locale === "vi") return spec.vi;
  if (locale === "zh_CN") return spec.zh_CN;
  return locale === PSEUDO_LOCALE ? pseudoTransform(spec.en) : spec.en;
}

/**
 * Canonical single-letter hotkeys aligned 1-to-1 with `WindowIconRail`'s 15 v1 rail buttons
 * (`C, I, D/T, A, P, V, E, S, R, J, N, K, L, X, O`) plus non-conflicting secondary windows
 * (`U, F, Y, B, M`). `P` (`places`) and `O` (`outliner`) are intercepted in
 * `shell_nav_effects`: `P` opens at the selected province and toggles, `O` is no window route.
 */
export const SHELL_WINDOW_HOTKEYS: Readonly<
  Record<string, { readonly kind: string; readonly label: string }>
> = {
  c: { kind: "character", label: "Character" },
  i: { kind: "inventory", label: "Inventory" },
  d: { kind: "dao_do", label: "Đạo Đồ" },
  t: { kind: "talismans", label: "Talismans" },
  a: { kind: "abode", label: "Abode" },
  v: { kind: "provinces", label: "Provinces" },
  e: { kind: "economy", label: "Economy" },
  s: { kind: "sect", label: "Sect" },
  r: { kind: "relationships", label: "Relationships" },
  j: { kind: "quests", label: "Quests" },
  n: { kind: "news", label: "News" },
  k: { kind: "rankings", label: "Rankings" },
  l: { kind: "world_legends", label: "World Legends" },
  x: { kind: "codex", label: "Codex" },
  u: { kind: "auction", label: "Auction" },
  f: { kind: "refining", label: "Refining" },
  b: { kind: "beasts", label: "Beasts" },
  m: { kind: "market", label: "Market" },
};

/** Single canonical display hotkey per window kind (derived from `SHELL_WINDOW_HOTKEYS`). */
export const CANONICAL_HOTKEY_BY_KIND: Readonly<Record<string, string>> = (() => {
  const map: Record<string, string> = { places: "P", outliner: "O", wiki: "F1" };
  for (const [key, entry] of Object.entries(SHELL_WINDOW_HOTKEYS)) {
    if (map[entry.kind] === undefined) {
      map[entry.kind] = key.toUpperCase();
    }
  }
  return map;
})();

export function getCanonicalWindowHotkey(kind: string): string | undefined {
  return CANONICAL_HOTKEY_BY_KIND[kind];
}

/** Observer Mode auto-advance speeds (mortal play is strictly discrete seasonal turns). */
export type ObserverSpeed = "1x" | "4x" | "10x";

export const SPEED_INTERVAL_MS: Readonly<Record<ObserverSpeed, number>> = {
  "1x": 1200,
  "4x": 300,
  "10x": 16,
};

export const TRAVELER_ORDER: readonly TravelerScope[] = [
  "off",
  "watched",
  "arc_leads",
  "elites",
  "all",
];

/** Lazily resolves and caches one `windowRegistry` route component by `kind`. */
export function useLoadedRouteComponent(kind: string | null): {
  readonly Component: ComponentType<WindowRouteProps> | null;
  readonly loading: boolean;
  readonly error: string | null;
} {
  const [state, setState] = useState<{
    readonly kind: string | null;
    readonly Component: ComponentType<WindowRouteProps> | null;
    readonly loading: boolean;
    readonly error: string | null;
  }>({ kind: null, Component: null, loading: false, error: null });

  useEffect(() => {
    if (kind === null) {
      setState({ kind: null, Component: null, loading: false, error: null });
      return undefined;
    }
    const cached = windowRegistry.getLoaded(kind);
    if (cached !== null) {
      setState({ kind, Component: cached.component, loading: false, error: null });
      return undefined;
    }
    let cancelled = false;
    setState({ kind, Component: null, loading: true, error: null });
    void windowRegistry.loadByKind(kind).then(
      (loaded) => {
        if (cancelled) return;
        if (loaded === null) {
          setState({
            kind,
            Component: null,
            loading: false,
            error: `No route registered for "${kind}".`,
          });
        } else {
          setState({ kind, Component: loaded.component, loading: false, error: null });
        }
      },
      (err: unknown) => {
        if (cancelled) return;
        setState({
          kind,
          Component: null,
          loading: false,
          error: err instanceof Error ? err.message : String(err),
        });
      },
    );
    return () => {
      cancelled = true;
    };
  }, [kind]);

  return {
    Component: state.kind === kind ? state.Component : null,
    loading: state.kind === kind ? state.loading : kind !== null,
    error: state.kind === kind ? state.error : null,
  };
}
