/**
 * `LivingStageController` — orchestrates Side A & Side B Living Fighters (`boss` / `living` / `fallback`),
 * uniform 1080p/720p world coordinate mapping, live `style_c` <-> `chibi` swaps without losing `tMs`,
 * whole-duel single-style policy (`duel_style.ts`), D1 body-attached living FX (`WardShellFx`, `FormationRingFx`, `FlyingWeaponFx`, `RealmPresenceFx`),
 * smooth KO defeat settle (`0.65 s`), decoupled wall-clock `_realT`, and `ResourceScope` lifecycle.
 */

import * as THREE from "three";
import type { FightPlaybackView } from "@ttd/bridge-types";
import { ResourceScope } from "../../resource_scope.js";
import {
  PortraitCardVisual,
  type FighterLook,
  type FighterVisual,
  type Vec2,
} from "../fighter_visual.js";
import type { WardVisualState } from "../persistent_layer.js";
import { lookupVfxRecipe, type VfxRecipesBundle } from "../vfx_recipes_loader.js";
import { isTribulationPlayback, type FightFrameState } from "../vfx_timeline.js";
import { BossFighterVisual } from "./boss_fighter_visual.js";
import { resolveDuelStyle, type DuelFigure, type DuelStyle } from "./duel_style.js";
import {
  DEFAULT_DESIGN_HEIGHTS,
  FighterRegistry,
  getSharedFighterRegistry,
  normalizeFighterStyleName,
  normalizeFighterStyleSetting,
  type FighterStyleSetting,
} from "./fighter_registry.js";
import { FlyingWeaponFx } from "./flying_weapon_fx.js";
import {
  DEFAULT_FORMATION_RING_RADIUS,
  FormationRingFx,
  type FormationDiagramData,
} from "./formation_ring_fx.js";
import type { LivingStageMetrics } from "./living_gpu_helpers.js";
import { LivingFighterVisual } from "./living_fighter_visual.js";
import {
  normalizeLivingElement,
  parseRootElements,
  type CanonicalElement,
} from "./living_palette.js";
import {
  DEFEAT_SETTLE_SEC,
  FOOT_INSET_X_1920,
  LOGICAL_STAGE_H,
  buildFighterLookFromDto,
  collectRingFireEvents,
  computeStageWorldMetrics,
  extractBodyStatusStrengths,
  isBladeArchetype,
  stepDefeatSettle,
  type ExtendedFighterLookDto,
  type StageViewportInput,
} from "./living_stage_helpers.js";
import { RealmPresenceFx } from "./realm_presence_fx.js";
import { FighterSocketProvider, type LivingSocketName } from "./socket_provider.js";
import { WardShellFx } from "./ward_shell_fx.js";
import { buildWardShellConfigs, wardRippleGain } from "./ward_shell_sync.js";

export {
  DEFEAT_SETTLE_SEC,
  FOOT_INSET_X_1920,
  LOGICAL_STAGE_H,
  extractBodyStatusStrengths,
  isBladeArchetype,
  stepDefeatSettle,
  type StageViewportInput,
};

export type LivingSideMode = "living" | "boss" | "fallback";

export interface LivingSideModes {
  readonly A: LivingSideMode;
  readonly B: LivingSideMode;
}

/** Coordinates Living Fighters, Bosses, D4 fallbacks, and all D1 body-attached living FX. */
export class LivingStageController {
  readonly group = new THREE.Group();
  private fighterScope: ResourceScope | null = null;
  private registry: FighterRegistry | null = null;
  private registryRequested = false;
  private styleSetting: FighterStyleSetting = "style_c";
  private duelStyle: DuelStyle = "portrait";
  private reducedMotion = false;
  private colorblind = false;
  private playbackSpeed = 1;
  private realT = 0;

  private playback: FightPlaybackView | null = null;
  private recipes: VfxRecipesBundle | null = null;
  private lastFrame: FightFrameState | null = null;
  private sideLooks: Record<"A" | "B", FighterLook | null> = { A: null, B: null };
  private onRenderNeeded: (() => void) | null = null;
  private onSideModesChangedCb: ((modes: LivingSideModes) => void) | null = null;

