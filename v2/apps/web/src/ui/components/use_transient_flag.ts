/** Timer hooks that never fire after unmount. */

import { useCallback, useEffect, useRef, useState } from "react";

/** Schedules one callback at a time; scheduling again or unmounting cancels the pending one. */
export function useManagedTimeout(): (callback: () => void, ms: number) => void {
  const timerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const cancel = useCallback((): void => {
    if (timerRef.current !== null) clearTimeout(timerRef.current);
    timerRef.current = null;
  }, []);
  useEffect(() => cancel, [cancel]);
  return useCallback((callback: () => void, ms: number): void => {
    cancel();
    timerRef.current = setTimeout(() => {
      timerRef.current = null;
      callback();
    }, ms);
  }, [cancel]);
}

/** Flag that `raise()` turns on for `ms`; raising it again restarts the period. */
export function useTransientFlag(ms: number): readonly [active: boolean, raise: () => void] {
  const [active, setActive] = useState(false);
  const schedule = useManagedTimeout();
  const raise = useCallback((): void => {
    setActive(true);
    schedule(() => setActive(false), ms);
  }, [ms, schedule]);
  return [active, raise];
}
