/**
 * Lazy mount point for the `~` Debug Console, the only debug module `App.tsx` imports.
 *
 * In retail builds the condition below folds to `false`, so the dynamic `import()` is
 * dropped and neither the drawer nor its showcase builders are emitted (`RC-068`).
 */

import { Suspense, lazy } from "react";
import { isDebugConsoleEnabled } from "./debug_console_gate.js";

const LazyDebugConsoleDrawer =
  import.meta.env?.DEV === true || import.meta.env?.VITE_ENABLE_DEBUG_CONSOLE === "1"
    ? lazy(() => import("./DebugConsoleDrawer.js").then((m) => ({ default: m.DebugConsoleDrawer })))
    : null;

/** Renders the Debug Console drawer in dev/opted-in builds and nothing in retail builds. */
export function DebugConsoleMount() {
  if (LazyDebugConsoleDrawer === null || !isDebugConsoleEnabled()) return null;
  return (
    <Suspense fallback={null}>
      <LazyDebugConsoleDrawer />
    </Suspense>
  );
}
