/**
 * Build-time gate for the `~` Debug Console (`RC-068`).
 *
 * The console mutates worlds, so a retail build must have no runtime unlock: no URL
 * parameter, `localStorage` key, or `window` flag can turn it on. Only the build decides.
 */

/**
 * True only in dev builds or builds made with `VITE_ENABLE_DEBUG_CONSOLE=1`.
 *
 * `DebugConsoleMount.tsx` repeats this expression inline because the bundler must fold it
 * next to the dynamic `import()` to drop the drawer chunk from retail output.
 */
export const DEBUG_CONSOLE_BUILD: boolean =
  import.meta.env?.DEV === true || import.meta.env?.VITE_ENABLE_DEBUG_CONSOLE === "1";

/** Whether the console may mount: the build must allow it, then `?debug-console=0` can still hide it. */
export function isDebugConsoleEnabled(opts?: {
  readonly buildEnabled?: boolean;
  readonly search?: string;
}): boolean {
  if (!(opts?.buildEnabled ?? DEBUG_CONSOLE_BUILD)) return false;
  const search = opts?.search ?? (typeof window !== "undefined" ? window.location.search : "");
  const urlVal = new URLSearchParams(search).get("debug-console");
  return urlVal !== "0" && urlVal !== "false";
}
