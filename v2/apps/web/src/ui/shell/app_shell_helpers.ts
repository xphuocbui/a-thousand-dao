/**
 * Pure helper utilities extracted from `App.tsx` so `App.tsx` stays well under 600 LOC.
 */

import { warnBackgroundFailure } from "../components/mutation_feedback.js";
import type {
  CodexStateView,
  FrontendBlock,
  OutlinerEntry,
  OutlinerPinDto,
  ProvinceRow,
} from "@ttd/bridge-types";

/** Strict ASCII regex matching Electron Desktop Steam IPC `ACHIEVEMENT_ID_RE` (`IC-W16-M1-09`). */
export const ACHIEVEMENT_ID_RE = /^[A-Za-z0-9_.-]{1,64}$/;

/** Extracts canonical unlocked Steam achievement IDs from `CodexStateView` (`IC-W16-M1-09`). */
export function extractUnlockedAchievementIds(
  codex: Pick<CodexStateView, "achievement_rows" | "achievements">,
): string[] {
  if (Array.isArray(codex.achievement_rows) && codex.achievement_rows.length > 0) {
    return codex.achievement_rows
      .filter((row) => row.unlocked && ACHIEVEMENT_ID_RE.test(row.id))
      .map((row) => row.id);
  }
  return codex.achievements.filter((id) => ACHIEVEMENT_ID_RE.test(id));
}

/** Maximum pinned entries allowed in the Outliner rail (`ui_contract.json`). */
export const OUTLINER_PINS_MAX = 12;

/** Returns the default focus tile when `player_tile` is null in Observer Mode (`RC08-P3-03`). */
export function resolveRegionFocusTile(
  playerTile: readonly [number, number] | null | undefined,
  outlinerItems: readonly OutlinerEntry[] | undefined,
  selectedProvId: number,
  parseProvId: (raw: string) => number,
): readonly [number, number] | null {
  if (playerTile !== null && playerTile !== undefined) return playerTile;
  if (selectedProvId > 0) {
    const found = outlinerItems?.find((it) => parseProvId(it.pin_id) === selectedProvId);
    if (found !== undefined && found.tile !== null) return found.tile;
  }
  return null;
}

/** Builds a minimal structured outliner pin descriptor for a province/place/sect pin ID (`RC8A-P3-12`). */
export function buildStructuredPin(pinId: string): OutlinerPinDto {
  const clean = pinId.trim();
  const lower = clean.toLowerCase();
  const kind = lower.startsWith("s")
    ? "sect"
    : lower.startsWith("l")
      ? "place"
      : lower.startsWith("p")
        ? "person"
        : "province";
  return {
    id: clean,
    kind,
  };
}

/** Dispatches basic keyboard focus/confirm/cancel actions from a Steam Input snapshot (`RC8A-P3-25`). */
export function dispatchSteamInputEdges(
  digital: ReadonlyArray<{ readonly name: string; readonly pressed: boolean; readonly active: boolean }>,
  prevPressed: Set<string>,
): void {
  const nextPressed = new Set<string>();
  for (const btn of digital) {
    if (btn.active && btn.pressed) {
      nextPressed.add(btn.name);
      if (!prevPressed.has(btn.name) && typeof document !== "undefined" && typeof window !== "undefined") {
        const norm = btn.name.toLowerCase();
        if (norm === "confirm" || norm === "accept" || norm === "a") {
          const active = document.activeElement;
          if (active instanceof HTMLElement) {
            active.click();
          }
        } else if (norm === "cancel" || norm === "back" || norm === "b") {
          window.dispatchEvent(new KeyboardEvent("keydown", { key: "Escape", bubbles: true, cancelable: true }));
        }
      }
    }
  }
  prevPressed.clear();
  for (const name of nextPressed) {
    prevPressed.add(name);
  }
}