  private modes: Record<"A" | "B", LivingSideMode> = { A: "fallback", B: "fallback" };
  private visuals: Record<"A" | "B", FighterVisual | null> = { A: null, B: null };
  private livingViews: Record<"A" | "B", LivingFighterVisual | null> = { A: null, B: null };
  private bossViews: Record<"A" | "B", BossFighterVisual | null> = { A: null, B: null };
  private fallbackCards: Record<"A" | "B", PortraitCardVisual | null> = { A: null, B: null };
  private fallbackBossLook: FighterLook | null = null;

  private readonly providers: Record<"A" | "B", FighterSocketProvider> = { A: new FighterSocketProvider(), B: new FighterSocketProvider() };
  private wardFx: Record<"A" | "B", WardShellFx | null> = { A: null, B: null };
  private ringFx: Record<"A" | "B", FormationRingFx | null> = { A: null, B: null };
  private weaponFx: Record<"A" | "B", FlyingWeaponFx | null> = { A: null, B: null };
  private realmFx: Record<"A" | "B", RealmPresenceFx | null> = { A: null, B: null };
  private diagrams: Record<"A" | "B", FormationDiagramData> = { A: {}, B: {} };
  private defeatSettle: Record<"A" | "B", number> = { A: 0, B: 0 };
  private lastTMs = 0;
  private lastWardSig: Record<"A" | "B", string> = { A: "", B: "" };
  private lastWardInput: Record<"A" | "B", string> = { A: "", B: "" };
  private viewport: StageViewportInput = { stageW: 1920, stageH: 443, visibleHalfX: 6.6, visibleHalfY: 3.7, cameraDist: 9.0, flankOffsetX: 4.65, sideBaseY: 0.02, cardScale: 1.0 };
  private loadToken = 0;
  private disposed = false;

  setRenderCallback(cb: (() => void) | null): void { this.onRenderNeeded = cb; }
  setSideModeChangeListener(cb: ((modes: LivingSideModes) => void) | null): void { this.onSideModesChangedCb = cb; }

  setRegistry(registry: FighterRegistry | null): void {
    this.registry = registry;
    if (registry !== null && this.playback !== null && !this.disposed) void this.rebuild();
  }

  getStyle(): FighterStyleSetting { return this.styleSetting; }
  /** Style both sides are drawn in right now; differs from `getStyle()` when a fighter lacks the requested art. */
  getDuelStyle(): DuelStyle { return this.duelStyle; }

  /** Live-swaps `"style_c"` <-> `"chibi"`, cleanly rebuilding `fighterScope` without resetting `tMs`. */
  setStyle(style: string): void {
    const next = normalizeFighterStyleSetting(style);
    if (this.styleSetting === next) return;
    this.styleSetting = next;
    if (!this.disposed) void this.rebuild();
  }

  setFormationDiagram(side: "A" | "B", diagram: FormationDiagramData): void {
    this.diagrams[side] = diagram;
    const ring = this.ringFx[side];
    if (ring !== null) ring.setDiagram(this.resolveDiagram(side));
  }

  setReducedMotion(flag: boolean): void {
    if (this.reducedMotion === flag) return;
    this.reducedMotion = flag;
    for (const s of ["A", "B"] as const) {
      this.livingViews[s]?.setReducedMotion(flag);
      this.bossViews[s]?.setReducedMotion(flag);
      this.wardFx[s]?.setReducedMotion(flag);
      this.ringFx[s]?.setReducedMotion(flag);
      this.weaponFx[s]?.setReducedMotion(flag);
      this.realmFx[s]?.setReducedMotion(flag);
    }
  }

  setColorblind(flag: boolean): void {
    if (this.colorblind === flag) return;
    this.colorblind = flag;
    for (const s of ["A", "B"] as const) {
      this.livingViews[s]?.setColorblind(flag);
      this.bossViews[s]?.setColorblind(flag);
      this.wardFx[s]?.setColorblind(flag);
      this.ringFx[s]?.setColorblind(flag);
      this.weaponFx[s]?.setColorblind(flag);
      this.realmFx[s]?.setColorblind(flag);
    }
  }

