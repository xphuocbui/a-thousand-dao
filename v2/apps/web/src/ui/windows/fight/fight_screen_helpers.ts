/**
 * Pure & DOM helpers extracted from `FightScreen.tsx` so it stays well below
 * the 600 LOC ceiling (`RC508-P1-18`, `RC508-P1-19`, `RC507-P1-17`, `RC507-P3-18`).
 *
 * Strictly zero raw `#hex` literals, strictly typed.
 */

import type { CSSProperties } from "react";
import type { FightPlaybackView, FighterLookDto, FormationBoardView } from "@ttd/bridge-types";
import { isCritRow, postMitigationDamage } from "../../../audio/combat_row_state.js";
import type { FightScene, FightWindowControls } from "../../../render/fight/fight_scene.js";
import type { FighterLook } from "../../../render/fight/fighter_visual.js";
import type { FighterStyleSetting } from "../../../render/fight/living/fighter_registry.js";
import type {
  FormationDiagramData,
  FormationLinkDef,
  FormationNodeDef,
} from "../../../render/fight/living/formation_ring_fx.js";
import type { LivingSideModes } from "../../../render/fight/living/living_stage_controller.js";
import { normalizeAssetPortraitUrl, resolveFighterPortraitCandidates } from "../../../render/fight/portrait_resolver.js";
import type { WebGLHost } from "../../../render/webgl_host.js";
import { isTribulationPlayback, type FightFrameState } from "../../../render/fight/vfx_timeline.js";
import { generateFigureWorldPolylines, type DiagramVisualCatalogEntry } from "./formation_figures.js";
import { normalizeFighterStyleValue } from "../../settings/settings_helpers.js";

export const FIGHT_ROOT_STYLE: CSSProperties = {
  position: "absolute", inset: 0, zIndex: 1, display: "flex", flexDirection: "column",
  backgroundColor: "var(--ttd-lacquer-deep)", color: "var(--ttd-bone)", fontFamily: "var(--ttd-font-body)",
};

export const FIGHT_DUEL_STRIP_STYLE: CSSProperties = {
  height: 50, flexShrink: 0, display: "flex", alignItems: "center", gap: 8, padding: "0 10px",
  backgroundColor: "var(--ttd-lacquer-bg)", borderBottom: "1px solid var(--ttd-brass-line)", zIndex: 20,
};

export const FIGHT_STAGE_WRAP_STYLE: CSSProperties = { flex: "1.08 1 0%", minHeight: 210, position: "relative", overflow: "hidden" };

export const FIGHT_DEFEATED_STAMP_STYLE: CSSProperties = {
  position: "absolute", bottom: "26%", transform: "translateX(-50%)", padding: "4px 14px", borderRadius: 2,
  backgroundColor: "var(--ttd-fight-defeated-seal)", border: "1.5px solid var(--ttd-brass-bright)", color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, letterSpacing: "0.14em",
  boxShadow: "0 4px 14px var(--ttd-shadow)", zIndex: 13, pointerEvents: "none",
};

/** Computes crisp v1-outlined floating damage number inline CSS (`IC-W18-M4-INT-01`, `W21-06-08`). */
export function floatingNumberStyle(fn: FightFrameState["floatingNumbers"][number]): CSSProperties {
  const isCritOrKo = fn.kind === "crit" || fn.kind === "ko";
  return {
    position: "absolute",
    left: `${(Math.min(0.84, Math.max(0.16, fn.screenX01)) * 100).toFixed(1)}%`,
    top: `${Math.min(70, Math.max(14, 10 + fn.screenY01 * 76)).toFixed(1)}%`,
    transform: `translate(-50%, -50%) scale(${fn.scale * (isCritOrKo ? 1.30 : 1.22)})`,
    opacity: fn.opacity,
    fontFamily: "var(--ttd-font-heading)",
    fontWeight: 700,
    fontSize: fn.kind === "ko" ? "var(--ttd-text-title)" : fn.kind === "crit" ? "var(--ttd-text-title)" : "var(--ttd-text-heading)",
    letterSpacing: "0.02em",
    WebkitTextStroke: "2px var(--ttd-tile-edge)",
    paintOrder: "stroke fill",
    color:
      fn.kind === "heal"
        ? "var(--ttd-jade)"
        : fn.kind === "evade"
          ? "var(--ttd-player-wood)"
          : fn.kind === "ward" || fn.kind === "status"
            ? "var(--ttd-amber-wood)"
            : "var(--ttd-cinnabar-light)",
    textShadow:
      "-1.5px -1.5px 0 var(--ttd-recess), 1.5px -1.5px 0 var(--ttd-recess), -1.5px 1.5px 0 var(--ttd-recess), 1.5px 1.5px 0 var(--ttd-recess), 1px 2.5px 0 var(--ttd-tile-edge)",
  };
}

