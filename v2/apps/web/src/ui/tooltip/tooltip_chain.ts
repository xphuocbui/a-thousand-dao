/**
 * Pure zero-DOM TypeScript port of `src/ui/tooltip/tooltip_chain.gd` (ADR-0005).
 *
 * Manages one nested tooltip chain: root (level 0, opened from a source) and
 * children (each opened from a highlighted `[[key|shown]]` word of the level below).
 * Driven deterministically via `advance(dt, hit)` so unit tests step simulated time.
 */

export const TOOLTIP_EPS = 1e-6;
export const MOUSE_BUTTON_LEFT = 0;
export const MOUSE_BUTTON_MIDDLE = 1;

export interface TooltipConfig {
  readonly tooltip_delay?: number;
  readonly tooltip_lock_delay?: number;
  readonly tooltip_close_grace?: number;
  readonly tooltip_warm_window?: number;
  readonly tooltip_depth_max?: number;
  readonly tooltip_lock?: readonly string[];
}

export const DEFAULT_TOOLTIP_CONFIG: Required<TooltipConfig> = {
  tooltip_delay: 0.3,
  tooltip_lock_delay: 1.0,
  tooltip_close_grace: 0.3,
  tooltip_warm_window: 0.5,
  tooltip_depth_max: 5,
  tooltip_lock: ["timer", "middle", "click"],
};

export interface TooltipLevel<TContent = Record<string, unknown>> {
  readonly key: string;
  readonly source: string;
  content: TContent;
  locked: boolean;
  keyboard: boolean;
  rest: number;
  off: number;
}

export interface TooltipHit<TContent = Record<string, unknown>> {
  /** Topmost open tooltip level under the pointer (`-1` when none). */
  readonly level?: number;
  /** Highlighted word key under the pointer inside `level` (`""` when none). */
  readonly word?: string;
  /** Root source ID under the pointer when over no tooltip (`""` when none). */
  readonly source?: string;
  /** Content payload for `source`. */
  readonly content?: TContent | null;
}

export type PressWordResult = "" | "opened" | "wiki";

function hasContent<TContent>(value: TContent | null | undefined): value is TContent {
  if (value === null || value === undefined) {
    return false;
  }
  if (typeof value === "object" && !Array.isArray(value)) {
    return Object.keys(value).length > 0;
  }
  return true;
}

/**
 * Nested, lockable tooltip state machine with warm-window skipping, grace decay,
 * cascading lock (`0..=i`), depth-5 wiki handoff, and pointer-immune keyboard mode.
 */
export class TooltipChain<TContent = Record<string, unknown>> {
  delay: number = DEFAULT_TOOLTIP_CONFIG.tooltip_delay;
  lockDelay: number = DEFAULT_TOOLTIP_CONFIG.tooltip_lock_delay;
  grace: number = DEFAULT_TOOLTIP_CONFIG.tooltip_close_grace;
  warmWindow: number = DEFAULT_TOOLTIP_CONFIG.tooltip_warm_window;
  depthMax: number = DEFAULT_TOOLTIP_CONFIG.tooltip_depth_max;
  lockTimer: boolean = true;
  lockMiddle: boolean = true;
  lockClick: boolean = true;

  /** Resolves a highlighted word key to tooltip content (`null` when unknown). */
  resolve: (key: string) => TContent | null = () => null;

  /** Active stack of open levels, root first. */
  levels: TooltipLevel<TContent>[] = [];

  /** Monotonic version incremented on structural open, close, lock, or content mutations. */
  version = 0;
  /** Lightweight counter incremented on hover-rest progress ticks (decoupled from `version`, `RC608-P2-12`). */
  progressVersion = 0;

  private candId = "";
  private candT = 0;
  /** Seconds since root closed on its own (`Infinity`: cold; explicit `closeAll()` resets cold). */
  private sinceRootClose = Number.POSITIVE_INFINITY;

  configure(cfg: TooltipConfig): void {
    if (cfg.tooltip_delay !== undefined && Number.isFinite(cfg.tooltip_delay)) {
      this.delay = Math.max(0, cfg.tooltip_delay);
    }
    if (cfg.tooltip_lock_delay !== undefined && Number.isFinite(cfg.tooltip_lock_delay)) {
      this.lockDelay = Math.max(0, cfg.tooltip_lock_delay);
    }
    if (cfg.tooltip_close_grace !== undefined && Number.isFinite(cfg.tooltip_close_grace)) {
      this.grace = Math.max(0, cfg.tooltip_close_grace);
    }
    if (cfg.tooltip_warm_window !== undefined && Number.isFinite(cfg.tooltip_warm_window)) {
      this.warmWindow = Math.max(0, cfg.tooltip_warm_window);
    }
    if (cfg.tooltip_depth_max !== undefined && Number.isFinite(cfg.tooltip_depth_max)) {
      this.depthMax = Math.max(1, Math.trunc(cfg.tooltip_depth_max));
    }
    if (cfg.tooltip_lock !== undefined) {
      this.lockTimer = cfg.tooltip_lock.includes("timer");
      this.lockMiddle = cfg.tooltip_lock.includes("middle");
      this.lockClick = cfg.tooltip_lock.includes("click");
    }
  }