  setPlaybackSpeed(effectiveSpeed: number): void {
    const next = Number.isFinite(effectiveSpeed) && effectiveSpeed > 1 ? effectiveSpeed : 1;
    if (Math.abs(this.playbackSpeed - next) < 1e-4) return;
    this.playbackSpeed = next;
    for (const s of ["A", "B"] as const) {
      this.weaponFx[s]?.setPlaybackSpeed(next);
    }
  }

  getSideModes(): LivingSideModes { return { A: this.modes.A, B: this.modes.B }; }
  getVisual(side: "A" | "B"): FighterVisual | null { return this.visuals[side]; }
  getWardFx(side: "A" | "B"): WardShellFx | null { return this.wardFx[side]; }
  getRingFx(side: "A" | "B"): FormationRingFx | null { return this.ringFx[side]; }
  getWeaponFx(side: "A" | "B"): FlyingWeaponFx | null { return this.weaponFx[side]; }
  getSocketWorld(side: "A" | "B", socket: LivingSocketName): Vec2 { return this.providers[side].at(socket); }
  getRealTime(): number { return this.realT; }
  getDefeatSettle(side: "A" | "B"): number { return this.defeatSettle[side]; }

  /** Advances independent wall-clock `_realT` (decoupled from 1x/2x/4x speed) & smooth KO settle. */
  advanceWallClock(dtSeconds: number): void {
    const dt = Math.max(dtSeconds, 0);
    if (!this.reducedMotion && dt > 0) this.realT += dt;
    const f = this.lastFrame;
    if (f !== null) {
      this.defeatSettle.A = stepDefeatSettle(this.defeatSettle.A, f.poseA.kind === "ko", dt, this.reducedMotion);
      this.defeatSettle.B = stepDefeatSettle(this.defeatSettle.B, f.poseB.kind === "ko", dt, this.reducedMotion);
    }
    for (const s of ["A", "B"] as const) {
      this.livingViews[s]?.setRealTime(this.realT);
      this.livingViews[s]?.setDefeatSettle(this.defeatSettle[s]);
      this.bossViews[s]?.setRealTime(this.realT);
      this.bossViews[s]?.setDefeatSettle(this.defeatSettle[s]);
      this.realmFx[s]?.setTime(this.realT);
    }
  }

  mount(scene: THREE.Scene): void {
    this.disposed = false;
    scene.add(this.group);
    this.ensureRegistryAsync();
    void this.rebuild();
  }

  setPlayback(playback: FightPlaybackView | null, recipes: VfxRecipesBundle | null): void {
    // A new fight starts with bare floors; the same fight applied twice keeps the rings its caller already set.
    if (playback !== this.playback) this.diagrams = { A: {}, B: {} };
    this.playback = playback;
    this.recipes = recipes;
    this.defeatSettle = { A: 0, B: 0 };
    this.lastWardSig = { A: "", B: "" };
    this.lastWardInput = { A: "", B: "" };
    this.ensureRegistryAsync();
    void this.rebuild();
  }

  updateViewport(vp: StageViewportInput): void {
    this.viewport = vp;
    this.applyStageMetrics();
  }

