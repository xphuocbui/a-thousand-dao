/**
 * Eager auto-glob overlay registry for Wave 4 modal/Z7 overlays.
 *
 * Lanes 4C and 4D add `src/ui/overlays/<Component>.tsx` exporting either:
 * - `export const overlay: OverlayMeta = { id, zLayer, hotkey? }` + `export default Component`, or
 * - a default React component (id inferred from canonical filename mapping).
 */

import type { ComponentType } from "react";

/** Stacking layer honored by `EscRouter` (`modal_open` vs `z7_open` vs `places_open` vs non-blocking `panel`). */
export type OverlayZLayer = "modal" | "z7" | "places" | "panel";

/** Props injected by `ShellWindowHosts` into every mounted overlay component. */
export interface OverlayProps {
  readonly subject: string;
  readonly payload: unknown;
  readonly onClose: () => void;
}

/** Optional metadata exported by `src/ui/overlays/*.tsx`. */
export interface OverlayMeta {
  readonly id: string;
  readonly zLayer: OverlayZLayer;
  readonly hotkey?: string;
}

/** Module contract discovered via `import.meta.glob("../overlays/*.tsx", { eager: true })`. */
export interface OverlayModule {
  readonly overlay?: OverlayMeta;
  readonly default?: ComponentType<OverlayProps>;
}

/** Registered overlay definition cached in the singleton registry. */
export interface RegisteredOverlay {
  readonly id: string;
  readonly zLayer: OverlayZLayer;
  readonly hotkey?: string;
  readonly modulePath: string;
  readonly component: ComponentType<OverlayProps>;
}

/** Canonical mapping from expected overlay filenames to shell overlay IDs. */
const FILENAME_TO_OVERLAY_ID: Readonly<Record<string, { readonly id: string; readonly zLayer: OverlayZLayer }>> = {
  GameMenuOverlay: { id: "game_menu", zLayer: "modal" },
  TitleNewGameModal: { id: "title_new_game", zLayer: "modal" },
  EventDialogueModal: { id: "event_modal", zLayer: "z7" },
  CompanionMaterialPicker: { id: "material_picker", zLayer: "modal" },
  GodModeDrawer: { id: "god_mode", zLayer: "panel" },
  ObserverJournalOverlay: { id: "observer_journal", zLayer: "modal" },
  PerkPickerOverlay: { id: "perk_picker", zLayer: "z7" },
  PlacesPanelOverlay: { id: "places_panel", zLayer: "places" },
  MapContextMenu: { id: "map_context", zLayer: "modal" },
};

/** Non-modal/non-blocking overlays that do not block map input, Observer auto-advance, or shell hotkeys (`W22-WEB-P1-01`). */
export const NON_BLOCKING_OVERLAY_IDS: ReadonlySet<string> = new Set([
  "god_mode",
  "places_panel",
  "map_context",
]);

/** Returns true when an overlay ID represents a blocking modal/Z7 surface (`W22-WEB-P1-01`). */
export function isBlockingOverlayId(id: string): boolean {
  return !NON_BLOCKING_OVERLAY_IDS.has(id);
}

/** Returns true when `activeIds` includes at least one blocking overlay (`W22-WEB-P1-01`). */
export function hasBlockingOverlay(activeIds: readonly string[]): boolean {
  return activeIds.some(isBlockingOverlayId);
}

/** Filters `activeIds` down to blocking overlay IDs for modal/Z7 layer checks (`W22-WEB-P1-01`). */
export function filterBlockingOverlayIds(activeIds: readonly string[]): string[] {
  return activeIds.filter(isBlockingOverlayId);
}

const OVERLAY_MODULES = import.meta.glob<OverlayModule>("../overlays/*.tsx", {
  eager: true,
});

function extractStem(modulePath: string): string {
  const normalized = modulePath.replace(/\\/g, "/");
  const file = normalized.split("/").pop() ?? normalized;
  return file.endsWith(".tsx") ? file.slice(0, -4) : file;
}

function toSnakeCase(stem: string): string {
  return stem
    .replace(/([a-z0-9])([A-Z])/g, "$1_$2")
    .toLowerCase();
}

/** Registry exposing eager auto-discovered overlay entries and hotkey lookup. */
export interface OverlayRegistry {
  get(id: string): RegisteredOverlay | null;
  list(): readonly RegisteredOverlay[];
  findByHotkey(hotkey: string): RegisteredOverlay | null;
  hasOpenLayer(activeIds: readonly string[], layer: OverlayZLayer): boolean;
}

/** Creates an isolated `OverlayRegistry` from an eager Vite glob map. */
export function createOverlayRegistry(
  modules: Readonly<Record<string, OverlayModule>>,
): OverlayRegistry {
  const byId = new Map<string, RegisteredOverlay>();
  const byHotkey = new Map<string, RegisteredOverlay>();

  for (const modulePath of Object.keys(modules).sort()) {
    const mod = modules[modulePath];
    if (mod === undefined || typeof mod.default !== "function") {
      continue;
    }
    const stem = extractStem(modulePath);
    const mapped = FILENAME_TO_OVERLAY_ID[stem];
    const id = mod.overlay?.id ?? mapped?.id ?? toSnakeCase(stem);
    const zLayer = mod.overlay?.zLayer ?? mapped?.zLayer ?? "modal";
    const hotkey = mod.overlay?.hotkey;

    if (byId.has(id)) {
      const prev = byId.get(id);
      throw new Error(
        `Duplicate overlay id "${id}": "${prev?.modulePath ?? "?"}" and "${modulePath}"`,
      );
    }

    const entry: RegisteredOverlay = {
      id,
      zLayer,
      modulePath,
      component: mod.default,
      ...(hotkey !== undefined && hotkey.trim().length > 0 ? { hotkey: hotkey.trim().toLowerCase() } : {}),
    };
    byId.set(id, entry);

    if (entry.hotkey !== undefined) {
      const prevHk = byHotkey.get(entry.hotkey);
      if (prevHk !== undefined) {
        throw new Error(
          `Duplicate overlay hotkey "${entry.hotkey}": "${prevHk.id}" and "${entry.id}"`,
        );
      }
      byHotkey.set(entry.hotkey, entry);
    }
  }

  return {
    get: (id: string) => byId.get(id) ?? null,
    list: () => Array.from(byId.values()),
    findByHotkey: (hotkey: string) => byHotkey.get(hotkey.trim().toLowerCase()) ?? null,
    hasOpenLayer: (activeIds: readonly string[], layer: OverlayZLayer) =>
      activeIds.some((id) => byId.get(id)?.zLayer === layer),
  };
}

/** Singleton application overlay registry auto-discovering `src/ui/overlays/*.tsx`. */
export const overlayRegistry: OverlayRegistry = createOverlayRegistry(OVERLAY_MODULES);
