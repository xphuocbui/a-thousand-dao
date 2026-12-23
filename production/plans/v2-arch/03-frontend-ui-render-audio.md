# Ten Thousand Daos v2 — Frontend, Rendering, L10n, Input & Web Audio Architecture Blueprint

- **Author:** Lead Frontend, Rendering & Audio Architect (#3 of 5)
- **Status:** Implementation-Ready Specification (Waves 1–5)
- **Target Root:** `v2/apps/web/` (shared identically by Electron renderer & Web/WASM build; reads `../assets/` and `v2/packages/bridge-types/`)
- **Governing Contracts:** `ADR-0004`, `ADR-0005`, `ADR-0006`, `ADR-0007`, `ADR-0010`, `ADR-0012`, `ADR-0016`, `ADR-0017`, `production/plans/rust-electron-v2-migration-plan-2026-12-23.md`

---

## 1. `apps/web` Architecture, Unified `GameClient` & Zero-Collision Routing

### 1.1 Strict Module Layout & Import Boundaries

Enforced via ESLint `import/no-restricted-paths` (CI-blocking in `v2_check.py --ci`) and file caps (`<= 800` LOC warn / `<= 1,200` LOC hard fail):

```text
v2/apps/web/src/
├── client/          # GameClient interface, ElectronTransport (IPC + MessagePort), WasmWorkerTransport
├── state/           # Presentation-only stores (UI nav, settings mirror, isBusy, audio UI state) — ZERO sim authority
├── l10n/            # Loc, LocaleFormat, TextNorm, markup AST parser, lazy Tier-2 JSON LRU cache
├── theme/           # rosewood.css, tokens.css, typography.css, focus-ring.css, kit9slice.ts, uiScale.ts
├── audio/           # 5-bus WebAudioEngine, MusicDirector, AudioCueRouter, CombatSfxMixer, AudioCatalog
├── render/          # Imperative Three.js ONLY (ZERO React imports): SceneRenderer, ResourceScope, map/, dao_do/, fight/
└── ui/              # React + TS + CSS ONLY (ZERO Three.js imports beyond canvas mount ref):
    ├── input/       # inputGuards.ts (IME/Unikey), escRouter.ts, hotkeyDispatcher.ts
    ├── shell/       # MapShell.tsx, WindowHost.tsx, FullScreenHost.tsx, Z7ModalHost.tsx, LoadingSplash.tsx
    ├── hud/         # TopBar, AlertRow, Outliner, ToastStack, ObserverChrome, MusicPlayerWidget
    ├── tooltip/     # tooltipChain.ts (pure), TooltipLayer.tsx (portal), BreakdownView.tsx
    ├── portraits/   # portraitLoader.ts, PortraitFrame.tsx, PlaceholderArt.tsx
    ├── primitives/  # RosewoodPanel, PlaqueButton, TabStrip, ItemCardView, PlaceLandPlate, PreflightStrip
    ├── fight/       # FightScreen.tsx, FightPlayback.ts, FightHudTelegraphs.tsx, FightLogDrawer.tsx, FormationBoard.tsx
    ├── dao_do/      # DaoDoScreen.tsx, DaoDoInspector.tsx, SideTreePanel.tsx, WayGraphPanel.tsx, WayGlimpseModal.tsx
    └── windows/     # Auto-globbed lazy routes: <window_id>/route.tsx + view components (ZERO central router edits)
```

| Boundary Rule | Forbidden Import | Enforcement |
|---|---|---|
| ADR-0006 Presentation Only | `ui/**`, `state/**`, `audio/**` mutating DTOs or reading sim internals | Frozen `Readonly<T>` DTOs from `@ttd/bridge-types` |
| Imperative Three.js Isolation | `ui/**` importing `three` or `three/tsl`; `render/**` importing `react` | ESLint boundary + thin `CanvasStage` wrapper |
| Electron Safety | `ipcRenderer.sendSync`, `Buffer.from_external`, cross-process `SharedArrayBuffer` | ESLint + `v2_check.py --ci` static ban |
| No Native Tooltips | HTML `title="..."` attribute anywhere under `src/ui/**` | ESLint JSX rule + Playwright DOM gate |

### 1.2 Unified Async `GameClient` Contract

One interface backs both **Electron** (`ipcRenderer.invoke` for commands/queries + `MessageChannelMain`/`MessagePort` transferred `ArrayBuffer` for `bytemuck` hot frames) and **Web/WASM** (single-threaded Web Worker speaking identical UTF-8 JSON bytes or `Serializer::json_compatible()`; optional `SharedArrayBuffer` strictly Web Worker only under COOP/COEP). All DTO types come solely from `v2/packages/bridge-types/` (`ts-rs` v12; zero `Tsify`).

```ts
import type {
  Command, CommandResult, QueryRequest, QueryResponseMap,
  AudioCueEvent, SimError, FrameLayout, FrontendBlock
} from '@ttd/bridge-types';

export type ClientBusyListener = (busy: boolean, activeJob: string | null) => void;
export type FrameChannel = 'map_dynamic' | 'dao_do_state' | 'fight_live';

export interface HotFramePacket {
  readonly channel: FrameChannel;
  readonly revision: number;
  readonly layoutVersion: number; // verified against exported FRAME_LAYOUT
  readonly buffer: ArrayBuffer;   // transferred via MessagePort (Electron) or Worker postMessage
}

export interface GameClient {
  readonly transport: 'electron' | 'wasm-worker';
  readonly isBusy: boolean;
  readonly stateRevision: number;

  /** Dispatches a typed sim command (mutates Rust WorldDB on sim thread; increments stateRevision). */
  dispatch<T extends Command>(cmd: T, opts?: { signal?: AbortSignal }): Promise<CommandResult>;

  /** Executes a read-only GameQuery (all 276 legacy queries). Rejects with SimError('Busy') if job owns session. */
  query<K extends keyof QueryResponseMap>(
    kind: K,
    params: QueryRequest<K>,
    opts?: { signal?: AbortSignal }
  ): Promise<QueryResponseMap[K]>;

  /** Batch read for window refresh; coalesced under one requestId with AbortController cancellation. */
  queryBatch(reqs: ReadonlyArray<{ kind: keyof QueryResponseMap; params: unknown }>, signal?: AbortSignal): Promise<unknown[]>;

  /** Persists ADR-0007 FrontendBlock (9 top-level + 19 observer_auto_pause keys) without touching sim hash. */
  saveFrontendBlock(block: FrontendBlock): Promise<void>;

  /** Subscribes to zero-JSON bytemuck hot frames (MessagePort on Electron, transferable ArrayBuffer on WASM). */
  subscribeFrames(channel: FrameChannel, cb: (pkt: HotFramePacket) => void): () => void;

  /** Subscribes to discrete audio cues, session revision bumps, and busy-state transitions. */
  onAudioCues(cb: (cues: readonly AudioCueEvent[]) => void): () => void;
  onBusyChange(cb: ClientBusyListener): () => void;
  onRevisionChange(cb: (rev: number) => void): () => void;
  dispose(): Promise<void>;
}
```

**Cancellation & Stale-Response Protocol:** Every `query()` allocates a monotonic `reqId: number` and binds an `AbortController`. Stepping `WindowHost` Back/Forward, switching tabs, or closing a window immediately calls `controller.abort()`, sends `{ type: 'cancel', reqId }` to the transport, and discards any late reply whose `reqId` is superseded or whose `revision < latestRevision`.

### 1.3 Zero-Collision Auto-Globbed Window Registry (All 42 `src/ui/windows/*.gd` Files)

Parallel UI lanes add `src/ui/windows/<id>/route.tsx` exporting a `default` `WindowRouteManifest`. The host discovers all routes at build time via `import.meta.glob('./windows/*/route.tsx', { eager: true })` (metadata only; `loader: () => import('./View')` stays lazy-chunked), so **no two UI lanes ever touch a shared router file**.

```ts
export type HostSlot = 'window' | 'fullscreen' | 'z7' | 'overlay' | 'drawer';

export interface WindowRouteManifest {
  readonly kind: string;                  // e.g. 'character', 'provinces', 'abode'
  readonly host: HostSlot;
  readonly titleKey: string;              // Tier-1 l10n key fallback
  readonly iconId?: string;               // UiSymbols icon key
  readonly widthShare?: number;           // default 0.33 (economy: 0.68)
  readonly lockedFlow?: boolean;          // true for succession / tribulation (blocks F1/F5/F9)
  readonly tooltipFirstEsc?: boolean;     // true for refining workbench unwind
  readonly hideBackButton?: boolean;      // true for post-death succession
  readonly loader: () => Promise<{ default: React.ComponentType<WindowViewProps> }>;
}
```

**Complete 42-File Migration Disposition (`src/ui/windows/*.gd` + `dao_do_screen` + `fight_screen`):**

| Group (Count) | Legacy `.gd` Files | `v2` Target (`apps/web/src/ui/...`) |
|---|---|---|
| **`WindowHost` Z6 Screens (15)** | `character_window`, `inventory_window`, `relationships_window`, `rankings_window`, `sect_window`, `province_window`, `wiki_window`, `codex_window`, `quests_window`, `news_window`, `beasts_window`, `market_window`, `barter_window`, `economy_window`, `character_finder_window` | `windows/<kind>/route.tsx` (`host: 'window'`, kinds: `character`, `inventory`, `relationships`, `rankings`, `sect`, `provinces`, `wiki`, `codex`, `quests`, `news`, `beasts`, `market`, `barter`, `economy`, `character_finder`) |
| **`FullScreenHost` Screens (6 in `windows/` + `dao_do_screen` = 7; total 22 registered screens)** | `abode_screen`, `auction_house`, `refining_window`, `succession_screen`, `talisman_screen`, `tribulation_screen` (+ `dao_do/dao_do_screen`) | `windows/<kind>/route.tsx` (`host: 'fullscreen'`, kinds: `abode`, `auction`, `refining`, `succession`, `talismans`, `tribulation`, `dao_do`) |
| **Z7 Modals, Drawers & Map Overlays (11)** | `centre_window`, `focus_comparison`, `companion_material_picker`, `perk_picker_overlay`, `game_menu`, `places_panel`, `map_context_menu`, `god_mode_drawer`, `observer_journal_window`, `world_legends_window`, `text_panel` (+ `dao_do/way_glimpse_modal`, `fight/fight_screen`) | `windows/<id>/route.tsx` (`host: 'z7' \| 'overlay' \| 'drawer'`) + dedicated `fight/FightScreen.tsx` |
| **Hosts & Shared Primitives (10)** | `window_host`, `full_screen_host`, `game_window`, `window_ui_helpers`, `illustrated`, `item_card_view`, `place_land_plate`, `build_preflight_strip`, `non_combat_vfx_fx`, `wiki_data` | `shell/{WindowHost,FullScreenHost}.tsx`, `primitives/{GameWindow,ItemCardView,PlaceLandPlate,BuildPreflightStrip,NonCombatVfxFx}.tsx`, `windows/wiki/wikiData.ts` |

---

## 2. Core UI State Machines (Zero Regression)

### 2.1 `EscRouter` — Pure Priority Resolver (All 14 Return Paths)

Implemented as a zero-DOM pure function (`src/ui/input/escRouter.ts`) matching `src/ui/hud/esc_router.gd` verbatim so every Escape press does **exactly one** thing and consumes the event:

```ts
export type EscAction =
  | 'settings' | 'modal' | 'tooltip' | 'text_blur' | 'panel' | 'places' | 'z7'
  | 'card' | 'banner' | 'confirm' | 'result_card' | 'stop' | 'exit' | 'menu';

export interface EscState {
  inFight?: boolean;           modalOpen?: boolean;       tooltipFirst?: boolean;
  focus?: '' | 'tooltip' | 'panel' | 'places' | 'z7';
  textInputActive?: boolean;   banner?: boolean;          confirmArmed?: boolean;
  tooltipOpen?: boolean;       resultCardOpen?: boolean;  running?: boolean;
  z7Open?: boolean;            cardBlocking?: boolean;    panelOpen?: boolean;
  placesOpen?: boolean;
}
```

**Exact Precedence Table:**
1. `inFight` -> **`'settings'`** (after FightScreen's own inner unwind: `HitBreakdown -> LogDrawer -> close if ended -> settings`).
2. `modalOpen` (rebind capture, keep/discard, game menu, comparison, pickers, profile notice) -> **`'modal'`**.
3. If `tooltipFirst` (Refining workbench unwind):
   `focus === 'tooltip'` -> **`'tooltip'`** | `textInputActive` -> **`'text_blur'`** | `tooltipOpen` -> **`'tooltip'`** | `confirmArmed` -> **`'confirm'`** | `resultCardOpen` -> **`'result_card'`** | else **`'exit'`**.
4. Focused-region rules:
   - `focus === 'tooltip'` -> **`'tooltip'`**
   - `textInputActive` -> **`'text_blur'`** (first-Esc blur before any panel closes; §3.4)
   - `focus === 'panel'` -> **`'panel'`** | `focus === 'places'` -> **`'places'`** | `focus === 'z7'` -> **`cardBlocking ? 'card' : 'z7'`**.
5. Ranked fallback (focus on map / Z1–Z5 / none):
   `banner` -> **`'banner'`** | `confirmArmed` -> **`'confirm'`** | `tooltipOpen` -> **`'tooltip'`** | `running` (multi-season / sealing strip) -> **`'stop'`** | `z7Open` -> **`cardBlocking ? 'card' : 'z7'`** | `panelOpen` -> **`'panel'`** | `placesOpen` -> **`'places'`** | `textInputActive` -> **`'text_blur'`** | else **`'menu'`**.
6. **Observer Mode Overlay Extension:** Before step 5's `'panel'`/`'places'`/`'menu'`, dismiss open Observer overlays in live order (`pause_banner -> watchlist -> traveler_cluster_picker -> stop observer clock -> world_legends`).

### 2.2 `WindowHost` State Machine (Z6 Left Panel)

- **History Stack (`historyMax = 20`):** Entries `{ kind, subject, section, cachedTitle }`, cursor `at` (`-1` when empty). Opening `(kind, subject, section)` matching `history[at]` updates `section` in place; otherwise slices `history.slice(0, at + 1)`, appends, trims front to 20.
- **Navigation Inputs:** Header `<` / `>` buttons (dynamic tooltip `"Back: <title> (Alt+←)"`), `Alt+ArrowLeft` / `Alt+ArrowRight` when `host.contains(document.activeElement)`, and mouse `button === 3` (`XBUTTON1`) / `button === 4` (`XBUTTON2`) via `mouseup`/`auxclick` when pointer is inside the host bounding rect.
- **Abort & In-Flight Safety:** Stepping `back()`/`forward()` emits `navigatingAway(fromKind, fromSubject)`, aborts the previous window's `AbortController`, and requests the target view.
- **`isBusy` Cache Preservation (Anti-`gone: true` Flash):** During `step()` or `refresh()`, if `reader(kind, subject)` returns empty/aborted **while `client.isBusy === true`**, and `shownSubject[kind] === entry.subject` with a non-empty cached view, **retain the cached view in place** instead of rendering `{ gone: true }`. Only render `{ gone: true }` when `!client.isBusy` confirms the entity no longer exists.
- **Scroll & Layout Preservation:** Capture `scrollContainer.scrollTop` before `refresh()` or `localeChanged` and restore on `requestAnimationFrame` after DOM commit. Width resolves via `route.widthShare` (`default 0.33`, `economy 0.68`, or view's `desiredWidthPx(viewportW)` clamped to `[320px, viewportW - 16px]`).
- **Exit Fade & Focus Return:** `100 ms` ease-out exit fade (`0 ms` instant under `reducedMotion` or Playwright/headless); during fade, an opaque `ExitFadeInputBlocker` (`pointer-events: all`) absorbs ghost clicks; re-opening mid-fade resumes smoothly from current opacity. Closing restores focus to `_openerRef` if still mounted and visible. `resetSession()` clears history, cached views, and opener ref on Load/New Game.

### 2.3 `FullScreenHost` State Machine (Z1-Preserving Board)

- **Geometry & Backdrop:** Anchored flush below Z1 top bar (`top: 72px; inset-inline: 0; bottom: 0`), paired with a sibling opaque `#1A0F0A` rosewood-tiled full-viewport backdrop (`inset: 0`) behind Z1 so zero blue map sea bleeds on any edge.
- **Header Chrome:** Left `← Back to map` button (`setBackVisible(false)` during post-death **`SuccessionScreen`** so the player cannot flee succession), centered screen crest + localized title, right screen-contextual metric pill (`abode` slots/density, `dao_do` points, `tribulation` wave count, fallback season badge — never duplicating Z1 Spirit Stones).
- **Escape & Uncommitted Edits:** `escape()` runs `activeView.cancelInline()` first; if unhandled, `requestBack()` invokes `activeView.askLeave()` (keep / discard / cancel modal for dirty workshops like Dao Do or Refining) before closing.
- **`F1` `_wiki_suspended_full` Suspension (FP-18 / FP-34):**
  - `routeFullScreenShortcut(ev, isLockedFull)` handles unmodified `F1` (`wiki`), `F5` (`quicksave`), `F9` (`quickload`) when `!isTextInputActive()`. Locked flows (`succession`, `tribulation`) consume `F1/F5/F9` as `'blocked_locked'`.
  - When `F1` requests Wiki while `FullScreenHost` is visible and not exiting: open `WindowHost('wiki', target)` **first**; **only if Wiki actually opens**, set `wikiSuspendedFull = true` and hide `FullScreenHost` (`display: none`, preserving mounted state & scroll — never stranding an invisible workshop if a job blocked Wiki).
  - Closing Wiki restores `FullScreenHost` visibility and clears `wikiSuspendedFull = false`. Opening any non-`wiki` window, resetting session, or calling `closeScreen()` explicitly clears `wikiSuspendedFull` and tears down the suspended screen cleanly.

### 2.4 Nested Lockable Tooltips (`ADR-0005`)

Split cleanly into a pure clock-injected state machine (`src/ui/tooltip/tooltipChain.ts`, unit-tested in Vitest with synthetic `dt`) and a React Portal view (`src/ui/tooltip/TooltipLayer.tsx`, mounted at `z-index: 9000` above all modals/popovers):

- **Exact Tunables (`assets/data/ui_hud.json:tooltips`):** `delay = 0.3s`, `lockDelay = 1.0s`, `grace = 0.3s`, `warmWindow = 0.5s`, `depthMax = 5`, `lockModes = ['timer', 'middle', 'click']`, `edgeMargin = 16px`, `topBarSafeY = 74px`, `width = 368..396px`, `narrowCascadeWidth = 1450px` (step `24×28px`), `avoidRects` (zoom bar, minimap).
- **Warm Window Rule:** While a root tooltip is open, or within `0.5s` of an unlocked root closing via grace (`sinceRootClose <= 0.5`), hovering a new root source opens at `delay = 0s`. Nested word tooltips **always** keep `delay`. Explicit `closeAll()` sets `sinceRootClose = Infinity` (cold).
- **Locking & Stack Depth:** Resting `>= lockDelay` inside level `i` (or middle-click / non-clickable left-click) locks `0..i` monotonically. Depth `0..4` (`5` max levels); pressing a `[[key|shown]]` word at level `4` (`level + 1 >= depthMax`) emits `wikiRequested(key)` instead of opening level `5`.
- **Keyboard & A11y:** Rebindable `tooltip_open` action (`Q` / `F2`; `Q` suppressed in text inputs, `F2` allowed) opens level `0` locked & keyboard-held (`keyboard: true`, immune to pointer grace) and moves focus into the card. Every `[[key|shown]]` word renders as a real focusable `<button className="ttd-tip-word">`; every card has an `"Open in Wiki"` button when `wiki` is set; `Tab` wraps within the topmost card; `Esc` calls `closeTop()` and returns focus to the origin word/source (or `fallbackFocus` End Turn button if unmounted). An offscreen `aria-live="polite"` node announces root open and lock transitions.
- **Outside-Click Consumption:** Document capture-phase `pointerdown` runs `chain.click(btn, hit, sourceClickable)`. A click outside a **locked** chain calls `closeAll()`, `ev.preventDefault()`, and `ev.stopImmediatePropagation()` so it never reaches controls underneath. A left-click on an unlocked root whose source is clickable (`<button>`, `data-tip-clickable="true"`) passes through without locking.
- **Busy Guard & `Breakdown` DTO:** While `client.isBusy`, static string/DTO tips remain readable (e.g., disabled End Turn hint), while dynamic/async tip resolvers are strictly skipped. Structured `BreakdownDto` (`{ label, total, steps: [{ op, label, value, after, lo?, hi?, boundKind?, clampedSide?, pct? }] }`) formats through `LocaleFormat` (`×`, `→`, `−`, tabular numerals, `>= 14px` floor, per-row `aria-label`). Self-referencing `[[key|shown]]` links (matching card `id`/`wiki`/`title` via `TextNorm.fold()`) render as plain emphasis instead of recursive buttons. On `localeChanged`, unlocked chains close; locked chains re-resolve all open levels in place.

---

## 3. Localization, Typography & Vietnamese IME

### 3.1 Compile-Time `.po` Pipeline & Runtime `Loc` (`src/l10n/`)

- **Build-Time `.po` Compiler (`tools/build-l10n.ts` / Vite plugin):** Parses `../assets/l10n/ui/{en,vi,zh_CN}.po` (`728 KB` / `823 KB` / `412 KB`) at build time into tree-shaken per-locale JSON chunks (`dist/l10n/ui.<locale>.json`, lazy-loaded on demand; active locale preloaded). Preserves:
  - `msgctxt` composite key (`ctx ? `${ctx}\u0004${msgid}` : msgid`),
  - `msgid_plural` + `msgstr[]` plural arrays,
  - `l10n_config.json` `locale_profiles` (`nplurals`, separators, short tiers, `lt_units_full`/`lt_units_z1`, seasons, date formats).
- **Float-Safe Pluralization (`tn`):** Reads `profile.nplurals` (zero hardcoded locale branches): `nplurals <= 1 ? 0 : (Math.abs(Math.abs(Number(n)) - 1.0) <= 1e-6 ? 0 : 1)` so `1.4` selects plural (`"1.4 seasons away"`).
- **Single-Pass Token & Safe Markup Renderer (`src/l10n/markup.ts`):**
  - `substituteTokens(tpl, params)` performs a **single regex pass** (`/\{([A-Za-z0-9_]+)\}/g`); replacement values containing `{other}` are emitted verbatim and never re-interpolated.
  - Safe AST parser produces typed React inline spans (zero `dangerouslySetInnerHTML`): `[[key|shown]]` -> focusable term button, `[i]...[/i]` -> `<em>`, `{sym:id}` / `{sym_id}` -> inline icon `<img>`, leading `[!]` / `[i]` status prefixes -> semantic icon badges.
- **Deterministic `en_PSEUDO` (Formula F3):** Leaves `""` and `[MISSING:...]` untouched; splits protected spans (`{token}`, `[[key|`, `]]`, `[[key]]`, `[i]`/`[/i]`, `{sym:...}`); maps ASCII vowels/`d` (`a->ậ, A->Ậ, e->ệ, E->Ệ, i->ỉ, I->Ỉ, o->ộ, O->Ộ, u->ự, U->Ự, d->đ, D->Đ`); appends `max(1, ceil(L_mut * 0.40 - 1e-9))` chars cycling `"ậệộựđ "` onto the last mutable span; wraps in `««...»»`. Applied to templates **before** `{token}` substitution.

### 3.2 Lazy Tier-2 JSON Sidecars & Locale Quality Gates

- **Strictly Out-of-Bundle:** The 147 Tier-2 JSON sidecars in `../assets/data/l10n/` (`en`: 53 files / `11.37 MB`, `vi`: 53 files / `12.77 MB`, `zh_CN`: 41 files / `5.06 MB`) are **never bundled** into the initial Web/WASM JS chunk. Electron reads them lazily via IPC/custom asset protocol; Web fetches static `.json` URLs on demand per `(locale, domain)`.
- **LRU Eviction (`MAX_CACHED_OVERLAY_LOCALES = 4`):** Retain locale-keyed caches across rapid locale swaps (`< 50 ms` swap) and evict the oldest non-active locale whenever cached locale count reaches `4`.
- **6-Step `resolveData()` Chain (exact parity with `loc.gd:268`):** (1) `overlay[lEff][domain][id][field]` -> (2) `baseRec[field + '_' + lEff]` -> (3) `baseRec[field]` if `lEff === baseLocale` -> (4) `overlay[defaultFallback][domain][id][field]` -> (5) `baseRec[field]` only if `!strictMissing` -> (6) `[MISSING:<domain>.<id>.<field>]` (logged once). For `npc_dialogue_lines`, perform a cached recursive per-entry merge onto `defaultFallback` (`en`) so partial `zh_CN` overlays retain fallback cast lines.
- **CI Locale Matrix:** `en` and `vi` (`8,574` keys / `53` overlays each) enforce **strict `0` `[MISSING:` and `0` raw `{token}`**. `zh_CN` (`41.5%` untranslated, `5,012` keys / `41` overlays) is gated on **fallback safety, zero raw `{token}`, clean CJK fallback font rendering, and zero regression vs. Godot `zh_CN`** (surfaced with a `Beta` badge in Settings + CI allowlist).

### 3.3 Shared `TextNorm.fold()` Parity

`src/l10n/textNorm.ts` mirrors `sim-core::text_norm` (`src/core/text_norm.gd`) byte-for-byte:
1. Canonical NFC composition (`toNfc` covering all 132 precomposed Vietnamese accented vowels + CCC combining-mark sorting).
2. Lowercase + strip U+0300..U+036F combining marks (except U+034F CGJ) + map all 67 Vietnamese letters (`đ`/`Đ` -> `d`, all 66 accented vowels -> ASCII `a/e/i/o/u/y`).
3. `safeSlotStem(raw, maxBytes = 64)` mirrors the 22 Windows DOS reserved device names (`con`, `prn`, `aux`, `nul`, `com1..9`, `lpt1..9` -> `slot_` prefix) and 32-bit FNV-1a UTF-8 fallback. Both Rust and TS run the same shared golden vector JSON test in CI.

### 3.4 Electron / Windows Unikey & EVKey `WM_CHAR` IME Guard

On Windows, **Unikey** and **EVKey** hook keyboard messages below TSF, injecting synthetic `Backspace` + `WM_CHAR` without ever firing `compositionstart`. `src/ui/input/inputGuards.ts` handles both TSF/macOS/Linux IMEs and Unikey/EVKey:

```ts
export function isEditableElement(el: Element | null): el is HTMLElement {
  if (!el || !(el instanceof HTMLElement)) return false;
  const tag = el.tagName;
  if (tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT') return !(el as HTMLInputElement).readOnly;
  if (el.isContentEditable) return true;
  const role = el.getAttribute('role');
  return role === 'textbox' || role === 'combobox' || role === 'spinbutton';
}

export function isTextInputActive(ev?: KeyboardEvent): boolean {
  return Boolean(
    ev?.isComposing ||
    ev?.keyCode === 229 ||           // Legacy/IME process keycode on Windows/Chromium
    compositionState.active ||       // tracked via window compositionstart / compositionend
    isEditableElement(document.activeElement)
  );
}
```

- **Hotkey Suppression:** Every single-letter hotkey (`C`, `I`, `M`, `Space`, `Q`, etc.) checks `if (isTextInputActive(ev)) return;` before dispatching. `F2` (tooltip open) and `Escape` bypass this gate cleanly.
- **First-`Esc` Blur:** `EscRouter` maps `textInputActive === true` to `'text_blur'` ahead of panel/places/map closes; `cancelTextInput()` clears `compositionState.active`, blurs `document.activeElement`, and consumes the first `Esc` so Vietnamese typing cancellation never closes a window or modal.
- **OS Accessibility Media Queries:** Reactive bindings to `matchMedia('(prefers-reduced-motion: reduce)')`, `(prefers-contrast: more)`, and `(prefers-reduced-transparency: reduce)` combine with `PlayerSettings`.

---

## 4. Imperative Three.js (`SceneRenderer` + `ResourceScope`)

### 4.1 `SceneRenderer` Abstraction, TSL Subset & Offscreen Bloom Isolation

React never touches Three.js objects; each GPU stage mounts a single `<canvas>` and hands it to an imperative `SceneRenderer` controller. Three.js minor version is pinned exact in `v2/apps/web/package.json` after Wave 0a.

```ts
export type RenderBackend = 'webgpu' | 'webgl2';

export interface SceneRenderer {
  readonly backend: RenderBackend;
  readonly canvas: HTMLCanvasElement;
  readonly scope: ResourceScope;
  init(canvas: HTMLCanvasElement, opts: { dprCap: number; bloom: boolean }): Promise<void>;
  resize(widthPx: number, heightPx: number, dpr: number): void;
  setReducedMotion(enabled: boolean): void;
  setColorblind(enabled: boolean): void;
  render(nowSec: number): void;
  getMemoryInfo(): { geometries: number; textures: number; renderObjects: number };
  dispose(): void;
}
```

- **WebGL2-Compatible TSL Subset + 1-File Fallback:** All custom shaders (terrain relief/qi weave, constant-px borders, Dao Do sky/pulses, Fight ink ribbons/rings/domains) are authored in the **WebGL2-compatible TSL subset** (`three/tsl` vertex/fragment node graphs, **zero compute shaders**, **zero storage-buffer dependencies**) running on `WebGPURenderer` + locked `RenderPipeline`. A 1-file fallback backend (`src/render/core/webglFallbackBackend.ts`, `WebGLRenderer` + equivalent GLSL) sits behind `SceneRenderer` if Wave 0a's Playwright SwiftShader/leak spike fails or the host GPU lacks WebGPU.
- **Offscreen HDR Bloom Isolation:** Selective HDR bloom (`emissive > 1.0`, HalfFloat offscreen RT) runs inside the Three.js `RenderPipeline` on the `<canvas>` **only**. Because the entire Rosewood HUD, windows, tooltips, and labels render in composited HTML/CSS layers above the canvas, **UI text and parchment never bloom**.

### 4.2 `ResourceScope` & Context-Loss Recovery (`src/render/core/resourceScope.ts`)

Every scene allocates GPU assets strictly through its owned `ResourceScope`:
- Tracks every `Mesh`, `InstancedMesh`, `BufferGeometry`, `Material`, `Texture`, `RenderTarget`, `RenderPipeline`, `ImageBitmap`, and DOM/RAF listener.
- `scope.dispose()` runs in strict order: (1) cancel RAF + remove listeners, (2) **call `mesh.dispatchEvent({ type: 'dispose' })`** on every tracked mesh/instanced mesh (mitigating Three.js `WebGPURenderer` `#32409`/`#35901` retained `RenderObject` maps), (3) `dispose()` geometries, materials, textures, render targets, and post-processing pipelines, (4) call `.close()` on every tracked `ImageBitmap`, (5) call `renderer.dispose()` on stage teardown.
- **Context Loss Recovery:** Registers `webglcontextlost` (`ev.preventDefault()`, pauses RAF, flags `lost = true`), `webglcontextrestored` (disposes stale scope, rebuilds GPU meshes/textures from immutable CPU/DTO state, resumes RAF), and WebGPU `device.lost.then(...)` recovery. Verified in Wave 0a & Wave 5 by a **30-cycle unmount/remount Playwright gate** asserting **`0` net delta** in HeapSnapshot `RenderObject` count and `renderer.info.memory`.

### 4.3 Campaign Map Renderer (`src/render/map/`)

| Layer | Implementation (`src/render/map/`) | Performance & Parity Contract |
|---|---|---|
| **Terrain & Relief (`TerrainLayer.ts`)** | Far paper continent texture + `705`-province `province_ids` index texture + `705×1 RGBA8` dynamic political/lens LUT texture (9-colour cartographic + CVD palettes). Cross-fades (`near_from_px = 6.6` .. `near_to_px = 9.6`) into near painted relief; streams `48 px/tile` high-res tiles above `14.0 px/tile` (`zoom_max_px = 40.0`) inside a bounded **`hi_cache = 30` LRU** `ImageBitmap`/`Texture` pool. | Single quad + tiled overlay pass; `<= 4` draw calls; smooth 60 FPS wheel zoom + inertial pan (`glide_seconds = 0.45`, `pan_friction = 6.0`). |
| **Borders (`BorderMesh.ts`)** | One static `BufferGeometry` built once from province (`dash-dot [9,4,1.6,4]`) & region (`dash [9,5]`) polylines. Vertex shader extrudes normal by `(halfWidthPx + 1.0)` in screen px; fragment shader cuts AA dashes from `vArc * pxPerTile`. | **1 draw call**; pan/zoom updates only camera matrix + `pxPerTile`/`provAlpha`/`thinAlpha` uniforms (zero CPU rebuild). |
| **Alive / Dynamic (`AliveLayer.ts`)** | Consumes `MapDynamicFrame` `bytemuck` buffer via `MessagePort` (`FRAME_LAYOUT`-checked): updates province LUT texture, traveler beads/trails, war/trade routes, and up to `10` world happening beacons. | **Single animation clock:** `aliveTime = reducedMotion ? 0 : clockSec` across qi-essence weave, beads, dashes, and pulses. |
| **Labels & Bubbles (`MapOverlayDom.tsx`)** | Projected HTML/CSS layer synced via `transform: translate3d(x, y, 0)` on camera change for sect/region names, Great Project landmark emblems (`>= 32px` hit target), and up to `12` map bubbles. | Zero `troika-three-text` draw calls; native keyboard focus & screen-reader ARIA on every emblem/bubble. |

### 4.4 Dao Do v5 (`8,066` Nodes / `8,933` Edges), Side-Tree & 301-Way (`src/render/dao_do/`)

- **Draw-Call Budget (~5–8 draw calls total for the full 8,066-node constellation):**
  1. **Cosmic Sky (`DaoDoSkyPass`):** Fullscreen Celestial Astrolabe shader quad (time frozen under `reducedMotion`).
  2. **Halos (`HaloBatch`):** Single `InstancedMesh` drawing all 60 additive PoE cluster halos (`dao_do_halos.json`).
  3. **Edges (`EdgeMesh`):** One merged `BufferGeometry` for all `8,933` edges (pre-tessellated circular motif arcs from `dao_do_edge_styles.json` + straight links). Per-edge state attribute encodes `base (#473C2D) | frontier (#9A743E) | planned (#78C4FF) | route (#74D2FF) | open molten-gold (#FFBC3B..#FFF5D6)`, updated by writing a compact `Uint8Array` instance/vertex attribute when allocation changes. Includes `MAX_EDGE_PULSES = 32` ring-buffer pulse uniform array.
  4. **Nodes (`NodeInstancedBatch`):** 1–2 `InstancedMesh` passes (one per packed icon atlas sheet) rendering all `8,066` nodes at `VISUAL_SPREAD = 1.30`, with per-instance attributes `(worldPos, frameScale, atlasUvRect, stateMask, familyColorRgba)`. Below `iconsFrom = 9.0 * 1.30` px/unit, the fragment shader cross-fades cleanly into crisp stat-family dots (zero geometry rebuild).
  5. **Effects & Sigils:** `MAX_BURSTS = 16` ring-buffer awakening shockwaves + Cluster Mastery sigil `InstancedMesh`.
- **O(1) Spatial-Grid Hit-Testing (`spatialGrid.ts`):** Builds a flat CPU spatial hash (`SPATIAL_CELL = 4.0`, `SPATIAL_CELL_INV = 0.25`) over the `8,066` spread positions once on load (`Map<cellInt, Uint32Array>`). Pointer hover/click queries only the `3×3` neighbor cells (`nodeAt` takes strict priority over `masterySigilAt`). **Never raycast 8,066 Three.js meshes.**
- **Labels & Colorblind:** The 9 land watermarks (`Chaos`, `Fire`, `Earth`, `Metal`, `Water`, `Wood`, `Light`, `Darkness`, `Thunder`) and hover/search callouts render as projected HTML/CSS overlays (or a single baked MSDF atlas; **ban `troika-three-text`**). Colorblind mode swaps Wood -> `#56B4E9`, Fire -> `#E69F00`, `offence` -> `#E69F00`, `sustain` -> `#56B4E9`, and Mastery accents.
- **Side-Tree & 301-Way Reuse (`44,599` Nodes / `60,251` Edges):** `SideTreeRenderer` and `WayGraphRenderer` share the exact `EdgeMesh + NodeInstancedBatch + SpatialGrid` primitives, rendering the selected Way's ~150-node cluster graph (or compact meridian side-tree) with identical zoom/pan, plan-preview highlights, and `reducedMotion` static search rings.

### 4.5 Fight Screen (`src/render/fight/` — P4a / P4b Split)

- **Pure-Function `setTime(tMs: number)` Deterministic Scrubbing:**
  - `FightPlayback.fromFight(dto)` + `VfxTimeline.compile(playback, recipes)` runs **once** when a fight opens, turning recorded rows (`art`, `hit`, `tick`, `qi_tick`, `soul`, `reflect`, `return`, `stacks`, `status`, `cleanse`, `ward_*`, `rhythm`, `fatigue`, `down`) into an immutable sorted interval list of visual beats (`startMs`, `endMs`, `kind`, `side`, `recipeId`, `tier`, `deterministicSeed`).
  - Every frame or timeline scrub calls `fightScene.setTime(tMs)` — a **pure function of `tMs`** (`0` stateful particle simulation ticks). Ink ribbons, wet-ink shockwave rings, flipbooks, projectiles, weather motes (`MAX_WEATHER_MOTES = 18`), companion strikes, mid-stage clashes, portrait lunge/recoil/tilt, hit-stop scaling (`0.08×`), and Tier-3 Domain Takeover watercolor washes all evaluate analytically at `u = clamp((tMs - startMs) / durMs, 0, 1)`. Scrubbing forward/backward or jumping produces the exact same frame with zero leaked particles.
- **Replaceable `FighterRenderer` Slot (P4a vs. P4b):**
  ```ts
  export interface FighterRenderer {
    mount(side: 'A' | 'B', anchor: FighterAnchor, scope: ResourceScope): void;
    applyState(snap: FighterFrameState, tMs: number, opts: { reducedMotion: boolean; colorblind: boolean }): void;
    dispose(): void;
  }
  ```
  - **P4a (Wave 3–5 Migration Parity Gate — `PortraitFighterRenderer`):** Top-cropped vertical portraits (`200×250` @ 1080p / `145×180` @ 720p), portrait-juice shader (lunge/recoil/tilt/hit flash), up to `MAX_STACKED_WARDS = 4` concentric rectangular ward barriers, up to `MAX_STATUS_AURAS = 3` persistent additive status auras, and companion strike anchors.
  - **P4b (Post-Cutover Drop-In — `LivingFighterRenderer`):** Swaps behind `FighterRenderer` once the 5,420-image painted living fighter batch (style C default, chibi A setting; small square portrait beside health bar; D1–D8 rulings) ships — zero changes to `VfxTimeline`, `FightScene`, or `FightHud`.
- **668-Art Recipes, Telegraphs & Photosensitivity Rails:**
  - Consumes `assets/data/` VFX recipes covering all **`668` arts, `57` wards, and `23` tribulation bosses** (TSL-compatible shaders for ink ribbon, ink ring, ward mandala, domain wash, portrait juice, blade arc, qi beam, flipbooks).
  - **Photosensitivity Governor:** Rolling `1,000 ms` timestamp deque caps full-stage/portrait flashes at **`<= 3 flashes/s`** (`MAX_FLASHES_PER_SEC = 3`); any 4th flash in the window downgrades to a calm brass rim pulse (`lastFlashDowngraded = true` for Playwright verification). Hard **`>= 120 ms` beat floor** across `0.5× / 1× / 2× / 4×` speeds (`SPEEDS = [0.5, 1, 2, 4]`), `850 ms` post-KO verdict delay, `reducedMotion` calm fallbacks (zero camera shake/flashes), and automatic VFX dimming when the Parchment Log Drawer opens.
  - **Tier-4 HUD Telegraphs (`FightHudTelegraphs.tsx`):** `E12` HP/Qi threshold notches + shattering 1-HP Death-Refusal pips (`NONE/ARMED/SPENT`); `E14` max-6 resource pips, 7-Star Dipper & queued Empower reticles; `E15` Jade Composed (`>= 2000 ms` stillness) / Pressing / dual Stance banner / Wall-Fuse-Held-Rest (`35% DR / 2000 ms`) pills; `E16` parallel Indigo Soul Integrity bar (`min(HP%, Soul%)` parity notch) + Ward-Intent glyphs.

---

## 5. Full-Parity Web Audio 5-Bus Engine (`src/audio/`)

### 5.1 5-Bus `GainNode` Graph & Click-Free Envelopes

```text
Music Decks A/B (2) ──▶ musicPauseDuckGain ──▶ musicT3DuckGain ──▶ musicBusGain ──┐
Ambience Decks A/B (2) ──────────────────────▶ ambDuckGain ──────▶ ambBusGain ────┼──▶ masterGain ──▶ limiter (-0.5 dB) ──▶ destination
SFX Pool (8) + CombatSfx Pool (6) ───────────────────────────────▶ sfxBusGain ────┤
UI Pool (4) ─────────────────────────────────────────────────────▶ uiBusGain ─────┘
```

- **Volume Curve & Ramp Rule:** `pct <= 0 -> 0.0` (gain silenced; bus muted), else `Math.max(0.0001, Math.min(1.0, pct / 100.0))` matching `AudioBusController.percent_to_db` (`MIN_DB = -80 dB`). Every gain change uses `param.cancelScheduledValues(t); param.setValueAtTime(param.value, t); param.setTargetAtTime(target, t, tau)` (or `linearRampToValueAtTime`) — **zero raw `.value = x` pops**.
- **Autoplay Unlock & Visibility Suspend:** Lazily constructs/resumes `AudioContext` on the first `pointerdown`/`keydown` gesture, flushing any queued `MusicDirector` or ambience start cleanly. On `document.visibilitychange` (`hidden`), ramps `masterGain` to `0` over `80 ms` and calls `audioCtx.suspend()` (when `mute_in_background` enabled), restoring on `visible`.

### 5.2 Pools, LRU Caches, Voice Caps & Cooldowns

| Subsystem | Live Parity Spec (`assets/data/audio_config.json`) |
|---|---|
| **9 Music Pools (`MusicDirector`)** | `menu` (p100, interrupts), `event_special` (p50, interrupts; breakthrough stinger `dawn_of_a_new_realm`, `24s`), `tribulation` (p40, interrupts), `calamity` (p30), `war` (p20, `interrupt_conditions: ["in_fight"]`), `sect_theme` (p0, w0.75, per-sect subfolder), `map_peace` (p0, w1.0), `map_peace_solo` (p0, w0.45), `map_peace_medieval` (p0, w0.35). Shuffle `min_repeat_gap` (default `5`), previous-pool exclusion on switch, random silence gap `4.0–12.0s`, normal A/B crossfade `2.2s` (only if `remaining > 60s`), interrupt crossfade `0.9s`, pause-menu duck `-4 dB` (`0.25s`, clamp `-12..0 dB`). |
| **5 Ambience Pools (`AudioCueRouter`)** | `map_default`, `abode_sanctum` (`+2 dB`), `market_auction` (`0 dB`), `tribulation_storm` (`-7 dB`), `winter_peaks` (`+2 dB`). Base `-8 dB` + per-track trim (`track_volumes_db`), `2.5s` A/B crossfade, `120s` gentle bed rotation, fight duck `-6 dB` (`0.35s`, clamp `-24..0 dB`). |
| **Bounded LRU `AudioBuffer` Caches** | Separate decoded caches: **`MAX_MUSIC_BUFFER_CACHE = 16`** (never evicts active A/B deck URLs) and **`MAX_SFX_BUFFER_CACHE = 64`** (never evicts active ambience URL). Missing `.ogg`/`.mp3`/`.wav` files resolve silently to `null` with zero errors. |
| **Hard Voice Caps & Cooldowns** | **`8` SFX**, **`4` UI**, **`6` Combat**, **`2+2` A/B decks**. Rolling rate limits: button `35 ms`, slider `60 ms`, observer speed `60 ms`, observer auto-pause chime `500 ms` (`<= 2/s`), God-Mode divine bell `500 ms`. Private presentation PRNG for variant/pitch jitter (never sim RNG). |

### 5.3 `CombatSfxMixer` & `MusicPlayerWidget`

- **`CombatSfxMixer` (`src/audio/combatSfxMixer.ts`):** Consumes `assets/data/sfx_recipes.json` (`arts`, `talismans`, `phu_bao`, `wards`, `special`, `cinema`). Schedules 4-layer stems (`cast`, `elem`, `impact`, `resonance`) + bespoke Tier-2/3 hero clips + ward `raise`/`absorb`/`shatter` + cinema cues (`t3_clash` `-4 dB / 1.2s`, `ko_finisher` `-6 dB / 1.8s`). Enforces `±3%` micro-pitch jitter, `40–60 ms` (`50 ms` default) per-trigger anti-spam cooldown, hard `6`-voice priority stealing, **`1×/2×/4×` offset compression** (`4×` lightens Tier-3 music duck from `-9 dB` to `-2 dB`; `DUCK_HOLD_RATIO = 0.6` hold + linear release over `1,350 ms`), and **strict scrub-safety silence** (`setScrubbing(true)` stops all active sources, cancels pending timers, restores music ducking, and drops new cues until scrub ends).
- **`MusicPlayerWidget` (`src/ui/hud/MusicPlayerWidget.tsx`):** Docked Z1 rosewood pill (`296×28px` desktop `>= 1600px`, `116×28px` compact `1280×720`, `28px` collapsed; `216px` standalone). Displays localized track title (`title_vi` / `title`), play/pause, skip, mute, and expandable volume drawer (`-`/`+` `10%` step + slider) bidirectionally synced to `audio_music` / `audio_mute` settings, with custom `TooltipLayer` tips.

---

## 6. Rosewood Theme, Typography & Portrait / Art Loader (`src/theme/`)

### 6.1 Semantic CSS Tokens (`[data-theme="rosewood"]`)

Root `<html>` carries `data-theme="rosewood"`, optional `data-cb="red-green"`, and `data-contrast="high"` (enabling zero-fork theme/high-contrast mods). All values mirror `assets/data/ui_hud.json:theme` and `src/ui/theme/rosewood_theme.gd`:

```css
:root[data-theme="rosewood"] {
  /* Core Surfaces & Inks */
  --rw-wood: #2A1A12;            --rw-wood-deep: #1A0F0A;      --rw-wood-header: #24150E;
  --rw-parchment: #E3D4AE;       --rw-parchment-recess: #D9C9A3;
  --rw-ink: #2B2118;             --rw-bone: #E8D9B5;           --rw-brass: #C9A25A;
  --rw-brass-locked: #D4AD5A;    --rw-gilt: #5E4316;           --rw-cinnabar: #84191B;
  --rw-cinnabar-light: #E88A78;  --rw-sepia-line: #7A5C38;     --rw-elem-chip-bg: #0B0D10; /* >=3.08:1 all 11 elements */
  /* Double Focus Ring (Art Bible §7.12: 2px bone outer + 2px dark ink inner) */
  --rw-focus-outer: #E8D9B5;     --rw-focus-inner: #1C120C;
  /* Semantic Polarity (Paper / Wood) */
  --rw-good-paper: #14523B;      --rw-bad-paper: #84191B;      --rw-warn-paper: #6E4600;
  --rw-good-wood: #6BE87D;       --rw-bad-wood: #F07278;       --rw-warn-wood: #E8C268;
  /* Rarity 0..5 (Phàm..Thánh) on Parchment (>=5.5:1) */
  --rw-r0: #2B2118; --rw-r1: #14523B; --rw-r2: #1F4580; --rw-r3: #5E2A84; --rw-r4: #5E4316; --rw-r5: #7A1030;
  /* Typography & Vietnamese Diacritic Headroom (l10n_config.json: 1.35..1.55) */
  --font-body: "Literata", "Noto Serif CJK SC", "Noto Symbols 2", Georgia, serif;
  --font-heading: "Cormorant Garamond", "Literata", "Noto Serif CJK SC", serif;
  --lh-body: 1.42;               --lh-heading: 1.38;           --text-min-detail: 14px;
}
:root[data-cb="red-green"] {
  --rw-good-paper: #1B5A8C;      --rw-bad-paper: #8F3500;      --rw-good-wood: #5EC2F5;   --rw-bad-wood: #FF9E44;
  --rw-r1: #1B5A8C; --rw-r2: #2E3A87; --rw-r3: #6C2B8A; --rw-r4: #6E4600; --rw-r5: #8F2600;
}
```

- **Nine-Slice & HiDPI Chrome:** `kit9slice.ts` reads `../assets/ui/kit.json` (12 pieces: `frame_window`, `frame_board`, `plaque_wood`, `plaque_cinnabar`, `bar_trough`, `card_tooltip`, `header_ribbon_wood`, `rarity_ribbon_mask`, etc.) and maps them to CSS `border-image` with `image-set()` switching from `_1x.png` to `2x` masters when `effectiveUiScale >= 1.5`.
- **Typography & Runtime `UiScale`:** Loads local bundled variable fonts (`Literata VF` 400/600 + italic with `font-variant-numeric: tabular-nums`, `Cormorant Garamond VF` 600 with `padding-top: 3px` heading headroom for stacked Vietnamese diacritics, `Noto Serif CJK` subset, `Noto Symbols 2` subset). `uiScale.ts` computes root scale from `PlayerSettings.ui_scale` + viewport (`1280×720` minimum layout floor, grows cleanly above 1080p, never shrinks text below `14px` detail floor).

### 6.2 Portrait & Art Fallback Loader (`src/ui/portraits/portraitLoader.ts`)

Reads `../assets/portraits/portraits.json` and loads `.webp` assets from `../assets/portraits/` and `../assets/art/places/<continent_id>.webp` through a bounded decoded-image LRU cache (`MAX_PORTRAIT_CACHE = 128`):
- **3-Stage Aging (`phaseFor`):** `2` (Old) if `aged_old || lifespan_frac >= 0.92 || look === 'elder'`; `0` (Young) if `age < 24`; else `1` (Prime).
- **Resolution Order:**
  1. **Tribulation Boss (`tribulation` / `boss_id`):** `tribulation/<id>__p2` (if `phase >= 2`) -> `tribulation/<id>` -> **`null` (MUST show `PlaceholderArt`)**. Never falls back to a generic cultivator face.
  2. **Named Cast (`cast`):** Computes `stage = max(base_stage, phaseFor(f))`; tries `cast/<id>__p2` -> `cast/<id>__p1` -> `cast/<id>` -> **`null` (MUST show `PlaceholderArt`)**. Never wears a generic type portrait.
  3. **Generic Cultivators (`type`):** Cascades prefix `<sex>_<look>_<dress>_<tier>_` -> `<sex>_<look>_loose_<tier>_` -> `<sex>_<look>_` -> `<sex>_`, picking variant index via `abs(fnv1a32(person_id)) % hits.length`.
- **`PlaceholderArt.tsx`:** Renders high-visibility diagonal magenta/charcoal stripes (`repeating-linear-gradient(-45deg, #FF00FF 0 10px, #1A0F0A 10px 20px)`) with a centered `"PLACEHOLDER"` badge whenever a required cast portrait, boss avatar, or place banner is absent — never a polished stand-in.

---

## 7. Wave 0–5 Parallel Execution & Verification Matrix

| Wave | Parallelizable Frontend / Render / Audio Lanes | Blocking Exit Proof |
|---|---|---|
| **Wave 0a** | Spike 2 (`MessageChannelMain` + `bytemuck` 10k roundtrips); Spike 3 (Playwright `--enable-unsafe-swiftshader` + `WebGPURenderer` vs. `WebGLRenderer` fallback & 30-cycle `ResourceScope` leak test). | `0` delta `RenderObject` + `renderer.info.memory`; `SceneRenderer` backend & Three.js minor version locked. |
| **Wave 1** | `GameClient` (Electron + WASM Worker), `src/theme/`, `src/l10n/` (`.po` compiler + `TextNorm` golden test). | Live Electron & WASM clients execute 1 typed command + query; `TextNorm` Rust == TS 100% pass. |
| **Wave 2** | **Lane A:** `MapShell`, `EscRouter` (14 paths), `TooltipChain`/`TooltipLayer` (`ADR-0005`), `inputGuards` (IME). **Lane B:** `render/map/` (705 provinces, `BorderMesh`, `AliveLayer`). **Lane C:** `src/audio/` (full 5-bus + 9/5 pools + `MusicPlayerWidget`). **Lane D:** `ui/portraits/` + `ui/hud/`. | Vitest (`EscRouter`, `TooltipChain`, `Loc`/`tn`/`en_PSEUDO`, `AudioBus`/`CombatSfxMixer`); Playwright map 60 FPS + live locale swap + tooltip keyboard/outside-click checks. |
| **Wave 3** | **Lane A:** `render/fight/` **P4a** (`VfxTimeline.setTime`, `PortraitFighterRenderer`, `<=3 flashes/s`, `FightHudTelegraphs`, `CombatSfxMixer`). **Lane B:** `render/dao_do/` (`8,066` nodes, spatial grid, Side-Tree, 301-Way). **Lanes C–F (4 parallel):** First 10 `windows/*/route.tsx` screens. | Scrub determinism (`setTime(t)` forward == backward); `<= 3` flashes/s downgrade test; 30-cycle P4a & Dao Do `0` leak delta; `<= 8` draw calls on Dao Do. |
| **Wave 4** | **Lanes A–F (6 parallel):** Remaining 12+ `windows/*/route.tsx` + Z7 overlays/drawers, `WindowHost` (20-entry history + `isBusy` cache), `FullScreenHost` (`Succession` + `F1` `_wiki_suspended_full`). | Zero router merge conflicts across parallel lanes; all **22+ registered screens + overlays** live on real Rust `GameClient` (zero mocks). |
| **Wave 5** | Full Layer 6 Playwright matrix (`22+` screens × `1280×720`/`1920×1080` × `en`/`vi` strict + `zh_CN` Beta fallback), 3-browser WASM smoke, Windows real-GPU RSS (`<= 1,400 MiB`), manual **Unikey/EVKey `WM_CHAR` IME** sign-off. | All L6 gates PASS -> cutover (**P4b** `LivingFighterRenderer` drops into `FighterRenderer` slot post-cutover). |