  /** Syncs fighters, D1 FX, boss phase, KO settle, and flying weapons to `frame`. */
  syncFrame(frame: FightFrameState): void {
    const scrubbedBack = frame.tMs + 1 < this.lastTMs;
    this.lastTMs = frame.tMs;
    this.lastFrame = frame;
    const combatT = frame.tMs / 1000;
    const flashAllowed = frame.flashAdmitted !== false && !this.reducedMotion;

    for (const s of ["A", "B"] as const) {
      const pose = s === "A" ? frame.poseA : frame.poseB;
      const t01 = s === "A" ? frame.poseAT01 : frame.poseBT01;
      const hp = s === "A" ? frame.sideAHp : frame.sideBHp;
      const qi = s === "A" ? frame.sideAQi : frame.sideBQi;
      const ward = s === "A" ? frame.sideAWard : frame.sideBWard;
      const defeated = pose.kind === "ko";

      if (!defeated) this.defeatSettle[s] = 0;
      else if (this.reducedMotion || scrubbedBack) this.defeatSettle[s] = 1;
      else if (this.defeatSettle[s] <= 0) this.defeatSettle[s] = 0.08;
      const settle = this.defeatSettle[s];
      const smoothSettle = settle * settle * (3 - 2 * settle);

      const lv = this.livingViews[s];
      if (lv !== null) {
        lv.setDefeatSettle(settle);
        lv.setVitals(hp, qi, defeated);
        lv.setBodyStatuses(extractBodyStatusStrengths(frame.statuses, s));
        lv.setRealTime(this.realT);
        lv.pose(pose, t01);
      }
      const bv = this.bossViews[s];
      if (bv !== null) {
        bv.setDefeatSettle(settle);
        bv.setVitals(hp, qi, defeated);
        bv.setRealTime(this.realT);
        bv.pose(pose, t01);
      }
      const fc = this.fallbackCards[s];
      if (fc !== null) {
        fc.pose(pose, t01);
        if (s === "B" && this.fallbackBossLook !== null && this.fighterScope !== null) {
          const phase: 1 | 2 = hp <= 0.5 ? 2 : 1;
          if (this.fallbackBossLook.phase !== phase) {
            this.fallbackBossLook = { ...this.fallbackBossLook, phase };
            void fc.swapPortrait(this.fallbackBossLook, this.fighterScope).then(() => {
              if (!this.disposed) this.onRenderNeeded?.();
            });
          }
        }
      }

      const rfx = this.realmFx[s];
      if (rfx !== null) {
        rfx.setQiShare(qi * (1 - smoothSettle));
        rfx.setOpacity(1 - 0.88 * smoothSettle);
        rfx.setTime(this.realT);
      }
      const ring = this.ringFx[s];
      if (ring !== null) {
        ring.setOpacity(1 - 0.88 * smoothSettle);
        ring.setFireEvents(collectRingFireEvents(this.playback, s, frame.tMs, ring.getDiagramNodes()));
        ring.setTime(combatT, (0.25 + 0.55 * qi) * (1 - smoothSettle), this.realT);
      }
      this.syncWardForSide(s, ward, combatT, flashAllowed);
      this.syncFlyingWeaponForSide(s, frame, combatT);
    }
  }

  /** Rebuilds all GPU resources (called on style swap, new playback, or WebGL context restore). */
  async rebuild(): Promise<void> {
    this.loadToken += 1;
    const token = this.loadToken;
    this.teardownFighterScope();
    if (this.disposed) return;

    const scope = new ResourceScope();
    this.fighterScope = scope;
    const isTrib = isTribulationPlayback(this.playback);
    const phaseB: 1 | 2 = (this.lastFrame?.sideBHp ?? 1) <= 0.5 ? 2 : 1;
    const lookA = buildFighterLookFromDto(this.playback?.side_a as ExtendedFighterLookDto | undefined, "A", false, 1);
    const lookB = buildFighterLookFromDto(this.playback?.side_b as ExtendedFighterLookDto | undefined, "B", isTrib, phaseB);
    this.sideLooks = { A: lookA, B: lookB };

    const prevModes: LivingSideModes = { A: this.modes.A, B: this.modes.B };
    const duel = resolveDuelStyle(this.registry, lookA, lookB, normalizeFighterStyleName(this.styleSetting));
    this.duelStyle = duel.style;
    const loadTasks: Promise<void>[] = [];
    for (const [side, look] of [["A", lookA], ["B", lookB]] as const) {
      loadTasks.push(this.mountSide(side, look, duel.figures[side], scope, token));
    }
    this.applyStageMetrics();
    if (prevModes.A !== this.modes.A || prevModes.B !== this.modes.B) {
      this.onSideModesChangedCb?.(this.getSideModes());
    }
    if (this.lastFrame !== null) this.syncFrame(this.lastFrame);

    await Promise.all(loadTasks);
    if (this.disposed || this.loadToken !== token) {
      if (this.fighterScope === scope) this.teardownFighterScope();
      else scope.dispose();
      return;
    }
    this.onRenderNeeded?.();
  }

  dispose(): void {
    this.disposed = true;
    this.loadToken += 1;
    this.teardownFighterScope();
    this.group.removeFromParent();
  }

