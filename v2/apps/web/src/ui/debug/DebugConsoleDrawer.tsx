/**
 * Top-anchored rosewood/brass monospace Debug Console drawer (`~` / `` ` ``).
 *
 * Dev/debug gated cleanly (`isDebugConsoleEnabled`): enabled in dev builds or when
 * opted-in via `?debug-console=1` / `localStorage("ttd_debug_console")="1"` /
 * `window.__TTD_DEBUG_CONSOLE__=true`; disabled in production unless enabled, and
 * always disabled by `?debug-console=0`.
 */

import { useCallback, useEffect, useRef, useState, type KeyboardEvent as ReactKeyboardEvent, type MouseEvent as ReactMouseEvent } from "react";
import { createPortal } from "react-dom";
import { ALL_GAME_SFX_IDS, ALL_UI_CUE_IDS } from "../../audio/index.js";
import { useSimSession } from "../hud/use_world_session.js";
import { executeDebugCommand } from "./debug_console_commands.js";
import {
  loadDebugConsoleBundle,
  loadEventTemplateIds,
  loadItemCatalogIds,
  loadPlaceCatalogEntries,
} from "./debug_console_data.js";
import {
  CommandHistory,
  MAX_LOG_LINES,
  computeAutocomplete,
  type AutocompleteCatalog,
  type ConsoleLogEntry,
  type ConsoleLogLine,
} from "./debug_console_types.js";
import "./debug_console.css";

/** Evaluates whether the Debug Console should be enabled for the current environment. */
export function isDebugConsoleEnabled(opts?: {
  readonly search?: string;
  readonly isDev?: boolean;
  readonly storageFlag?: string | null;
  readonly globalFlag?: boolean;
}): boolean {
  const search = opts?.search ?? (typeof window !== "undefined" ? window.location.search : "");
  const params = new URLSearchParams(search);
  const urlVal = params.get("debug-console");
  if (urlVal === "0" || urlVal === "false") return false;
  if (urlVal === "1" || urlVal === "true") return true;

  if (opts?.globalFlag === true) return true;
  if (
    opts?.globalFlag === undefined &&
    typeof window !== "undefined" &&
    Reflect.get(window, "__TTD_DEBUG_CONSOLE__") === true
  ) {
    return true;
  }

  const storageVal =
    opts?.storageFlag !== undefined
      ? opts.storageFlag
      : (() => {
          try {
            return typeof window !== "undefined" ? window.localStorage.getItem("ttd_debug_console") : null;
          } catch {
            return null;
          }
        })();
  if (storageVal === "1" || storageVal === "true") return true;

  if (opts?.isDev !== undefined) return opts.isDev;
  const metaEnv: unknown = Reflect.get(import.meta, "env");
  return typeof metaEnv === "object" && metaEnv !== null && Reflect.get(metaEnv, "DEV") === true;
}

function isEditableOtherElement(target: EventTarget | null, consoleInput: HTMLInputElement | null): boolean {
  if (!(target instanceof HTMLElement)) return false;
  if (consoleInput !== null && target === consoleInput) return false;
  if (target.isContentEditable) return true;
  const tag = target.tagName;
  return tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT";
}

function isBackquoteKey(ev: KeyboardEvent): boolean {
  if (ev.ctrlKey || ev.altKey || ev.metaKey || ev.isComposing) return false;
  return ev.code === "Backquote" || ev.key === "`" || ev.key === "~";
}