export interface ScrubTurningPoint {
  readonly tMs: number;
  readonly posPct: number;
  readonly tone: "crit" | "ko" | "ward" | "qi";
  readonly summary: string;
}

/** Collects turning-point markers (crits, heavy blows, ward raises, KOs) for `ScrubTurningPointsBar`. */
export function collectScrubTurningPoints(playback: FightPlaybackView | null): readonly ScrubTurningPoint[] {
  if (playback === null || playback.duration_ms <= 0) return [];
  const dur = Math.max(1, playback.duration_ms);
  const hpFloor = Math.max(18, Math.min(playback.side_a.hp_max, playback.side_b.hp_max) * 0.14);
  const out: ScrubTurningPoint[] = [];
  for (const row of playback.log_rows) {
    let tone: ScrubTurningPoint["tone"] | null = null;
    let tag = "";
    const dmg = Math.round(postMitigationDamage(row));
    if (row.kind === "down" || row.kind === "cull") {
      tone = "ko";
      tag = "KO";
    } else if (row.kind === "hit" && (isCritRow(row) || dmg >= hpFloor)) {
      tone = "crit";
      tag = isCritRow(row) ? `Crit -${dmg}` : `Heavy -${dmg}`;
    } else if (row.kind === "tal_ward" || (row.kind === "effect" && row.name.toLowerCase().startsWith("ward_raise"))) {
      tone = "ward";
      tag = "Ward";
    } else if (row.kind === "fatigue") {
      tone = "qi";
      tag = "Fatigue";
    }
    if (tone === null) continue;
    const posPct = Math.min(99, Math.max(1, (row.t_ms / dur) * 100));
    const actor = row.side === "A" ? playback.side_a.name : playback.side_b.name;
    const summary = `${(row.t_ms / 1000).toFixed(1)} s · ${actor} · ${tag}`;
    out.push({ tMs: row.t_ms, posPct, tone, summary });
    if (out.length >= 28) break;
  }
  return out;
}

/** Extracts an integer place/continent painting ID from a world `location_id` (e.g. `"l1008"` -> `1008`). */
export function parsePlaceLocationId(raw: string | null | undefined): number | null {
  if (raw === null || raw === undefined) return null;
  const match = raw.trim().match(/^l?(\d+)$/i);
  if (match?.[1] === undefined) return null;
  const parsed = Number.parseInt(match[1], 10);
  return Number.isInteger(parsed) && parsed > 0 ? parsed : null;
}

/** Reads initial colorblind dataset flag from `<html>` when available. */
export function readInitialColorblind(): boolean {
  if (typeof document === "undefined") return false;
  return document.documentElement.dataset["colorblind"] === "true";
}

/** Reads initial reduced-motion preference from dataset or `matchMedia`. */
export function readInitialReducedMotion(): boolean {
  if (typeof document !== "undefined" && document.documentElement.dataset["reducedMotion"] === "true") {
    return true;
  }
  return (
    typeof window !== "undefined" &&
    typeof window.matchMedia === "function" &&
    window.matchMedia("(prefers-reduced-motion: reduce)").matches
  );
}