  private ensureRegistryAsync(): void {
    if (this.registry !== null || this.registryRequested || typeof fetch !== "function") return;
    this.registryRequested = true;
    void getSharedFighterRegistry().then((reg) => {
      if (this.disposed) { this.registryRequested = false; return; }
      if (this.registry !== null) return;
      if (reg.isLoaded()) {
        this.registry = reg;
        if (this.playback !== null) void this.rebuild();
      } else {
        this.registryRequested = false;
      }
    });
  }

  private async mountSide(
    side: "A" | "B",
    look: FighterLook,
    figure: DuelFigure | null,
    scope: ResourceScope,
    token: number,
  ): Promise<void> {
    if (figure === null) {
      await this.mountFallbackSide(side, look, scope);
      return;
    }
    const elem: CanonicalElement = normalizeLivingElement(look.element);
    const common = { side, colorblind: this.colorblind, reducedMotion: this.reducedMotion, onTextureReady: () => this.onRenderNeeded?.() };
    let view: BossFighterVisual | LivingFighterVisual;
    if (figure.kind === "boss") {
      const bv = new BossFighterVisual({ ...common, entry: figure.entry });
      this.bossViews[side] = bv; this.providers[side].bindBoss(bv);
      view = bv;
    } else {
      const style = this.duelStyle === "chibi" ? "chibi" : "painted";
      const lv = new LivingFighterVisual({ ...common, entry: figure.entry, style, designHeight: this.registry?.getDesignHeight(style) ?? DEFAULT_DESIGN_HEIGHTS[style] });
      this.livingViews[side] = lv; this.providers[side].bindLiving(lv);
      view = lv;
    }
    this.visuals[side] = view; this.modes[side] = figure.kind;
    this.group.add(view.group);
    this.mountLivingD1Fx(side, look, elem, scope, figure.kind === "living");
    await view.load(look, scope);
    // The other side may already have demoted the duel while this picture was loading.
    if (this.disposed || this.loadToken !== token || this.visuals[side] !== view) return;
    if (view.didLoadFail()) await this.demoteDuelToPortraits(token);
  }

  /** One missing picture moves BOTH sides to portrait cards: a cutout never faces a framed card (`RC-098`). */
  private async demoteDuelToPortraits(token: number): Promise<void> {
    this.duelStyle = "portrait";
    this.teardownFighterScope();
    const scope = new ResourceScope();
    this.fighterScope = scope;
    const tasks: Promise<void>[] = [];
    for (const side of ["A", "B"] as const) {
      const look = this.sideLooks[side];
      if (look === null) continue;
      tasks.push(this.mountFallbackSide(side, look, scope));
    }
    this.applyStageMetrics();
    if (this.lastFrame !== null) this.syncFrame(this.lastFrame);
    this.onSideModesChangedCb?.(this.getSideModes());
    this.onRenderNeeded?.();
    await Promise.all(tasks);
    if (!this.disposed && this.loadToken === token) this.onRenderNeeded?.();
  }

  private async mountFallbackSide(
    side: "A" | "B",
    look: FighterLook,
    scope: ResourceScope,
  ): Promise<void> {
    const sideIdx: 0 | 1 = side === "A" ? 0 : 1;
    const basePos: Vec2 = { x: side === "A" ? -this.viewport.flankOffsetX : this.viewport.flankOffsetX, y: this.viewport.sideBaseY };
    const card = new PortraitCardVisual(basePos, 0.25);
    card.setBaseLayout(basePos, this.viewport.cardScale);
    this.fallbackCards[side] = card;
    this.visuals[side] = card;
    this.modes[side] = "fallback";
    if (side === "B" && look.kind === "tribulation") this.fallbackBossLook = look;
    this.providers[side].bindFallback(card, sideIdx, false, computeStageWorldMetrics(this.viewport).worldPerPx);
    this.group.add(card.group);
    await card.load(look, scope);
  }

