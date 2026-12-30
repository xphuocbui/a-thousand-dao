/**
 * Typed shell event bus (`T-084`) coordinating decoupled shell signals
 * (`ttd:set-map-lens`, `ttd:border-scrubber-changed`) with full bidirectional
 * backward compatibility for untouched windows that still dispatch or listen
 * directly on `window` via `CustomEvent`.
 *
 * Strictly zero untyped casts, pure LF.
 */

export const SET_MAP_LENS_EVENT = "ttd:set-map-lens" as const;
export const BORDER_SCRUBBER_CHANGED_EVENT = "ttd:border-scrubber-changed" as const;

export interface SetMapLensDetail {
  readonly lens: string;
}

export interface BorderScrubberDetail {
  readonly year: number;
  readonly season: number;
}

export interface ShellEventMap {
  readonly [SET_MAP_LENS_EVENT]: SetMapLensDetail;
  readonly [BORDER_SCRUBBER_CHANGED_EVENT]: BorderScrubberDetail;
}

export type ShellEventName = keyof ShellEventMap;
export type ShellEventHandler<K extends ShellEventName> = (detail: ShellEventMap[K]) => void;

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null;
}

/** Validates an untrusted `CustomEvent.detail` payload before forwarding to typed bus listeners. */
export function parseShellEventDetail<K extends ShellEventName>(
  name: K,
  raw: unknown,
): ShellEventMap[K] | null {
  if (!isRecord(raw)) return null;
  if (name === SET_MAP_LENS_EVENT) {
    const lens = typeof raw.lens === "string" ? raw.lens.trim() : "";
    if (lens.length === 0) return null;
    const out: SetMapLensDetail = { lens };
    return out as ShellEventMap[K];
  }
  const year = typeof raw.year === "number" && Number.isFinite(raw.year) ? Math.trunc(raw.year) : null;
  const season = typeof raw.season === "number" && Number.isFinite(raw.season) ? Math.trunc(raw.season) : null;
  if (year === null || season === null) return null;
  const out: BorderScrubberDetail = { year, season };
  return out as ShellEventMap[K];
}

/**
 * Bidirectional typed shell event bus.
 * - `emit()` notifies all registered bus listeners synchronously AND dispatches a tagged
 *   `CustomEvent` on `window` so legacy `window.addEventListener` consumers still hear it.
 * - `on()` attaches a single bridge listener on `window` so legacy `window.dispatchEvent`
 *   producers also reach typed bus subscribers without double-firing bus-emitted events.
 */
export class ShellEventBus {
  private readonly listeners = new Map<ShellEventName, Set<(detail: unknown) => void>>();
  private readonly windowBridges = new Map<ShellEventName, EventListener>();
  private readonly bridgedEvents = new WeakSet<Event>();

  /** Subscribes a typed handler to `name` and returns an idempotent unsubscribe callback. */
  on<K extends ShellEventName>(name: K, handler: ShellEventHandler<K>): () => void {
    let set = this.listeners.get(name);
    if (set === undefined) {
      set = new Set();
      this.listeners.set(name, set);
    }
    const wrapped = (detail: unknown): void => {
      handler(detail as ShellEventMap[K]);
    };
    set.add(wrapped);
    this.ensureWindowBridge(name);
    return () => {
      const cur = this.listeners.get(name);
      if (cur === undefined) return;
      cur.delete(wrapped);
      if (cur.size === 0) {
        this.listeners.delete(name);
        this.teardownWindowBridge(name);
      }
    };
  }

  /** Emits a typed shell event to bus listeners and bridges it to `window` (`CustomEvent`). */
  emit<K extends ShellEventName>(name: K, detail: ShellEventMap[K]): void {
    const set = this.listeners.get(name);
    if (set !== undefined) {
      for (const fn of Array.from(set)) fn(detail);
    }
    if (typeof window !== "undefined" && typeof CustomEvent !== "undefined") {
      const ce = new CustomEvent(name, { detail });
      this.bridgedEvents.add(ce);
      window.dispatchEvent(ce);
    }
  }

  /** Removes all listeners and window bridges (primarily for unit test isolation). */
  clear(): void {
    for (const name of Array.from(this.windowBridges.keys())) {
      this.teardownWindowBridge(name);
    }
    this.listeners.clear();
  }

  private ensureWindowBridge(name: ShellEventName): void {
    if (typeof window === "undefined" || this.windowBridges.has(name)) return;
    const bridge: EventListener = (ev: Event): void => {
      if (this.bridgedEvents.has(ev)) return;
      const raw = "detail" in ev ? (ev as CustomEvent<unknown>).detail : undefined;
      const parsed = parseShellEventDetail(name, raw);
      if (parsed === null) return;
      const set = this.listeners.get(name);
      if (set !== undefined) {
        for (const fn of Array.from(set)) fn(parsed);
      }
    };
    this.windowBridges.set(name, bridge);
    window.addEventListener(name, bridge);
  }

  private teardownWindowBridge(name: ShellEventName): void {
    const bridge = this.windowBridges.get(name);
    if (bridge !== undefined && typeof window !== "undefined") {
      window.removeEventListener(name, bridge);
    }
    this.windowBridges.delete(name);
  }
}

/** Singleton shell event bus shared by `App.tsx`, News, World Legends, and other shell modules. */
export const shellEventBus = new ShellEventBus();

/** Emits a typed `ttd:set-map-lens` request through `shellEventBus`. */
export function emitSetMapLens(lens: string): void {
  const clean = lens.trim();
  if (clean.length === 0) return;
  shellEventBus.emit(SET_MAP_LENS_EVENT, { lens: clean });
}

/** Subscribes to `ttd:set-map-lens` events via `shellEventBus` (including legacy `window` dispatches). */
export function onSetMapLens(handler: ShellEventHandler<typeof SET_MAP_LENS_EVENT>): () => void {
  return shellEventBus.on(SET_MAP_LENS_EVENT, handler);
}

/** Emits a typed `ttd:border-scrubber-changed` event through `shellEventBus`. */
export function emitBorderScrubberChanged(year: number, season: number): void {
  shellEventBus.emit(BORDER_SCRUBBER_CHANGED_EVENT, { year: Math.trunc(year), season: Math.trunc(season) });
}

/** Subscribes to `ttd:border-scrubber-changed` events via `shellEventBus` (including legacy `window` dispatches). */
export function onBorderScrubberChanged(
  handler: ShellEventHandler<typeof BORDER_SCRUBBER_CHANGED_EVENT>,
): () => void {
  return shellEventBus.on(BORDER_SCRUBBER_CHANGED_EVENT, handler);
}

/** Convenience shell binder for `App.tsx` keeping shell event subscriptions concise (`<= 595` LOC). */
export function bindShellMapEvents(handlers: {
  readonly onLens: (lens: string) => void;
  readonly onBorderScrub: (year: number, season: number) => void;
}): () => void {
  const offLens = onSetMapLens(({ lens }) => handlers.onLens(lens));
  const offScrub = onBorderScrubberChanged(({ year, season }) => handlers.onBorderScrub(year, season));
  return () => {
    offLens();
    offScrub();
  };
}