/** Toggles a pin ID in both `outliner_pins` and `outliner_pins_structured` synchronously. */
export function toggleFrontendPin(
  frontend: FrontendBlock,
  pinId: string,
): { readonly next: FrontendBlock; readonly added: boolean; readonly capped: boolean } {
  const existing = frontend.outliner_pins;
  const removing = existing.includes(pinId);
  if (removing) {
    return {
      next: {
        ...frontend,
        outliner_pins: existing.filter((id) => id !== pinId),
        outliner_pins_structured: frontend.outliner_pins_structured.filter((p) => p.id !== pinId),
      },
      added: false,
      capped: false,
    };
  }
  if (existing.length >= OUTLINER_PINS_MAX) {
    return { next: frontend, added: false, capped: true };
  }
  const hasStruct = frontend.outliner_pins_structured.some((p) => p.id === pinId);
  return {
    next: {
      ...frontend,
      outliner_pins: [...existing, pinId],
      outliner_pins_structured: hasStruct
        ? frontend.outliner_pins_structured
        : [...frontend.outliner_pins_structured, buildStructuredPin(pinId)],
    },
    added: true,
    capped: false,
  };
}

/** Reads OS `prefers-reduced-motion: reduce` synchronously for initial React state (`RC15-8A-P3-01`). */
export function readOsReducedMotion(): boolean {
  if (typeof window === "undefined" || typeof window.matchMedia !== "function") {
    return false;
  }
  return window.matchMedia("(prefers-reduced-motion: reduce)").matches;
}

/** Subscribes to OS `prefers-reduced-motion: reduce` changes cleanly (`RC8A-P3-01`). */
export function subscribeOsReducedMotion(onChange: (reduced: boolean) => void): () => void {
  if (typeof window === "undefined" || typeof window.matchMedia !== "function") {
    return () => undefined;
  }
  const mq = window.matchMedia("(prefers-reduced-motion: reduce)");
  onChange(mq.matches);
  const listener = (ev: MediaQueryListEvent): void => onChange(ev.matches);
  if (typeof mq.addEventListener === "function") {
    mq.addEventListener("change", listener);
    return () => mq.removeEventListener("change", listener);
  }
  return () => undefined;
}

/** Observes `[data-testid="map-bottom-bar"]` height and forwards safe margin (`IC-W14-M4-INT-01`). */
export function observeMapBottomBarMargin(onMarginPx: (marginPx: number) => void): () => void {
  if (typeof document === "undefined" || typeof ResizeObserver === "undefined") {
    return () => undefined;
  }
  const el = document.querySelector<HTMLElement>('[data-testid="map-bottom-bar"]');
  if (el === null) {
    return () => undefined;
  }
  const emit = (): void => {
    const h = el.getBoundingClientRect().height;
    if (Number.isFinite(h) && h > 0) {
      const marginPx = Math.ceil(h) + 12;
      document.documentElement.style.setProperty("--ttd-map-bottom-safe", `${marginPx}px`);
      onMarginPx(marginPx);
    }
  };
  emit();
  const obs = new ResizeObserver(emit);
  obs.observe(el);
  return () => obs.disconnect();
}