  isOpen(): boolean {
    return this.levels.length > 0;
  }

  isLocked(): boolean {
    return this.levels.length > 0 && (this.levels[0]?.locked ?? false);
  }

  isWikiLevel(level: number): boolean {
    return level + 1 >= this.depthMax;
  }

  isWarm(): boolean {
    if (this.warmWindow <= 0) {
      return false;
    }
    return this.levels.length > 0 || this.sinceRootClose <= this.warmWindow + TOOLTIP_EPS;
  }

  /** Steps the tooltip state machine by `dt` seconds given the current pointer hit. */
  advance(dt: number, hit: TooltipHit<TContent>): void {
    const lvl = hit.level ?? -1;
    const word = hit.word ?? "";
    const source = hit.source ?? "";
    const hadRoot = this.levels.length > 0;

    if (!hadRoot && Number.isFinite(this.sinceRootClose)) {
      this.sinceRootClose += dt;
    }

    // Resting inside a level locks it (and every level below it) after lockDelay.
    for (let i = 0; i < this.levels.length; i += 1) {
      const levelObj = this.levels[i];
      if (levelObj === undefined) {
        continue;
      }
      if (i === lvl) {
        const prevRest = levelObj.rest;
        levelObj.rest += dt;
        if (this.lockTimer && !levelObj.locked && levelObj.rest >= this.lockDelay - TOOLTIP_EPS) {
          this.lock(i);
        } else if (
          this.lockTimer &&
          !levelObj.locked &&
          this.lockDelay > 0 &&
          levelObj.rest > prevRest
        ) {
          this.progressVersion += 1;
        }
      } else if (levelObj.rest > 0) {
        levelObj.rest = 0;
        if (this.lockTimer && !levelObj.locked) {
          this.progressVersion += 1;
        }
      }
    }

    // Unlocked levels close once pointer stays off them, their source, and children for grace.
    for (let i = this.levels.length - 1; i >= 0; i -= 1) {
      const levelObj = this.levels[i];
      if (levelObj === undefined) {
        continue;
      }
      if (levelObj.locked) {
        break;
      }
      const inside = lvl >= i || this.onSourceOf(i, lvl, word, source);
      if (inside) {
        levelObj.off = 0;
      } else {
        levelObj.off += dt;
        if (levelObj.off >= this.grace - TOOLTIP_EPS) {
          this.truncate(i);
        }
      }
    }

    if (hadRoot && this.levels.length === 0) {
      this.sinceRootClose = 0;
    }

    // Determine next open candidate if pointer stays put.
    let cid = "";
    let content: TContent | null | undefined = null;
    if (lvl >= 0 && lvl < this.levels.length && word.length > 0) {
      const childOpen = lvl + 1 < this.levels.length && this.levels[lvl + 1]?.source === word;
      const childLocked = lvl + 1 < this.levels.length && (this.levels[lvl + 1]?.locked ?? false);
      if (!this.isWikiLevel(lvl) && !childOpen && !childLocked) {
        cid = `w${lvl}:${word}`;
      }
    } else if (lvl < 0 && source.length > 0 && !this.isLocked()) {
      if (this.levels.length === 0 || this.levels[0]?.source !== source) {
        cid = `s:${source}`;
        content = hit.content;
      }
    }

    if (cid.length === 0) {
      this.candId = "";
      this.candT = 0;
      return;
    }

    if (cid !== this.candId) {
      this.candId = cid;
      this.candT = 0;
    }
    this.candT += dt;
    if (this.candT < this.delayFor(cid) - TOOLTIP_EPS) {
      return;
    }
    this.candId = "";
    this.candT = 0;
    if (cid.startsWith("s:")) {
      if (hasContent(content)) {
        this.levels = [createLevel(source, source, content, false)];
        this.version += 1;
      }
    } else {
      this.openChild(lvl, word, false);
    }
  }

