/**
 * `GodModeDrawer` guard & chrome helpers (`T-075`): Cancel-first Sandbox confirm, collision-free branch saves,
 * a synchronous in-flight lock, per-tab banners, the busy spinner and the drawer's docking.
 *
 * Named exports only so `overlay_registry.ts` skips this module.
 */

import { useCallback, useEffect, useLayoutEffect, useRef, useState, type CSSProperties, type RefObject } from "react";
import type { Command, GodModeStateView, WireReply } from "@ttd/bridge-types";
import {
  computeGodDrawerDock,
  computeGodDrawerLift,
  publishGodDrawerOpen,
  useObserverDock,
} from "../hud/observer_dock_store.js";
import { formatSeason, uiText, type UiLang, type WindowCommandResult } from "../components/index.js";
import { isImeComposingEvent, isTextInputActive } from "../input/input_guards.js";
import { useActiveFullScreenKind } from "../shell/WindowHostFooterContext.js";
import { GOD_TABS, type GodDrawerTabId } from "./god_mode_catalog.js";
import {
  MEMORY_SLOT_STORE,
  isDesktopIpcAvailable,
  listPersistedSlots,
  saveNamedSlotFromHost,
} from "./game_menu_storage.js";

const BRANCH_SLOT_RE = /^branch_y(-?\d+)_s(\d+)_(\d+)$/i;

/** First free `branch_y{yr}_s{sn}_{seq}` id (`sn` is 1..4), one past the highest sequence of that season. */
export function nextBranchSlotId(year: number, season: number, existingIds: Iterable<string>): string {
  const yr = Math.trunc(year);
  const sn = Math.trunc(season) + 1;
  let highest = 0;
  for (const id of existingIds) {
    const match = BRANCH_SLOT_RE.exec(id.trim());
    if (match === null || Number(match[1]) !== yr || Number(match[2]) !== sn) continue;
    highest = Math.max(highest, Number(match[3]));
  }
  return `branch_y${yr}_s${sn}_${highest + 1}`;
}

/** Saves the live world as a new branch and stores its bytes, never replacing an earlier branch. */
export async function saveDivineBranch(opts: {
  readonly lang: UiLang;
  readonly year: number;
  readonly season: number;
  readonly hostSlotIds: readonly string[];
  readonly seed: string;
  readonly post: (command: Command) => Promise<WireReply>;
}): Promise<WindowCommandResult> {
  const { lang, year, season, post } = opts;
  try {
    const persisted = await listPersistedSlots();
    const taken = [...opts.hostSlotIds, ...persisted.map((s) => s.slot_id)];
    if (!isDesktopIpcAvailable()) taken.push(...MEMORY_SLOT_STORE.keys());
    const slotId = nextBranchSlotId(year, season, taken);
    const seq = slotId.slice(slotId.lastIndexOf("_") + 1);
    const seasonName = formatSeason(season, lang);
    const label = uiText(
      lang,
      `Divine Branch #${seq} · Y${year} ${seasonName}`,
      `Nhánh Thiên Đạo #${seq} · N${year} ${seasonName}`,
      `天道分支 #${seq} · 第${year}年${seasonName}`,
    );
    let hostError: WindowCommandResult | null = null;
    const ok = await saveNamedSlotFromHost(
      async (sid, lbl) => {
        const reply = await post({ kind: "save_to_slot", slot_id: sid, label: lbl });
        if (reply.kind === "error") hostError = { ok: false, message: reply.error.message, errorCode: reply.error.code };
        else if (reply.kind === "sim_fault") hostError = { ok: false, message: reply.reason, errorCode: "sim_fault" };
        return reply.kind === "save_snapshot" ? { kind: reply.kind, ttd2_base64: reply.ttd2_base64 } : { kind: reply.kind };
      },
      slotId, label, year, season, opts.seed,
      (sid) => post({ kind: "delete_save_slot", slot_id: sid }),
    );
    if (hostError !== null) return hostError;
    if (!ok) {
      return {
        ok: false,
        message: uiText(lang, `Could not store branch ${slotId}.`, `Không thể lưu nhánh ${slotId}.`, `无法保存分支 ${slotId}。`),
        errorCode: "persist_failed",
      };
    }
    return {
      ok: true,
      message: uiText(lang, `Branch saved: ${label} (${slotId})`, `Đã lưu nhánh: ${label} (${slotId})`, `分支已保存：${label}（${slotId}）`),
      errorCode: null,
    };
  } catch (err: unknown) {
    return { ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "save_failed" };
  }
}

