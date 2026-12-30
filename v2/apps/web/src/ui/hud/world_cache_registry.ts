/**
 * Clearers of module-level caches owned by lazily loaded screens. The screen registers its own cache, so
 * `world_reset_helpers.ts` (main chunk) never imports the screen; this file must stay free of imports.
 */

const cacheClearers = new Set<() => void>();

/** Registers a clearer for every world reset. Call it once at module level: there is no way to unregister. */
export function registerWorldModuleCacheClearer(clearer: () => void): void {
  cacheClearers.add(clearer);
}

/** Runs every registered clearer. */
export function clearRegisteredWorldCaches(): void {
  for (const clear of cacheClearers) clear();
}
