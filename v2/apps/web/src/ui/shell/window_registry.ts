/**
 * Zero-collision auto-glob route registry for side panels, full screens, and overlays.
 *
 * Future UI lanes add `src/ui/windows/<kind>/route.tsx` without touching any
 * central router table. Duplicate `kind` or `hotkey` registrations throw eagerly.
 */

import type { ComponentType } from "react";

/** Placement surface owned by the UI shell. */
export type WindowSurface = "panel" | "full_screen" | "overlay";

/** Props injected by the shell into every mounted window route component. */
export interface WindowRouteProps {
  readonly subject: string;
  readonly section: string;
  readonly locked: boolean;
}

/** Metadata declared by each `src/ui/windows/<kind>/route.tsx` module. */
export interface WindowRouteMeta {
  readonly kind: string;
  readonly surface: WindowSurface;
  readonly hotkey?: string;
  readonly titleKey?: string;
  readonly defaultWidthShare?: number;
}

/** Contract exported by each lazily-loaded `src/ui/windows/<kind>/route.tsx` module. */
export interface WindowRouteModule {
  readonly route: WindowRouteMeta;
  readonly default: ComponentType<WindowRouteProps>;
}

/** Lazy loader function produced by Vite `import.meta.glob(..., { eager: false })`. */
export type WindowRouteLoader = () => Promise<WindowRouteModule>;

/** Resolved route definition cached inside the registry. */
export interface LoadedWindowRoute extends WindowRouteMeta {
  readonly modulePath: string;
  readonly component: ComponentType<WindowRouteProps>;
}

const ROUTE_MODULES = import.meta.glob<WindowRouteModule>("../windows/*/route.tsx", {
  eager: false,
});

function normalizeHotkey(hotkey: string): string {
  return hotkey.trim().toLowerCase();
}

function extractFolderKind(modulePath: string): string | null {
  const match = /\/windows\/([^/]+)\/route\.tsx$/.exec(modulePath.replace(/\\/g, "/"));
  return match?.[1] ?? null;
}

/** Registry managing lazy auto-discovered window routes with duplicate detection. */
export interface WindowRegistry {
  listModulePaths(): readonly string[];
  listFolderKinds(): readonly string[];
  loadByPath(modulePath: string): Promise<LoadedWindowRoute>;
  loadByKind(kind: string): Promise<LoadedWindowRoute | null>;
  loadAll(): Promise<ReadonlyMap<string, LoadedWindowRoute>>;
  getLoaded(kind: string): LoadedWindowRoute | null;
}

/** Creates an isolated `WindowRegistry` over the given lazy loader map. */
export function createWindowRegistry(
  loaders: Readonly<Record<string, WindowRouteLoader>>,
): WindowRegistry {
  const paths = Object.keys(loaders).sort();
  const folderToPath = new Map<string, string>();
  const kindToRoute = new Map<string, LoadedWindowRoute>();
  const hotkeyToKind = new Map<string, string>();
  const inflightByPath = new Map<string, Promise<LoadedWindowRoute>>();

  for (const modulePath of paths) {
    const folderKind = extractFolderKind(modulePath);
    if (folderKind === null) {
      continue;
    }
    const existing = folderToPath.get(folderKind);
    if (existing !== undefined && existing !== modulePath) {
      throw new Error(
        `Duplicate window route folder "${folderKind}": "${existing}" and "${modulePath}"`,
      );
    }
    folderToPath.set(folderKind, modulePath);
  }

  function registerResolved(modulePath: string, mod: WindowRouteModule): LoadedWindowRoute {
    const { kind, surface, hotkey, titleKey, defaultWidthShare } = mod.route;
    const prevByKind = kindToRoute.get(kind);
    if (prevByKind !== undefined) {
      if (prevByKind.modulePath === modulePath) {
        return prevByKind;
      }
      throw new Error(
        `Duplicate window route kind "${kind}": "${prevByKind.modulePath}" and "${modulePath}"`,
      );
    }

    if (hotkey !== undefined && hotkey.trim().length > 0) {
      const normalized = normalizeHotkey(hotkey);
      const prevOwner = hotkeyToKind.get(normalized);
      if (prevOwner !== undefined && prevOwner !== kind) {
        throw new Error(
          `Duplicate window route hotkey "${hotkey}": "${prevOwner}" and "${kind}"`,
        );
      }
      hotkeyToKind.set(normalized, kind);
    }

    const loaded: LoadedWindowRoute = {
      kind,
      surface,
      modulePath,
      component: mod.default,
      ...(hotkey !== undefined ? { hotkey } : {}),
      ...(titleKey !== undefined ? { titleKey } : {}),
      ...(defaultWidthShare !== undefined ? { defaultWidthShare } : {}),
    };
    kindToRoute.set(kind, loaded);
    return loaded;
  }

  function loadByPath(modulePath: string): Promise<LoadedWindowRoute> {
    const inflight = inflightByPath.get(modulePath);
    if (inflight !== undefined) {
      return inflight;
    }
    const loader = loaders[modulePath];
    if (loader === undefined) {
      return Promise.reject(new Error(`Unknown window route module: "${modulePath}"`));
    }
    const promise = loader().then(
      (mod) => registerResolved(modulePath, mod),
      (err: unknown) => {
        inflightByPath.delete(modulePath);
        throw err;
      },
    );
    inflightByPath.set(modulePath, promise);
    return promise;
  }

  async function loadByKind(kind: string): Promise<LoadedWindowRoute | null> {
    const cached = kindToRoute.get(kind);
    if (cached !== undefined) {
      return cached;
    }
    const directPath = folderToPath.get(kind);
    if (directPath !== undefined) {
      const loaded = await loadByPath(directPath);
      if (loaded.kind === kind) {
        return loaded;
      }
    }
    await loadAll();
    return kindToRoute.get(kind) ?? null;
  }

  async function loadAll(): Promise<ReadonlyMap<string, LoadedWindowRoute>> {
    await Promise.all(paths.map((modulePath) => loadByPath(modulePath)));
    return new Map(kindToRoute);
  }

  return {
    listModulePaths: () => paths.slice(),
    listFolderKinds: () => Array.from(folderToPath.keys()),
    loadByPath,
    loadByKind,
    loadAll,
    getLoaded: (kind: string) => kindToRoute.get(kind) ?? null,
  };
}

/** Default application window registry backed by Vite auto-glob discovery. */
export const windowRegistry: WindowRegistry = createWindowRegistry(ROUTE_MODULES);
