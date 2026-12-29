/**
 * Top-anchored rosewood/brass monospace Debug Console drawer (`~` / `` ` ``).
 *
 * Import it only through `DebugConsoleMount.tsx`, which keeps it out of retail builds.
 */

import { useCallback, useEffect, useRef, useState, type KeyboardEvent as ReactKeyboardEvent, type MouseEvent as ReactMouseEvent } from "react";
import { createPortal } from "react-dom";
import { ALL_GAME_SFX_IDS, ALL_UI_CUE_IDS } from "../../audio/index.js";
import { useSimSession } from "../hud/use_world_session.js";
import { UncontrolledTextInput } from "../input/index.js";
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
  stepAutocomplete,
  type AutocompleteCatalog,
  type ConsoleLogEntry,
  type ConsoleLogLine,
} from "./debug_console_types.js";
import type { AutocompleteCycle } from "./debug_console_parser.js";
import {
  NO_WORLD_STATUS,
  fetchConsoleWorldStatus,
  formatConsoleStatus,
  type ConsoleWorldStatus,
} from "./debug_console_status.js";
import "./debug_console.css";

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
  const { openOverlay, closeOverlay, activeOverlays, revision } = useSimSession();
  const [open, setOpen] = useState(false);
  const [input, setInput] = useState("");
  const [hintsText, setHintsText] = useState("Tip: try `help`, `fight living`, `fight tier3`, `fight tribulation list`, `audio sfx list`");
  const [running, setRunning] = useState(false);
  const [worldStatus, setWorldStatus] = useState<ConsoleWorldStatus>(NO_WORLD_STATUS);
  const [fightOpen, setFightOpen] = useState(false);
  const [compact, setCompact] = useState(false);
  const [lines, setLines] = useState<readonly ConsoleLogLine[]>([
    { id: 1, text: "Ten Thousand Daos v2 Debug Console ready. Type 'help' or press Tab.", kind: "cyan" },
  ]);

  const inputRef = useRef<HTMLInputElement | null>(null);
  const logRef = useRef<HTMLDivElement | null>(null);
  const historyRef = useRef<CommandHistory>(new CommandHistory());
  const nextLineIdRef = useRef(2);
  const acCycleRef = useRef<AutocompleteCycle | null>(null);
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

  // Re-read the live world status on open and after every world revision.
  useEffect(() => {
    if (!open) return undefined;
    let cancelled = false;
    void fetchConsoleWorldStatus().then((next) => {
      if (!cancelled) setWorldStatus(next);
    });
    return () => { cancelled = true; };
  }, [open, revision]);

  // The fight screen mounts from its own lazy chunk after the command returns, so watch the DOM for it.
  useEffect(() => {
    if (!open) return undefined;
    const sync = (): void => setFightOpen(document.querySelector('[data-testid="fight-screen"]') !== null);
    sync();
    const observer = new MutationObserver(sync);
    observer.observe(document.body, { childList: true, subtree: true });
    return () => observer.disconnect();
  }, [open]);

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
    if (typeof window === "undefined") return undefined;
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
  }, []);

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
      const step = stepAutocomplete(input, catalogRef.current, acCycleRef.current, ev.shiftKey ? -1 : 1);
      acCycleRef.current = step.cycle;
      setInput(step.line);
      setHintsText(step.hintsText);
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

  if (!open) return null;

  const drawer = (
    <aside
      className={`ttd-debug-console${compact ? " ttd-debug-console--compact" : ""}`}
      data-testid="debug-console-drawer"
      aria-label="Debug Console"
      onMouseUp={handleDrawerMouseUp}
    >
      <div className="ttd-debug-console__header">
        <div className="ttd-debug-console__title-group">
          <span className="ttd-debug-console__badge">DEBUG CONSOLE (~)</span>
          <span className="ttd-debug-console__status" data-testid="debug-console-status">
            {running ? "EXECUTING..." : formatConsoleStatus(worldStatus, fightOpen)}
          </span>
        </div>
        <div className="ttd-debug-console__actions">
          <button
            type="button"
            className="ttd-debug-console__close"
            data-testid="btn-debug-console-compact"
            aria-pressed={compact}
            onClick={() => setCompact((prev) => !prev)}
          >
            {compact ? "Expand" : "Compact"}
          </button>
          <button
            type="button"
            className="ttd-debug-console__close"
            onClick={() => setOpen(false)}
          >
            Close (Esc)
          </button>
        </div>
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
        <UncontrolledTextInput
          inputRef={inputRef}
          className="ttd-debug-console__input"
          data-testid="debug-console-input"
          syncValue={input}
          onRawInput={(raw) => setInput(raw.replace(/`/g, ""))}
          onKeyDown={handleInputKeyDown}
          placeholder="Type a command (help, fight living, fight tier3, style chibi)..."
        />
      </div>
    </aside>
  );

  return typeof document !== "undefined" ? createPortal(drawer, document.body) : drawer;
}
