/** Cancellation-safe access to the portrait manifest, shared by every surface that draws portraits. */

import { useEffect, useState } from "react";
import { getCachedPortraitManifest, loadPortraitManifest, type PortraitManifest } from "./portrait_resolver.js";

export interface PortraitManifestState {
  readonly manifest: PortraitManifest | null;
  /** True once the load finished, including when no manifest could be loaded. */
  readonly settled: boolean;
}

/** Loads the manifest once and reports when the attempt is over. */
export function usePortraitManifestState(): PortraitManifestState {
  const [state, setState] = useState<PortraitManifestState>(() => {
    const manifest = getCachedPortraitManifest();
    return { manifest, settled: manifest !== null };
  });
  useEffect(() => {
    if (state.settled) return undefined;
    let cancelled = false;
    const settle = (manifest: PortraitManifest | null): void => {
      if (!cancelled) setState({ manifest, settled: true });
    };
    loadPortraitManifest().then(settle, () => settle(null));
    return () => { cancelled = true; };
  }, [state.settled]);
  return state;
}

/** Returns the portrait manifest, or null until (or unless) it loads. */
export function usePortraitManifest(): PortraitManifest | null {
  return usePortraitManifestState().manifest;
}