/**
 * Single-flight lock for decree dispatch. The ref closes in the same tick as the first click, before React can
 * disable the button, so a double-click sends one command.
 */
export function useGodActionLock(): {
  readonly busyCmd: boolean;
  readonly runLocked: (job: () => Promise<void>) => Promise<void>;
} {
  const inFlightRef = useRef(false);
  const [busyCmd, setBusyCmd] = useState(false);
  const runLocked = useCallback(async (job: () => Promise<void>): Promise<void> => {
    if (inFlightRef.current) return;
    inFlightRef.current = true;
    setBusyCmd(true);
    try {
      await job();
    } finally {
      inFlightRef.current = false;
      setBusyCmd(false);
    }
  }, []);
  return { busyCmd, runLocked };
}

export interface GodTabBannerMeta {
  readonly banner: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}

/** Banner art & title for every drawer tab, including `incarnate` and `ripples`, which have no op catalog. */
export function resolveGodTabBanner(tab: GodDrawerTabId): GodTabBannerMeta {
  if (tab === "incarnate") {
    return { banner: "/assets/art/ui_banners/arc_hermit_inheritance.png", en: "Incarnate a Vessel", vi: "Nhập Thể Giáng Thế", zh: "附身降世" };
  }
  if (tab === "ripples") {
    return { banner: "/assets/art/ui_banners/tribulation_storm.png", en: "Ripples of Fate", vi: "Gợn Sóng Nhân Quả", zh: "因果涟漪" };
  }
  return GOD_TABS.find((t) => t.id === tab) ?? GOD_TABS[0]!;
}

function prefersReducedMotion(): boolean {
  if (typeof document === "undefined") return true;
  return (
    document.documentElement.getAttribute("data-reduced-motion") === "true" ||
    window.matchMedia("(prefers-reduced-motion: reduce)").matches
  );
}

/** Brass ring spinner; stays still under reduced motion. */
export function GodBusySpinner({ size = 14 }: { readonly size?: number }) {
  const ref = useRef<SVGSVGElement | null>(null);
  useEffect(() => {
    if (ref.current === null || prefersReducedMotion()) return undefined;
    const anim = ref.current.animate(
      [{ transform: "rotate(0deg)" }, { transform: "rotate(360deg)" }],
      { duration: 900, iterations: Number.POSITIVE_INFINITY },
    );
    return () => anim.cancel();
  }, []);
  return (
    <svg ref={ref} width={size} height={size} viewBox="0 0 16 16" aria-hidden="true" style={{ flexShrink: 0 }}>
      <circle cx={8} cy={8} r={6} fill="none" stroke="var(--ttd-brass-line)" strokeWidth={2} />
      <path d="M8 2a6 6 0 0 1 6 6" fill="none" stroke="var(--ttd-gold-tab)" strokeWidth={2} strokeLinecap="round" />
    </svg>
  );
}