  /**
   * Handles a mouse button press. Returns `true` when consumed (e.g. clicking
   * outside a locked chain closes it without reaching what lies beneath).
   */
  click(button: number, hit: TooltipHit<TContent>, sourceClickable: boolean): boolean {
    const lvl = hit.level ?? -1;
    const source = hit.source ?? "";

    if (lvl >= 0 && lvl < this.levels.length) {
      if (button === MOUSE_BUTTON_MIDDLE && this.lockMiddle) {
        this.lock(lvl);
        return true;
      }
      if (button === MOUSE_BUTTON_LEFT && this.lockClick) {
        this.lock(lvl);
      }
      return false;
    }

    const onRootSource =
      this.levels.length > 0 && source.length > 0 && this.levels[0]?.source === source;
    if (onRootSource) {
      if (button === MOUSE_BUTTON_MIDDLE && this.lockMiddle) {
        this.lock(0);
        return true;
      }
      if (button === MOUSE_BUTTON_LEFT && this.lockClick && !sourceClickable) {
        this.lock(0);
        return false;
      }
    }

    if (this.levels.length === 0) {
      return false;
    }
    const wasLocked = this.isLocked();
    this.closeAll();
    return wasLocked;
  }

  /** Presses a highlighted word inside `level` (click, Enter, or Q). */
  pressWord(level: number, key: string, keyboard: boolean): PressWordResult {
    if (level < 0 || level >= this.levels.length) {
      return "";
    }
    if (this.isWikiLevel(level)) {
      return "wiki";
    }
    if (this.lockClick && !keyboard) {
      this.lock(level);
    }
    return this.openChild(level, key, keyboard) ? "opened" : "";
  }

  /** Opens a new keyboard-held locked chain (Q / F2); pointer rules never close it. */
  openKeyboard(source: string, content: TContent | null | undefined): void {
    if (!hasContent(content)) {
      return;
    }
    const level = createLevel(source, source, content, true);
    level.locked = true;
    this.levels = [level];
    this.candId = "";
    this.candT = 0;
    this.version += 1;
  }

  /** Updates content for an already-open level (when async `TooltipDetail` resolves). */
  updateLevelContent(key: string, content: TContent): boolean {
    let updated = false;
    for (const level of this.levels) {
      if (level.key === key) {
        level.content = content;
        updated = true;
      }
    }
    if (updated) {
      this.version += 1;
    }
    return updated;
  }

  /** Locks level `i` and every level below it (`0..=i`). */
  lock(i: number): void {
    let changed = false;
    const end = Math.min(i + 1, this.levels.length);
    for (let j = 0; j < end; j += 1) {
      const level = this.levels[j];
      if (level !== undefined && !level.locked) {
        level.locked = true;
        changed = true;
      }
    }
    if (changed) {
      this.version += 1;
    }
  }

  /** Closes the topmost level (`Esc` unwinds one level at a time). */
  closeTop(): TooltipLevel<TContent> | null {
    if (this.levels.length === 0) {
      return null;
    }
    const top = this.levels.pop() ?? null;
    this.version += 1;
    return top;
  }

  /** Closes the entire chain explicitly and resets the warm window cold. */
  closeAll(): void {
    if (this.levels.length === 0) {
      return;
    }
    this.levels = [];
    this.candId = "";
    this.candT = 0;
    this.sinceRootClose = Number.POSITIVE_INFINITY;
    this.version += 1;
  }

  /** Closes a chain rooted on a source that disappeared. */
  sourceGone(source: string): void {
    if (this.levels.length > 0 && this.levels[0]?.source === source) {
      this.closeAll();
    }
  }

  private delayFor(cid: string): number {
    if (cid.startsWith("s:") && this.isWarm()) {
      return 0;
    }
    return this.delay;
  }

  private openChild(level: number, key: string, keyboard: boolean): boolean {
    const content = this.resolve(key);
    if (!hasContent(content)) {
      return false;
    }
    this.truncate(level + 1);
    const child = createLevel(key, key, content, keyboard);
    if (keyboard) {
      child.locked = true;
      for (const existing of this.levels) {
        existing.locked = true;
      }
    }
    this.levels.push(child);
    this.version += 1;
    return true;
  }

  private onSourceOf(i: number, lvl: number, word: string, source: string): boolean {
    const target = this.levels[i];
    if (target === undefined) {
      return false;
    }
    if (i === 0) {
      return lvl < 0 && source.length > 0 && source === target.source;
    }
    return lvl === i - 1 && word === target.source;
  }

  private truncate(n: number): void {
    if (this.levels.length > n) {
      this.levels.length = n;
      this.version += 1;
    }
  }
}

function createLevel<TContent>(
  key: string,
  source: string,
  content: TContent,
  keyboard: boolean,
): TooltipLevel<TContent> {
  return {
    key,
    source,
    content,
    locked: false,
    keyboard,
    rest: 0,
    off: 0,
  };
}