/** Subscribes to live `data-colorblind` / `data-reduced-motion` dataset edits while FightScreen is open (`RC8B-P2-05`). */
export function observeDocumentA11yFlags(
  onColorblind: (next: boolean) => void,
  onReducedMotion?: (next: boolean) => void,
): () => void {
  if (typeof document === "undefined" || typeof MutationObserver === "undefined") {
    return () => undefined;
  }
  const root = document.documentElement;
  let lastColorblind = root.dataset["colorblind"] === "true";
  let lastReducedMotion = root.dataset["reducedMotion"] === "true";
  const observer = new MutationObserver((records) => {
    for (const rec of records) {
      if (rec.attributeName === "data-colorblind") {
        const next = root.dataset["colorblind"] === "true";
        if (next !== lastColorblind) {
          lastColorblind = next;
          onColorblind(next);
        }
      } else if (rec.attributeName === "data-reduced-motion" && onReducedMotion !== undefined) {
        const next = root.dataset["reducedMotion"] === "true";
        if (next !== lastReducedMotion) {
          lastReducedMotion = next;
          onReducedMotion(next);
        }
      }
    }
  });
  observer.observe(root, {
    attributes: true,
    attributeFilter: onReducedMotion !== undefined ? ["data-colorblind", "data-reduced-motion"] : ["data-colorblind"],
  });
  return () => observer.disconnect();
}

/** CSS selector for modal overlays that pause Fight playback & hotkeys (excludes non-modal drawers like `GodModeDrawer`). */
export const FIGHT_MODAL_BLOCKER_SELECTOR =
  '[role="dialog"]:not([aria-modal="false"]), [role="alertdialog"], [data-testid="settings-modal"], [data-testid="overlay-game_menu"], [data-testid="overlay-event_modal"]';

/**
 * Returns true when a modal/dialog sits above `FightScreen` so playback hotkeys stay scoped.
 * `ownDialogTestId` leaves out one dialog that handles keys itself (the prep overlay's `Enter`).
 */
export function hasBlockingFightOverlay(ownDialogTestId?: string): boolean {
  if (typeof document === "undefined") return false;
  if (ownDialogTestId === undefined) return document.querySelector(FIGHT_MODAL_BLOCKER_SELECTOR) !== null;
  return Array.from(document.querySelectorAll(FIGHT_MODAL_BLOCKER_SELECTOR))
    .some((el) => el.getAttribute("data-testid") !== ownDialogTestId);
}

/**
 * Defers map remount across direct Fight <-> Dao Do switches so swapping full-screen
 * WebGL scenes does not mount and immediately dispose the campaign map.
 */
export function scheduleFightMapRemount(webglHost: WebGLHost): void {
  queueMicrotask(() => {
    if (webglHost.stats().mounted) return;
    if (document.querySelector('[data-testid="fight-screen"], [data-testid="dao-do-screen"]') !== null) {
      return;
    }
    const mapStage = document.querySelector<HTMLElement>('[data-testid="webgl-stage"]');
    if (mapStage !== null && !webglHost.stats().mounted) webglHost.attach(mapStage);
    if (!webglHost.stats().mounted) {
      (window as { __ttdMapControls?: { mountMap: () => unknown } }).__ttdMapControls?.mountMap();
    }
  });
}

/** Returns true when fight dev-only badges/diagnostics should be shown (`RC17-8B-06`, `RC18-8B-02`). */
export function isFightDevMode(override?: boolean): boolean {
  if (override !== undefined) return override;
  return (
    (import.meta as { env?: { DEV?: boolean } }).env?.DEV === true ||
    (typeof window !== "undefined" && window.location.search.includes("dev=1"))
  );
}

/** True while Fight playback is still loading so fake `Fighter A 100/100` bars stay hidden (`RC17-8B-06`). */
export function isFightInitialLoading(playback: unknown, loadingMsg: string | null): boolean {
  return playback === null && loadingMsg !== null;
}

/** Cleans raw Fight Log tokens: strips `Eff:` prefixes and collapses duplicate `"Down · Down"` (`RC17-8B-06`). */
export function formatFightLogEntryText(
  kind: string,
  name: string | null | undefined,
  hitKind: string | null | undefined,
  pretty: (raw: string) => string,
): string {
  const cleanPart = (raw: string): string => pretty(raw).replace(/^Eff:\s*/i, "").trim();
  const left = cleanPart(kind);
  const rawRight = (name && name.trim().length > 0 ? name : hitKind) || "action";
  const right = cleanPart(rawRight);
  if (left.toLowerCase() === right.toLowerCase()) return left;
  if (left.toLowerCase() === "down" || right.toLowerCase() === "down") {
    return left.toLowerCase() === "down" ? right : left;
  }
  return `${left} · ${right}`;
}

/** Extended Playwright/verification controls attached to `window.__ttdFightControls` without editing `render/`. */
export interface ExtendedFightWindowControls extends FightWindowControls {
  getSideModes: () => LivingSideModes;
  setFighterStyle: (style: FighterStyleSetting) => void;
  getFighterStyle: () => FighterStyleSetting;
}

