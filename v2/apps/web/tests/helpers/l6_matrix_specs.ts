export type L6Locale = "en" | "vi" | "zh_CN";
export type L6Surface = "panel" | "full_screen";
export type L6OpenMethod = "launcher" | "hotkey" | "host";

export interface L6RouteSpec {
  readonly kind: string;
  readonly surface: L6Surface;
  readonly openMethod: L6OpenMethod;
  readonly hotkey?: string;
  readonly readyTestId: string;
  readonly title?: string;
}

export interface L6OverlaySpec {
  readonly id: string;
  readonly zLayer: "modal" | "z7";
  readonly payload?: unknown;
}

export interface L6HostHandle {
  openWindow: (kind: string, surface: L6Surface, title?: string) => Promise<void>;
  closeWindow: () => void;
  openOverlay: (id: string, payload?: unknown) => void;
  closeOverlay: (id?: string) => void;
  getState: () => {
    windowKind: string | null;
    fullScreenKind: string | null;
    activeOverlayIds: string[];
  };
  getLocalizedFullScreenTitle: (kind: string, locale: L6Locale) => Promise<string>;
  runNonCombatFxCheck: () => {
    triggered: boolean[];
    recent: number;
    strobeAmplitude: number;
  };
  dispose: () => void;
}

export interface LayoutIssue {
  readonly kind: "overflow" | "clipped" | "tiny_font";
  readonly detail: string;
}

export interface LocaleAuditSummary {
  readonly missingCount: number;
  readonly rawTokens: string[];
  readonly sampleMissing: string[];
}

export const L6_VIEWPORTS = [
  { width: 1920, height: 1080, tag: "1080p" },
  { width: 1280, height: 720, tag: "720p" },
] as const;

export const L6_LOCALES: readonly L6Locale[] = ["en", "vi", "zh_CN"];

/** All 23 routed kinds + `fight` (24 total routes). */
export const L6_ALL_ROUTES: readonly L6RouteSpec[] = [
  { kind: "character", surface: "panel", openMethod: "launcher", readyTestId: "character-name" },
  { kind: "inventory", surface: "panel", openMethod: "launcher", readyTestId: "inventory-total" },
  { kind: "sect", surface: "panel", openMethod: "launcher", readyTestId: "sect-name" },
  { kind: "provinces", surface: "panel", openMethod: "launcher", readyTestId: "province-name" },
  { kind: "rankings", surface: "panel", openMethod: "launcher", readyTestId: "rankings-virtual-list" },
  { kind: "market", surface: "panel", openMethod: "launcher", readyTestId: "market-name" },
  { kind: "quests", surface: "panel", openMethod: "launcher", readyTestId: "quests-active-count" },
  { kind: "news", surface: "panel", openMethod: "launcher", readyTestId: "news-total" },
  { kind: "relationships", surface: "panel", openMethod: "launcher", readyTestId: "ties-pinned-cap" },
  { kind: "wiki", surface: "panel", openMethod: "launcher", readyTestId: "wiki-total" },
  { kind: "dao_do", surface: "full_screen", openMethod: "launcher", readyTestId: "dao-do-screen" },
  { kind: "fight", surface: "full_screen", openMethod: "launcher", readyTestId: "fight-screen" },
  { kind: "abode", surface: "full_screen", openMethod: "hotkey", hotkey: "a", readyTestId: "abode-place-name" },
  { kind: "auction", surface: "full_screen", openMethod: "hotkey", hotkey: "u", readyTestId: "auction-balance" },
  { kind: "refining", surface: "full_screen", openMethod: "hotkey", hotkey: "f", readyTestId: "refining-balance" },
  { kind: "talismans", surface: "full_screen", openMethod: "hotkey", hotkey: "t", readyTestId: "talismans-pattern-count" },
  { kind: "beasts", surface: "panel", openMethod: "hotkey", hotkey: "b", readyTestId: "beasts-count" },
  { kind: "barter", surface: "panel", openMethod: "launcher", readyTestId: "barter-partner-name" },
  { kind: "character_finder", surface: "panel", openMethod: "launcher", readyTestId: "character-finder-virtual-list" },
  { kind: "codex", surface: "panel", openMethod: "hotkey", hotkey: "x", readyTestId: "codex-progress" },
  { kind: "economy", surface: "panel", openMethod: "hotkey", hotkey: "e", readyTestId: "economy-conservation-svg" },
  { kind: "places", surface: "panel", openMethod: "hotkey", hotkey: "p", readyTestId: "places-atlas-body" },
  { kind: "world_legends", surface: "panel", openMethod: "hotkey", hotkey: "l", readyTestId: "legends-eras-svg" },
  { kind: "tribulation", surface: "full_screen", openMethod: "host", readyTestId: "tribulation-boss-name", title: "Heavenly Tribulation" },
  { kind: "succession", surface: "full_screen", openMethod: "host", readyTestId: "btn-succession-succeed", title: "Succession" },
];

/** Auto-registered overlays that render on their own; `places_panel` only forwards to the `places` route above. */
export const L6_ALL_OVERLAYS: readonly L6OverlaySpec[] = [
  { id: "game_menu", zLayer: "modal" },
  { id: "title_new_game", zLayer: "modal" },
  {
    id: "event_modal",
    zLayer: "z7",
    payload: {
      kind: "event",
      event_id: "ev_l6_omen",
      title: "Cloud Gate Omen",
      body_markup: "An elder from [[v1|Thanh Vân]] whispers [i]three paths remain[/i].",
      choices: [{ choice_id: "c1", label: "Listen quietly", hint: "No cost", disabled: false }],
    },
  },
  { id: "material_picker", zLayer: "modal" },
  { id: "god_mode", zLayer: "modal" },
  { id: "observer_journal", zLayer: "modal" },
  { id: "perk_picker", zLayer: "z7" },
  { id: "map_context", zLayer: "modal" },
];