  private mountLivingD1Fx(
    side: "A" | "B",
    look: FighterLook,
    elem: CanonicalElement,
    scope: ResourceScope,
    mountRealm: boolean,
  ): void {
    const prov = this.providers[side];
    if (mountRealm) {
      const roots = look.rootElements !== undefined && look.rootElements.length > 0
        ? parseRootElements(look.rootElements) : [elem];
      const rfx = new RealmPresenceFx(scope, prov, look.realmIndex, roots, this.colorblind);
      rfx.setReducedMotion(this.reducedMotion);
      rfx.setTime(this.realT);
      this.realmFx[side] = rfx;
      this.group.add(rfx.group);
    }
    if (mountRealm) this.mountRing(side, scope);

    const wfx = new WardShellFx(scope, prov, this.colorblind);
    wfx.setReducedMotion(this.reducedMotion);
    this.wardFx[side] = wfx;
    this.group.add(wfx.group);

    if (mountRealm) {
      const fwx = new FlyingWeaponFx(scope);
      fwx.setReducedMotion(this.reducedMotion);
      this.weaponFx[side] = fwx;
      this.group.add(fwx.group);
    }
  }

  private resolveDiagram(side: "A" | "B"): FormationDiagramData {
    const look = this.sideLooks[side];
    return {
      nodes: look?.formationNodes ?? this.diagrams[side].nodes,
      links: look?.formationLinks ?? this.diagrams[side].links,
      figure: look?.formationFigures ?? this.diagrams[side].figure,
    };
  }

  /** Mounts the cultivator's floor ring. Storms and beasts lay no formation, so they never get one (`RC24-093`). */
  private mountRing(side: "A" | "B", scope: ResourceScope): void {
    const look = this.sideLooks[side];
    const diag = this.resolveDiagram(side);
    const prov = this.providers[side];
    const m = computeStageWorldMetrics(this.viewport);
    const ring = new FormationRingFx(scope, diag, DEFAULT_FORMATION_RING_RADIUS, normalizeLivingElement(look?.element ?? ""), this.colorblind);
    ring.setCameraDist(this.viewport.cameraDist);
    ring.bindSocket(prov, DEFAULT_FORMATION_RING_RADIUS * m.stageScale);
    ring.setReducedMotion(this.reducedMotion);
    this.ringFx[side] = ring;
    this.group.add(ring.group);
  }

  private applyStageMetrics(): void {
    const m = computeStageWorldMetrics(this.viewport);
    const cameraDist = this.viewport.cameraDist;
    for (const side of ["A", "B"] as const) {
      const metrics: LivingStageMetrics = {
        footX: side === "A" ? m.footXA : m.footXB,
        groundY: m.groundY,
        topY: m.topY,
        stageScale: m.stageScale,
        worldPerPx: m.worldPerPx,
        cameraDist,
      };
      this.livingViews[side]?.setStageMetrics(metrics);
      this.bossViews[side]?.setStageMetrics(metrics);
      this.fallbackCards[side]?.setBaseLayout(
        { x: side === "A" ? -this.viewport.flankOffsetX : this.viewport.flankOffsetX, y: this.viewport.sideBaseY },
        this.viewport.cardScale,
      );
      this.providers[side].setFallbackWorldPerPx(m.worldPerPx);
      this.providers[side].setFallbackCameraDist(cameraDist);
      this.ringFx[side]?.setCameraDist(cameraDist);
      this.ringFx[side]?.bindSocket(this.providers[side], DEFAULT_FORMATION_RING_RADIUS * m.stageScale);
      this.wardFx[side]?.setCameraDist(cameraDist);
      this.wardFx[side]?.bindProvider(this.providers[side]);
      this.realmFx[side]?.setCameraDist(cameraDist);
      this.realmFx[side]?.bindProvider(this.providers[side]);
      this.weaponFx[side]?.setCameraDist(cameraDist);
    }
  }