/** Attaches living-fighter inspection & live-style controls onto `window.__ttdFightControls`. */
export function attachExtendedFightControls(
  baseDetach: () => void,
  scene: FightScene,
): () => void {
  if (typeof window !== "undefined" && window.__ttdFightControls !== undefined) {
    const ext = window.__ttdFightControls as ExtendedFightWindowControls;
    ext.getSideModes = () => scene.getSideModes();
    ext.setFighterStyle = (style: FighterStyleSetting) => scene.setFighterStyle(style);
    ext.getFighterStyle = () => scene.getFighterStyle();
  }
  return baseDetach;
}

/** Returns true ONLY when the header small square portrait should render (living/boss side with valid URL). */
export function shouldShowSmallPortrait(
  isLiving: boolean | undefined,
  portraitUrl: string | null | undefined,
): boolean {
  return isLiving === true && typeof portraitUrl === "string" && portraitUrl.trim().length > 0;
}

/** Resolves a normalized header portrait URL from a fighter DTO (`null` when absent). */
export function resolveSideHeaderPortraitUrl(
  dto: FighterLookDto | null | undefined,
): string | null {
  return normalizeAssetPortraitUrl(dto?.portrait_path ?? null);
}

/** Resolves living header portrait URLs for both sides, falling back to `portrait_resolver.ts`. */
export async function resolvePlaybackHeaderPortraits(
  playback: FightPlaybackView,
): Promise<{ readonly A: string | null; readonly B: string | null }> {
  const directA = resolveSideHeaderPortraitUrl(playback.side_a);
  const directB = resolveSideHeaderPortraitUrl(playback.side_b);
  if (directA !== null && directB !== null) return { A: directA, B: directB };
  const isTrib = isTribulationPlayback(playback);
  const lookA = enrichFighterLookFromDto(playback.side_a, "A", false);
  const lookB = enrichFighterLookFromDto(playback.side_b, "B", isTrib);
  const [a, b] = await Promise.all([
    directA !== null ? Promise.resolve(directA) : resolveFighterPortraitCandidates(lookA).then((c) => c[0] ?? null),
    directB !== null ? Promise.resolve(directB) : resolveFighterPortraitCandidates(lookB).then((c) => c[0] ?? null),
  ]);
  return { A: a, B: b };
}

/** Normalizes any raw `fighter_style` setting token (`"painted"` / `"style_c"` -> `"style_c"`, `"chibi"` -> `"chibi"`). */
export function normalizeFightStyleSetting(raw: unknown): FighterStyleSetting | null {
  return normalizeFighterStyleValue(raw);
}

/** Builds an enriched renderer `FighterLook` forwarding all 11 additive `FighterLookDto` fields. */
export function enrichFighterLookFromDto(
  dto: FighterLookDto,
  side: "A" | "B",
  isTrib = false,
  phase: 1 | 2 = 1,
): FighterLook {
  const isTribSide = side === "B" && (isTrib || dto.is_tribulation === true);
  const isBeast = dto.is_beast === true;
  return {
    side,
    name: dto.name,
    realmIndex: dto.realm_index,
    element: dto.element,
    portraitPath: dto.portrait_path,
    entityId: dto.person_id,
    kind: isTribSide ? "tribulation" : isBeast ? "beast" : undefined,
    phase: isTribSide ? phase : undefined,
    castKey: dto.cast_key ?? null,
    gender: dto.gender ?? null,
    isBeast: dto.is_beast ?? undefined,
    species: dto.species ?? null,
    bossId: dto.boss_id ?? null,
    isTribulation: dto.is_tribulation ?? isTribSide,
    isPlayer: dto.is_player ?? undefined,
    fighterPreset: dto.fighter_preset ?? null,
    weaponType: dto.weapon_type ?? null,
    rootElements: dto.root_elements ?? undefined,
    wardStyleHint: dto.ward_style_hint ?? null,
  };
}

/** True when `side` is a tribulation storm or a beast: neither lays a formation. */
export function isBossOrTribulationSide(playback: FightPlaybackView, side: "A" | "B"): boolean {
  const look = side === "A" ? playback.side_a : playback.side_b;
  return look.is_tribulation === true || look.is_beast === true || Boolean(look.boss_id)
    || (side === "B" && isTribulationPlayback(playback));
}