/** Global `~` / `` ` `` Debug Console drawer wired into `App.tsx`. */
export function DebugConsoleDrawer() {
  const { openOverlay, closeOverlay, activeOverlays } = useSimSession();
  const [disabled] = useState<boolean>(() => !isDebugConsoleEnabled());
  const [open, setOpen] = useState(false);
  const [input, setInput] = useState("");
  const [hintsText, setHintsText] = useState("Tip: try `help`, `fight living`, `fight tier3`, `fight tribulation list`, `audio sfx list`");
  const [running, setRunning] = useState(false);
  const [statusPill, setStatusPill] = useState("READY");
  const [lines, setLines] = useState<readonly ConsoleLogLine[]>([
    { id: 1, text: "Ten Thousand Daos v2 Debug Console ready. Type 'help' or press Tab.", kind: "cyan" },
  ]);

  const inputRef = useRef<HTMLInputElement | null>(null);
  const logRef = useRef<HTMLDivElement | null>(null);
  const historyRef = useRef<CommandHistory>(new CommandHistory());
  const nextLineIdRef = useRef(2);
  const catalogRef = useRef<AutocompleteCatalog>({
    sfxCues: ALL_GAME_SFX_IDS,
    uiCues: ALL_UI_CUE_IDS,
  });
  const openRef = useRef(open);
  openRef.current = open;

  const appendLines = useCallback((entries: readonly ConsoleLogEntry[]): void => {
    if (entries.length === 0) return;
    setLines((prev) => {
      const added = entries.map((e) => ({ ...e, id: nextLineIdRef.current++ }));
      const merged = prev.concat(added);
      return merged.length > MAX_LOG_LINES ? merged.slice(merged.length - MAX_LOG_LINES) : merged;
    });
  }, []);

  // Load all autocomplete catalogs lazily the first time the drawer opens.
  useEffect(() => {
    if (!open) return;
    let cancelled = false;
    void Promise.all([
      loadDebugConsoleBundle(),
      loadEventTemplateIds(),
      loadItemCatalogIds(),
      loadPlaceCatalogEntries(),
    ]).then(([bundle, eventIds, itemIds, places]) => {
      if (cancelled) return;
      catalogRef.current = {
        artIds: bundle.artIds,
        wardIds: bundle.wardIds,
        fighterKeys: bundle.fighterKeys,
        beastKeys: bundle.beastKeys,
        tribulationBossKeys: bundle.tribulationBossKeys,
        sfxCues: ALL_GAME_SFX_IDS,
        uiCues: ALL_UI_CUE_IDS,
        eventIds,
        itemIds,
        placeIds: places.flatMap((p) => [p.placeId, p.name]),
      };
    });
    return () => { cancelled = true; };
  }, [open]);

  // Refresh header status indicator whenever open or overlays change.
  useEffect(() => {
    if (!open || typeof document === "undefined") return;
    const fightOpen = document.querySelector('[data-testid="fight-screen"]') !== null;
    if (fightOpen) {
      setStatusPill("FIGHT OPEN");
    } else if (activeOverlays.length > 0) {
      setStatusPill(`OVERLAY: ${activeOverlays[activeOverlays.length - 1]?.id ?? ""}`);
    } else {
      setStatusPill("SESSION READY");
    }
  }, [activeOverlays, open, running]);

  // Auto-focus input & scroll log to bottom on open or new output (works even over FightScreen).
  useEffect(() => {
    if (!open) return;
    inputRef.current?.focus({ preventScroll: true });
    const id = window.setTimeout(() => {
      if (openRef.current) inputRef.current?.focus({ preventScroll: true });
    }, 0);
    return () => window.clearTimeout(id);
  }, [open]);

  useEffect(() => {
    const el = logRef.current;
    if (el !== null) el.scrollTop = el.scrollHeight;
  }, [lines, open]);

  // Global capture-phase keydown listener for `` ` `` toggle and `Esc` close.
  useEffect(() => {
    if (disabled || typeof window === "undefined") return undefined;
    const onKeyDown = (ev: KeyboardEvent): void => {
      if (isBackquoteKey(ev)) {
        if (!openRef.current && isEditableOtherElement(ev.target, inputRef.current)) {
          return;
        }
        ev.preventDefault();
        ev.stopPropagation();
        ev.stopImmediatePropagation();
        if (ev.repeat) return;
        const next = !openRef.current;
        openRef.current = next;
        setOpen(next);
        if (!next) {
          setInput((cur) => cur.replace(/[`~]+$/g, ""));
        }
        return;
      }
      if (openRef.current && ev.key === "Escape" && !ev.isComposing) {
        ev.preventDefault();
        ev.stopPropagation();
        ev.stopImmediatePropagation();
        setOpen(false);
      }
    };
    window.addEventListener("keydown", onKeyDown, { capture: true });
    return () => window.removeEventListener("keydown", onKeyDown, { capture: true });
  }, [disabled]);

  const handleSubmit = useCallback(async (): Promise<void> => {
    const clean = input.replace(/[`]/g, "").trim();
    setInput("");
    if (clean.length === 0) return;
    historyRef.current.push(clean);
    appendLines([{ text: `> ${clean}`, kind: "muted" }]);
    setRunning(true);
    try {
      const res = await executeDebugCommand(clean, {
        openOverlay: (id, subject) => openOverlay(id, subject),
        closeOverlay: (id) => closeOverlay(id),
        activeOverlays,
      });
      if (res.clear) {
        setLines([]);
      } else {
        appendLines(res.lines);
      }
    } finally {
      setRunning(false);
    }
  }, [activeOverlays, appendLines, closeOverlay, input, openOverlay]);

  const handleInputKeyDown = (ev: ReactKeyboardEvent<HTMLInputElement>): void => {
    if (ev.nativeEvent.isComposing) return;
    if (ev.key === "Enter") {
      ev.preventDefault();
      void handleSubmit();
      return;
    }
    if (ev.key === "Tab") {
      ev.preventDefault();
      ev.stopPropagation();
      ev.nativeEvent.stopImmediatePropagation?.();
      const ac = computeAutocomplete(input, catalogRef.current);
      if (ac.replacement !== null) {
        setInput(ac.replacement);
      }
      if (ac.hints.length > 0) {
        const suffix = ac.moreCount > 0 ? ` (+${ac.moreCount} more)` : "";
        setHintsText(`Matches: ${ac.hints.join("  ")}${suffix}`);
      } else {
        setHintsText("No completions.");
      }
      return;
    }
    if (ev.key === "ArrowUp") {
      ev.preventDefault();
      setInput((cur) => historyRef.current.stepUp(cur));
      return;
    }
    if (ev.key === "ArrowDown") {
      ev.preventDefault();
      setInput((cur) => historyRef.current.stepDown(cur));
    }
  };

  const handleDrawerMouseUp = (ev: ReactMouseEvent<HTMLElement>): void => {
    if (ev.target instanceof Element && ev.target.closest("button") !== null) return;
    if (ev.target === inputRef.current) return;
    const sel = typeof window !== "undefined" ? (window.getSelection()?.toString() ?? "") : "";
    if (sel.length > 0) return;
    inputRef.current?.focus({ preventScroll: true });
  };

  if (disabled || !open) return null;

  const drawer = (
    <aside
      className="ttd-debug-console"
      data-testid="debug-console-drawer"
      aria-label="Debug Console"
      onMouseUp={handleDrawerMouseUp}
    >
      <div className="ttd-debug-console__header">
        <div className="ttd-debug-console__title-group">
          <span className="ttd-debug-console__badge">DEBUG CONSOLE (~)</span>
          <span className="ttd-debug-console__status">
            {running ? "EXECUTING..." : statusPill}
          </span>
        </div>
        <button
          type="button"
          className="ttd-debug-console__close"
          onClick={() => setOpen(false)}
        >
          Close (Esc)
        </button>
      </div>

      <div
        ref={logRef}
        className="ttd-debug-console__log"
        data-testid="debug-console-log"
        role="log"
        aria-live="polite"
      >
        {lines.map((line) => (
          <div
            key={line.id}
            className={`ttd-debug-console__line ttd-debug-console__line--${line.kind}`}
          >
            {line.text}
          </div>
        ))}
      </div>

      <div className="ttd-debug-console__hints" data-testid="debug-console-hints">
        {hintsText}
      </div>

      <div className="ttd-debug-console__prompt">
        <span className="ttd-debug-console__caret">&gt;</span>
        <input
          ref={inputRef}
          type="text"
          className="ttd-debug-console__input"
          data-testid="debug-console-input"
          value={input}
          onChange={(e) => {
            const val = e.target.value;
            if (val.includes("`")) {
              setInput(val.replace(/`/g, ""));
            } else {
              setInput(val);
            }
          }}
          onKeyDown={handleInputKeyDown}
          placeholder="Type a command (help, fight living, fight tier3, style chibi)..."
          spellCheck={false}
          autoComplete="off"
        />
      </div>
    </aside>
  );

  return typeof document !== "undefined" ? createPortal(drawer, document.body) : drawer;
}