  private syncWardForSide(side: "A" | "B", ward: WardVisualState, combatT: number, flashAllowed: boolean): void {
    const wfx = this.wardFx[side];
    if (wfx === null) return;
    // Playback, recipes and looks only change through `setPlayback` / `rebuild`, which clear this key.
    const input = `${combatT}|${ward.active}|${ward.ratio}|${ward.style}|${ward.absorbPulse}|${ward.rippleProgress}|${ward.shatterProgress}`;
    if (input !== this.lastWardInput[side]) {
      this.lastWardInput[side] = input;
      const look = this.sideLooks[side];
      const configs = buildWardShellConfigs({
        playback: this.playback, recipes: this.recipes, side, combatT, ward,
        isTribulation: isTribulationPlayback(this.playback),
        element: look?.element ?? (side === "A" ? "metal" : "fire"),
        styleHint: look?.wardStyleHint ?? null,
      });
      const sig = configs.map((c) => (c === null ? "-" :
        `${c.look}|${c.hpRatio.toFixed(2)}|${c.raisedAt}|${c.struckAt}|${c.brokenAt}`)).join("/");
      if (sig !== this.lastWardSig[side]) {
        this.lastWardSig[side] = sig;
        wfx.setWards(configs);
      }
    }
    wfx.setFlashAllowed(flashAllowed);
    wfx.setRippleGain(wardRippleGain(flashAllowed, ward.absorbPulse));
    wfx.setTime(combatT, this.realT);
  }

  private syncFlyingWeaponForSide(side: "A" | "B", frame: FightFrameState, combatT: number): void {
    const fwx = this.weaponFx[side];
    if (fwx === null || this.modes[side] !== "living") return;
    const foe: "A" | "B" = side === "A" ? "B" : "A";
    const rows = this.playback?.log_rows ?? [];
    const fallbackElem = side === "A" ? (this.playback?.side_a.element ?? "hoa") : (this.playback?.side_b.element ?? "hoa");
    let launchT = -100;
    let elem = fallbackElem;
    for (const row of rows) {
      if (row.t_ms > frame.tMs + 140) break;
      if ((row.side === "B" ? "B" : "A") !== side) continue;
      if (row.kind !== "art" && row.kind !== "hit") continue;
      const rec = lookupVfxRecipe(this.recipes, row.vfx_recipe_key ?? row.name);
      if (rec !== null && isBladeArchetype(rec.archetype)) {
        launchT = row.t_ms / 1000;
        elem = rec.element || fallbackElem;
      }
    }
    const localT = combatT - launchT;
    if (launchT >= 0 && localT >= -0.14 && localT <= 1.06) {
      if (!fwx.isWeaponAirborne()) {
        fwx.setup(this.providers[side], this.providers[foe], {
          element: elem, colorblind: this.colorblind, reducedMotion: this.reducedMotion,
          playbackSpeed: this.playbackSpeed, flashAllowed: frame.flashAdmitted !== false,
          poiseDuration: 0.14, flyDuration: 0.42, lingerDuration: 0.10, returnDuration: 0.52,
        });
      } else if (fwx.isProceduralBlade() && this.providers[side].hasOpenHandTexture()) {
        fwx.refreshWeaponTexture();
      }
      fwx.setElement(elem, this.colorblind);
      fwx.setPlaybackSpeed(this.playbackSpeed);
      fwx.setFlashAllowed(frame.flashAdmitted !== false);
      fwx.setTime(localT);
    } else {
      fwx.setTime(-10);
    }
  }

  private teardownSide(s: "A" | "B"): void {
    for (const fx of [this.weaponFx[s], this.wardFx[s], this.ringFx[s], this.realmFx[s]]) {
      fx?.group.removeFromParent(); fx?.dispose();
    }
    for (const vis of [this.livingViews[s], this.bossViews[s], this.fallbackCards[s]]) {
      vis?.group.removeFromParent(); vis?.dispose();
    }
    this.visuals[s] = null; this.livingViews[s] = null; this.bossViews[s] = null; this.fallbackCards[s] = null;
    this.wardFx[s] = null; this.ringFx[s] = null; this.weaponFx[s] = null; this.realmFx[s] = null;
    this.lastWardSig[s] = "";
    this.lastWardInput[s] = "";
    this.providers[s].clear();
  }

  private teardownFighterScope(): void {
    for (const s of ["A", "B"] as const) this.teardownSide(s);
    this.fallbackBossLook = null;
    this.group.clear();
    this.fighterScope?.dispose();
    this.fighterScope = null;
  }
}