/** Node `i` of `n` on a plain circle, for formations whose shape is unknown. */
function circleNodePos(i: number, n: number): readonly [number, number] {
  const ang = -Math.PI * 0.5 + (i / Math.max(1, n)) * Math.PI * 2;
  return [Number((Math.cos(ang) * 0.72).toFixed(3)), Number((Math.sin(ang) * 0.72).toFixed(3))];
}

function normalizePolarity(raw: string): string {
  if (raw === "plus") return "+";
  if (raw === "minus") return "-";
  return raw === "cond" ? "?" : raw;
}

/**
 * Converts a live `FormationBoardView` into `FormationRingFx`'s `FormationDiagramData`: the diagram's own node
 * places, figure and links when `catalogEntry` is known, otherwise a plain circle. A Plain Row lays nothing.
 */
export function buildFormationDiagramData(
  board: FormationBoardView | null | undefined,
  catalogEntry?: DiagramVisualCatalogEntry | null,
): FormationDiagramData {
  if (board === null || board === undefined || board.slots.length === 0) return {};
  // The board still previews a diagram's slots in Plain Row mode, so the slots alone do not say it is laid.
  if (board.is_plain_row === true || board.lay_mode === "plain" || board.lay_mode === "off") return {};

  const n = board.slots.length;
  const entry = catalogEntry != null && board.slots.every((s) => (catalogEntry.nodes[s.slot_index]?.pos?.length ?? 0) >= 2)
    ? catalogEntry
    : null;
  const nodes: FormationNodeDef[] = [];
  const links: FormationLinkDef[] = [];
  for (let i = 0; i < n; i += 1) {
    const slot = board.slots[i]!;
    const artId = slot.art_id?.trim() ?? "";
    nodes.push({
      n: slot.slot_index + 1,
      pos: entry?.nodes[slot.slot_index]?.pos ?? circleNodePos(i, n),
      polarity: normalizePolarity(slot.polarity),
      open: slot.open !== false,
      slot: slot.slot_index,
      slotIndex: slot.slot_index,
      ...(artId.length > 0 ? { artId } : {}),
    });
    for (const target of slot.feeds_to) {
      if (target < 0 || target >= n || target === slot.slot_index) continue;
      const a = slot.slot_index + 1;
      const b = target + 1;
      const spec = entry?.links.find((l) => l.kind === "feed" && l.from === a && l.to === b);
      links.push({
        ...(spec !== undefined ? { kind: "feed" as const } : {}),
        a,
        b,
        ...(spec?.bend !== undefined ? { bend: spec.bend } : {}),
        ...(spec?.seconds !== undefined ? { seconds: spec.seconds } : {}),
      });
    }
  }
  if (entry === null) return { nodes, links };

  for (const l of entry.links) {
    if (l.kind !== "adj" || l.a === undefined || l.b === undefined) continue;
    // The wire has no level; every shipped `adj` link unlocks together with the later of its two nodes.
    const open = nodes[l.a - 1]?.open === true && nodes[l.b - 1]?.open === true;
    links.push({ kind: "adj", a: l.a, b: l.b, bend: l.bend ?? 0, open });
  }
  const figure = entry.figure.flatMap((f) =>
    generateFigureWorldPolylines(f).map((points) => ({ shape: "poly", points, closed: false })));
  return { nodes, links, figure };
}

/** Floor nodes for a fighter whose board is unknown: one `?` per distinct art cast in this fight. */
export function buildObservedFormationDiagramData(
  playback: FightPlaybackView,
  side: "A" | "B",
): FormationDiagramData {
  const arts = new Map<string, string>();
  for (const row of playback.log_rows) {
    const artId = row.name.trim();
    if (row.kind !== "art" || (row.side === "B" ? "B" : "A") !== side || artId.length === 0) continue;
    if (!arts.has(artId.toLowerCase())) arts.set(artId.toLowerCase(), artId);
  }
  if (arts.size === 0) return {};
  return {
    nodes: [...arts.values()].map((artId, i) => ({
      n: i + 1, pos: circleNodePos(i, arts.size), polarity: "?", open: true, slot: i, slotIndex: i, artId,
    })),
  };
}