/** Runs Desktop Steam overlay pause, achievement forwarding, and controller input polling (`RC8A-P3-25`). */
export function startDesktopSteamRuntime(opts: {
  readonly onOverlayActive: () => void;
  readonly getAchievements: () => Promise<readonly string[]>;
}): () => void {
  const desktop = typeof window !== "undefined" ? window.ttdDesktop : undefined;
  if (desktop === undefined) {
    return () => undefined;
  }
  let stopped = false;
  const unlockedSent = new Set<string>();
  const unlockInFlight = new Set<string>();
  const prevPressed = new Set<string>();

  const pollFast = (): void => {
    if (stopped) return;
    if (typeof desktop.isOverlayActive === "function") {
      void desktop.isOverlayActive().then((active) => {
        if (!stopped && active) opts.onOverlayActive();
      }).catch(() => undefined);
    }
    if (typeof desktop.pollSteamInput === "function") {
      void desktop.pollSteamInput().then((snap) => {
        if (!stopped && snap.active && snap.controllerCount > 0) {
          dispatchSteamInputEdges(snap.digital, prevPressed);
        }
      }).catch(() => undefined);
    }
  };

  const syncAchievements = (): void => {
    if (stopped || typeof desktop.unlockAchievement !== "function") return;
    void opts.getAchievements().then((ids) => {
      if (stopped) return;
      for (const id of ids) {
        if (!ACHIEVEMENT_ID_RE.test(id) || unlockedSent.has(id) || unlockInFlight.has(id)) {
          continue;
        }
        unlockInFlight.add(id);
        void desktop
          .unlockAchievement(id)
          .then((ok) => {
            if (ok === true) {
              unlockedSent.add(id);
            }
          })
          .catch((err: unknown) => warnBackgroundFailure("unlock_achievement", err))
          .finally(() => {
            unlockInFlight.delete(id);
          });
      }
    }).catch(() => undefined);
  };

  const fastTimer = window.setInterval(pollFast, 250);
  const achTimer = window.setInterval(syncAchievements, 5000);
  syncAchievements();
  return () => {
    stopped = true;
    window.clearInterval(fastTimer);
    window.clearInterval(achTimer);
  };
}

/** Looks up the label for a province row matching `id`, if loaded. */
export function findProvinceName(
  rows: readonly ProvinceRow[] | undefined,
  pinId: string,
): string | undefined {
  return rows?.find((r) => r.id === pinId)?.name;
}

/** Dispatches a lightweight toast notification on `window` (`RC15-8A-P2-02`). */
export function emitShellToast(title: string, kind: "notice" | "warning" = "notice"): void {
  if (typeof window !== "undefined") {
    window.dispatchEvent(new CustomEvent("ttd:toast", { detail: { kind, title } }));
  }
}

/** Executes F5 quicksave with rollback & localized toast feedback (`RC16-8A-P2-01`, `RC16-8A-P2-03`). */
export function runQuickSaveFlow(opts: {
  readonly saveSlot: () => Promise<boolean>;
  readonly okLabel: string;
  readonly failLabel: string;
}): void {
  void opts
    .saveSlot()
    .then((ok) => emitShellToast(ok ? opts.okLabel : opts.failLabel, ok ? "notice" : "warning"))
    .catch(() => emitShellToast(opts.failLabel, "warning"));
}

/**
 * Executes F9 quickload from OPFS/Desktop storage without dead `load_from_slot` fallback (`RC16-8A-P2-03`).
 * Refuses with a toast while the live playthrough is One Life (v1 `ui.menu.one_life_save_rules`, `RC-069`);
 * the mode is read from the host per press, and a failed read refuses too so Ironman never fails open.
 * Resolves once the load has finished or been refused; never rejects.
 */
export function runQuickLoadFlow(opts: {
  readonly readPlaythroughMode: () => Promise<string>;
  readonly readSlot: () => Promise<string | null>;
  readonly loadBytes: (b64: string) => Promise<boolean>;
  readonly okLabel: string;
  readonly oneLifeLabel: string;
  readonly emptyLabel: string;
  readonly failLabel: string;
}): Promise<void> {
  return opts
    .readPlaythroughMode()
    .then(async (mode) => {
      if (mode === "one_life") {
        emitShellToast(opts.oneLifeLabel, "warning");
        return;
      }
      const b64 = await opts.readSlot();
      if (b64 === null) {
        emitShellToast(opts.emptyLabel, "warning");
        return;
      }
      const ok = await opts.loadBytes(b64);
      emitShellToast(ok ? opts.okLabel : opts.failLabel, ok ? "notice" : "warning");
    })
    .catch(() => emitShellToast(opts.failLabel, "warning"));
}

/** Runs `task` unless a previous run through the same `inFlight` ref has not settled yet. */
export function runExclusive(inFlight: { current: boolean }, task: () => Promise<void>): void {
  if (inFlight.current) return;
  inFlight.current = true;
  void task().finally(() => { inFlight.current = false; });
}