export function GodModeTabBanner({
  lang,
  activeTab,
  data,
  rippleCount,
  busyCmd,
}: {
  readonly lang: UiLang;
  readonly activeTab: GodDrawerTabId;
  readonly data: Pick<GodModeStateView, "supported_ops" | "story_seeds"> | null;
  readonly rippleCount: number;
  readonly busyCmd: boolean;
}) {
  const meta = resolveGodTabBanner(activeTab);
  const detail =
    activeTab === "incarnate"
      ? uiText(lang, "Possess or detach", "Nhập thể hoặc tách", "附身或脱离")
      : activeTab === "ripples"
        ? uiText(lang, `${rippleCount} recorded`, `${rippleCount} đã ghi`, `已录 ${rippleCount} 道`)
        : data === null
          ? ""
          : uiText(
              lang,
              `${data.supported_ops.length} decrees · ${data.story_seeds.length} seeds`,
              `${data.supported_ops.length} sắc lệnh · ${data.story_seeds.length} mầm truyện`,
              `${data.supported_ops.length} 道敕令 · ${data.story_seeds.length} 个剧情种子`,
            );
  return (
    <div data-testid={`god-banner-${activeTab}`} style={{ position: "relative", height: 68, flexShrink: 0, overflow: "hidden", borderBottom: "1px solid var(--ttd-brass-bright)" }}>
      <img src={meta.banner} alt="" style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 35%", display: "block" }} />
      <div style={{ position: "absolute", inset: 0, background: "linear-gradient(180deg, transparent 15%, var(--ttd-lacquer-translucent) 96%)" }} />
      {busyCmd && (
        <div
          role="status"
          data-testid="god-busy-spinner"
          style={{ position: "absolute", top: 6, right: 8, display: "inline-flex", alignItems: "center", gap: 6, padding: "2px 8px", borderRadius: 2, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-lacquer-header)", color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 600 }}
        >
          <GodBusySpinner />
          <span>{uiText(lang, "Enacting...", "Đang thi hành...", "正在施行...")}</span>
        </div>
      )}
      <div style={{ position: "absolute", left: 10, right: 10, bottom: 5, display: "flex", justifyContent: "space-between", alignItems: "baseline", gap: 8, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)" }}>
        <strong>{uiText(lang, meta.en, meta.vi, meta.zh)}</strong>
        <span>{detail}</span>
      </div>
    </div>
  );
}

/**
 * Surfaces stacked above the drawer (z 70), which own `Escape` while open. `isCoveredByHigherSurface()` cannot
 * serve here: it also counts the drawer this confirm lives in.
 */
const ABOVE_GOD_DRAWER_SELECTOR = [
  "tooltip-layer", "settings-modal", "overlay-map_context", "overlay-observer_journal", "overlay-perk_picker",
  "overlay-event_modal", "overlay-material_picker", "overlay-title_new_game", "overlay-game_menu",
].map((id) => `[data-testid="${id}"]`).join(", ");

/** Cancel-first confirm for the one-way switch into Sandbox mode. */
export function GodModeSandboxConfirm({
  lang,
  busyCmd,
  onCancel,
  onConfirm,
}: {
  readonly lang: UiLang;
  readonly busyCmd: boolean;
  readonly onCancel: () => void;
  readonly onConfirm: () => void;
}) {
  // On the window, so Escape still cancels after focus has left the card.
  useEffect(() => {
    const onEsc = (ev: KeyboardEvent): void => {
      if (ev.key !== "Escape" || ev.defaultPrevented) return;
      if (isImeComposingEvent(ev) || isTextInputActive(ev) || document.querySelector(ABOVE_GOD_DRAWER_SELECTOR) !== null) return;
      ev.preventDefault();
      ev.stopPropagation();
      onCancel();
    };
    window.addEventListener("keydown", onEsc, { capture: true });
    return () => window.removeEventListener("keydown", onEsc, { capture: true });
  }, [onCancel]);
  const lines = [
    uiText(lang, "This playthrough becomes a Sandbox run. It cannot be switched back.", "Ván chơi này trở thành ván Sandbox và không thể chuyển lại.", "本局将转为沙盒局，且无法恢复。"),
    uiText(lang, "Mortal playthrough achievements are permanently disabled for this run.", "Thành tựu phàm trần sẽ bị tắt vĩnh viễn cho ván chơi này.", "本局凡人成就将被永久禁用。"),
    uiText(lang, "Use Branch Save first to keep an untouched copy.", "Hãy dùng Lưu Nhánh trước để giữ một bản nguyên vẹn.", "可先使用“分支存档”保留一份原始存档。"),
  ];
  return (
    <div
      role="alertdialog"
      aria-label={uiText(lang, "Enable Sandbox Mode?", "Bật Sandbox?", "开启沙盒模式？")}
      data-testid="god-sandbox-confirm"
      onKeyDown={(ev) => {
        if (ev.key !== "Escape") return;
        ev.preventDefault();
        ev.stopPropagation();
        onCancel();
      }}
      style={{ padding: 8, borderRadius: 2, border: "1.5px solid var(--ttd-cinnabar)", backgroundColor: "var(--ttd-parchment-card)", color: "var(--ttd-ink-dark)", display: "flex", flexDirection: "column", gap: 5, fontSize: "var(--ttd-text-xs)", flexShrink: 0 }}
    >
      <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
        <img src="/assets/icons/ui/seal_sandbox.png" alt="" width={16} height={16} />
        <strong style={{ color: "var(--ttd-cinnabar)" }}>{uiText(lang, "Enable Sandbox Mode?", "Bật Sandbox?", "开启沙盒模式？")}</strong>
      </div>
      {lines.map((line) => <div key={line} style={{ lineHeight: 1.35 }}>{line}</div>)}
      <div style={{ display: "flex", justifyContent: "flex-end", gap: 6, marginTop: 2 }}>
        <button type="button" className="ttd-wood-btn" autoFocus disabled={busyCmd} data-testid="btn-god-sandbox-cancel" onClick={onCancel}>
          {uiText(lang, "Cancel", "Hủy", "取消")}
        </button>
        <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busyCmd} data-testid="btn-god-sandbox-confirm" onClick={onConfirm}>
          {uiText(lang, "Enable Sandbox", "Bật Sandbox", "开启沙盒")}
        </button>
      </div>
    </div>
  );
}

/** Position overrides keeping the drawer clear of Fighter B, the World Pulse dock and the bottom toolbar. */
export function useGodDrawerDockStyle(observerMode: boolean): {
  readonly side: "left" | "right";
  readonly style: CSSProperties;
  readonly ref: RefObject<HTMLElement | null>;
} {
  const ref = useRef<HTMLElement | null>(null);
  const [liftPx, setLiftPx] = useState<number | null>(null);
  const { pulseLeftPx } = useObserverDock();
  const fightOpen = useActiveFullScreenKind() === "fight";
  const [viewportWidth, setViewportWidth] = useState(() => (typeof window === "undefined" ? 1920 : window.innerWidth));
  useEffect(() => {
    const onResize = (): void => setViewportWidth(window.innerWidth);
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);
  useEffect(() => {
    publishGodDrawerOpen(true);
    return () => publishGodDrawerOpen(false);
  }, []);
  const dock = computeGodDrawerDock({ viewportWidth, observerMode, fightOpen, pulseLeftPx });
  // No dependency list: the toolbar changes width with its lens row and the drawer moves with the pulse dock.
  useLayoutEffect(() => {
    const bar = document.querySelector(`[data-testid="${fightOpen ? "fight-playback-bar" : "map-bottom-bar"}"]`);
    const own = ref.current?.getBoundingClientRect();
    if (own !== undefined) setLiftPx(bar === null ? null : computeGodDrawerLift(own, bar.getBoundingClientRect(), window.innerHeight));
  });
  const lift = (observerMode || fightOpen) && liftPx !== null ? { bottom: liftPx } : {};
  return {
    ref,
    side: dock.side,
    style: dock.side === "left" ? { left: dock.offset, right: "auto", ...lift } : { right: dock.offset, ...lift },
  };
}
