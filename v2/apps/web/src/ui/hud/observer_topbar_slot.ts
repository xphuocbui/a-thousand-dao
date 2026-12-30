/**
 * Docks the Observer clock inside the top bar (`T-079`): finds `#ttd-topbar-observer-slot`, drops to icon-only
 * when the slot is too narrow, and gives left windows back the row the free-floating bar used to need.
 */

import { useEffect, useLayoutEffect, useState, useRef, type RefObject } from "react";

export const TOPBAR_OBSERVER_SLOT_ID = "ttd-topbar-observer-slot";

function findObserverSlot(): HTMLElement | null {
  return document.querySelector<HTMLElement>(`#${TOPBAR_OBSERVER_SLOT_ID}`);
}

export function useTopbarObserverSlot(enabled: boolean): HTMLElement | null {
  const [slotEl, setSlotEl] = useState<HTMLElement | null>(() =>
    enabled && typeof document !== "undefined" ? findObserverSlot() : null,
  );
  useEffect(() => {
    if (!enabled) {
      setSlotEl(null);
      return undefined;
    }
    const findSlot = (): void => setSlotEl(findObserverSlot());
    findSlot();
    const obs = new MutationObserver(findSlot);
    obs.observe(document.body, { childList: true, subtree: true });
    return () => obs.disconnect();
  }, [enabled]);

  const docked = slotEl !== null;
  useLayoutEffect(() => {
    if (!docked) return undefined;
    // A flag, not an inline `--ttd-window-top`: the shell, drawers and Places each redeclare that property on
    // themselves in Observer mode, so only a stylesheet rule (`hud_chrome.css`) reaches them.
    const { dataset } = document.documentElement;
    dataset["observerClockDocked"] = "true";
    return () => { delete dataset["observerClockDocked"]; };
  }, [docked]);
  return slotEl;
}

export interface ToolbarFit {
  readonly key: string;
  readonly fullWidth: number;
}

/** Next compact state; `null` keeps the current one. A changed `key` first expands the bar to measure it again. */
export function decideToolbarCompact(
  compact: boolean,
  measured: ToolbarFit | null,
  key: string,
  slotWidth: number,
): boolean | null {
  if (measured === null || measured.key !== key) return compact ? false : null;
  const tooNarrow = measured.fullWidth > slotWidth;
  return tooNarrow === compact ? null : tooNarrow;
}

/** Icon-only state for the docked toolbar, settled before paint so labels never flash. */
export function useCompactToFit(
  slotEl: HTMLElement | null,
  barRef: RefObject<HTMLElement | null>,
  contentKey: string,
): boolean {
  const [compact, setCompact] = useState(false);
  const [slotWidth, setSlotWidth] = useState(0);
  const measuredRef = useRef<ToolbarFit | null>(null);

  useLayoutEffect(() => {
    if (slotEl === null) return undefined;
    const read = (): void => setSlotWidth(slotEl.clientWidth);
    read();
    const obs = new ResizeObserver(read);
    obs.observe(slotEl);
    return () => obs.disconnect();
  }, [slotEl]);

  useLayoutEffect(() => {
    const bar = barRef.current;
    if (slotEl === null || bar === null || slotWidth === 0) return;
    if (!compact) measuredRef.current = { key: contentKey, fullWidth: bar.scrollWidth };
    const next = decideToolbarCompact(compact, measuredRef.current, contentKey, slotWidth);
    if (next !== null) setCompact(next);
  }, [barRef, compact, contentKey, slotEl, slotWidth]);

  return slotEl !== null && compact;
}
