/**
 * Unified FIFO mutation queue & reconnect coordinator extracted from `use_world_session.ts`.
 *
 * Ensures ALL session mutations (`postCommand`, `updateFrontend`, `patchSettings`,
 * `importY200`, `advanceSeason`) execute strictly FIFO through one serialized channel,
 * pause deterministically while an Electron post-crash reconnect is in flight, and
 * ignore stale overlapping reconnect completions via a monotonic generation counter
 * (`RC608-P1-02`, `RC608-P1-10`, `RC608-P3-05`).
 */

import type { FrontendBlock, Locale, SettingsPatch, TooltipView, WireRequest } from "@ttd/bridge-types";
import type { ElectronGameClient } from "../../client/electron_client.js";
import type { PortGameClient, SimErrorWithDomain } from "../../client/port_protocol.js";
import { PSEUDO_LOCALE, trUiText, type SupportedUiLocale } from "../../l10n/index.js";
import { reportMutationFailure } from "../components/mutation_feedback.js";
import {
  applyDisplayPrefsToDocument,
  buildSettingsReplayPatch,
  loadPersistedSettings,
} from "../settings/settings_helpers.js";
import {
  applyFrontendDirtyKeys,
  assertWireReplyOk,
  computeFrontendDirtyKeys,
  mergeFrontendPatch,
} from "../shell/session_ops.js";
import {
  ensureSharedGameDataLoaded,
  invalidateSharedGameData,
  makeWireEnvelope,
  markSharedWorldLoaded,
  mergeSettingsPatch,
  parseWireReply,
  toWireLocale,
} from "../shell/shared_session.js";

/** Replays persisted player settings + OS locale fallback onto a live simulation client (`IC-W14-M1-01`). */
export async function replayPersistedSettingsToClient(
  target: PortGameClient,
  isCancelled?: () => boolean,
): Promise<void> {
  const loaded = await loadPersistedSettings();
  if (isCancelled?.() === true) return;
  applyDisplayPrefsToDocument(loaded.data);
  const patch = buildSettingsReplayPatch(loaded);
  const loc = toWireLocale(patch.locale ?? "en");
  const res = await target.post(
    makeWireEnvelope({ kind: "command", command: { kind: "update_settings", settings: patch }, locale: loc }, loc),
  );
  if (res.ok) {
    assertWireReplyOk(parseWireReply(res.payloadJson));
  }
}

/** Domain error codes representing pending modal/reward blockers requiring a revision resync (`W22-WEB-P1-02`). */
export const MODAL_BLOCKER_DOMAIN_CODES: ReadonlySet<string> = new Set([
  "event_waiting",
  "mercy_waiting",
  "perk_waiting",
  "life_over",
  "glimpse_waiting",
  "tribulation_reward_waiting",
]);

/** Formats guided blocker message for pending modal & reward blockers (`RC8A-P3-23`, `W22-WEB-P1-02`). */
export function formatPendingRewardBlockerMessage(code: string | undefined, locale: string): string | null {
  if (code === undefined || !MODAL_BLOCKER_DOMAIN_CODES.has(code)) {
    return null;
  }
  const lang: SupportedUiLocale =
    locale === "vi" || locale === "zh_CN" || locale === PSEUDO_LOCALE ? locale : "en";
  switch (code) {
    case "glimpse_waiting":
      return trUiText(
        lang,
        "Dao Way Glimpse awaiting choice — open Dao Do -> The Way.",
        "Đạo Đồ Đốn Ngộ đang chờ chọn — mở Đạo Đồ -> Đạo Lộ.",
        "大道顿悟待抉择——请打开道图 -> 大道。",
      );
    case "tribulation_reward_waiting":
      return trUiText(
        lang,
        "Tribulation reward awaiting choice — open Tribulation.",
        "Thưởng Độ Kiếp đang chờ chọn — mở Độ Kiếp.",
        "渡劫奖励待领取——请打开渡劫界面。",
      );
    case "event_waiting":
      return trUiText(
        lang,
        "Pending event awaiting choice — resolve the event before advancing.",
        "Sự kiện đang chờ lựa chọn — hãy giải quyết sự kiện trước khi sang mùa.",
        "有待决事件尚未处理——请先完成抉择再推进季节。",
      );
    case "mercy_waiting":
      return trUiText(
        lang,
        "Post-fight mercy decision awaiting choice — resolve it before advancing.",
        "Quyết định sau trận đấu đang chờ chọn — hãy xử lý trước khi tiếp tục.",
        "战后处置抉择尚未完成——请先处理再继续推进。",
      );
    case "perk_waiting":
      return trUiText(
        lang,
        "Pending perk awaiting choice — pick a perk before advancing.",
        "Thiên phú đang chờ chọn — hãy chọn thiên phú trước khi sang mùa.",
        "有待选天赋尚未领取——请先选择天赋再推进季节。",
      );
    case "life_over":
      return trUiText(
        lang,
        "This life has ended — choose a successor to continue.",
        "Kiếp này đã khép lại — hãy chọn người kế thừa để tiếp tục.",
        "此生已尽——请选择传人以续道统。",
      );
    default:
      return null;
  }
}

/** Creates an `Error` preserving the transport error `code` so reconnect guards recognize it (`RC8A-P2-03`). */
export function makeTransportError(err: SimErrorWithDomain): Error & { readonly code: string; readonly domainCode?: string } {
  const out = new Error(err.message) as Error & { code: string; domainCode?: string };
  out.code = err.code;
  if (err.domainCode !== undefined) {
    out.domainCode = err.domainCode;
  }
  return out;
}

/** Returns true if an error represents a transient transport rebind/restart whose banner must not clobber recovery state. */
export function isTransientReconnectError(err: unknown): boolean {
  const code =
    typeof err === "object" && err !== null && "code" in err
      ? String((err as SimErrorWithDomain).code)
      : "";
  if (code === "transport_closed") {
    return true;
  }
  const msg = err instanceof Error ? err.message : String(err);
  return msg === "simulation port rebound" || msg === "simulation utility process restarted";
}

interface QueuedEntry {
  readonly run: () => Promise<void>;
  readonly cancel: (err: Error) => void;
}

/**
 * Deterministic FIFO async task queue with pause/resume gating and idle draining
 * for coalesced mutations and crash-recovery reconnects (`RC8A-P1-01`).
 */
export class SessionMutationQueue {
  private readonly items: QueuedEntry[] = [];
  private running = false;
  private paused = false;
  private onIdleCallback: (() => void) | null = null;
  private notifyingIdle = false;

  constructor(onIdle?: () => void) {
    this.onIdleCallback = onIdle ?? null;
  }

  /** Registers or clears a callback invoked strictly after the queue becomes idle (`isRunning === false && pendingCount === 0 && !isPaused`). */
  setOnIdle(cb: (() => void) | null): void {
    this.onIdleCallback = cb;
  }

  get isPaused(): boolean {
    return this.paused;
  }

  get isRunning(): boolean {
    return this.running;
  }

  get pendingCount(): number {
    return this.items.length;
  }

  /** Pauses starting new queued items until `resume()` is called (in-flight item finishes cleanly). */
  pause(): void {
    this.paused = true;
  }

  /** Resumes draining queued items in strict FIFO order (and fires `onIdle` if empty). */
  resume(): void {
    if (!this.paused) {
      return;
    }
    this.paused = false;
    this.pump();
  }

  /** Discards all unexecuted queued mutations cleanly without invoking their `run()` bodies (`RC15-8A-P1-06`). */
  clear(reason = "simulation utility process restarted"): void {
    const dropped = this.items.splice(0, this.items.length);
    const err = makeTransportError({ code: "transport_closed", message: reason });
    for (const item of dropped) {
      item.cancel(err);
    }
  }

  /** Enqueues a mutation task in strict FIFO order and returns its settled promise. */
  enqueue<T>(task: () => Promise<T>): Promise<T> {
    return new Promise<T>((resolve, reject) => {
      this.items.push({
        run: async () => {
          try {
            const out = await task();
            resolve(out);
          } catch (err: unknown) {
            reject(err);
          }
        },
        cancel: (err: Error) => reject(err),
      });
      this.pump();
    });
  }

  private pump(): void {
    if (this.running || this.paused) {
      return;
    }
    const next = this.items.shift();
    if (next === undefined) {
      if (this.onIdleCallback !== null && !this.notifyingIdle) {
        this.notifyingIdle = true;
        try {
          this.onIdleCallback();
        } finally {
          this.notifyingIdle = false;
        }
      }
      return;
    }
    this.running = true;
    void next.run().finally(() => {
      this.running = false;
      this.pump();
    });
  }
}

export interface PendingFrontendEntry {
  readonly next: FrontendBlock;
  readonly base: FrontendBlock | null;
  readonly dirtyKeys?: ReadonlySet<string>;
  readonly lastTouchedKeys?: ReadonlySet<string>;
  readonly message?: string;
}

/** Re-merges a queued frontend delta onto the latest authoritative `FrontendBlock` using explicit `dirtyKeys` (`RC15-8A-P1-04`). */
export function resolveDrainedFrontendBlock(
  queued: PendingFrontendEntry,
  latestFrontend: FrontendBlock | null,
): FrontendBlock {
  if (latestFrontend === null) {
    return queued.next;
  }
  if (queued.dirtyKeys === undefined) {
    return mergeFrontendPatch(latestFrontend, queued.next, queued.base);
  }
  return applyFrontendDirtyKeys(latestFrontend, queued.next, queued.dirtyKeys);
}

/**
 * Accumulates rapid frontend preference updates into one coalesced delta entry (`RC16-8A-P1-01`).
 * Preserves unrelated queued fields when one field reverts to baseline and supports simultaneous
 * revert-A + modify-B as well as explicit `explicitPatchKeys`.
 */
export function coalescePendingFrontend(
  current: PendingFrontendEntry | null,
  incoming: FrontendBlock,
  summaryFrontend: FrontendBlock | null,
  message?: string,
  explicitPatchKeys?: ReadonlySet<string> | readonly string[],
): PendingFrontendEntry {
  const base = current?.base ?? summaryFrontend;
  let changed: Set<string>;
  if (explicitPatchKeys !== undefined) {
    changed = new Set<string>(explicitPatchKeys);
  } else if (current === null) {
    changed = computeFrontendDirtyKeys(base, incoming);
  } else {
    const fromBase = computeFrontendDirtyKeys(base, incoming);
    const fromCurrent = computeFrontendDirtyKeys(current.next, incoming);
    const priorDirty = current.dirtyKeys ?? new Set<string>();
    const carriesPriorDirty = Array.from(priorDirty).some((k) => fromBase.has(k));
    if (carriesPriorDirty) {
      // Caller derived `incoming` from `current.next`: `fromCurrent` captures both reverts and new edits without wiping untouched dirty keys.
      changed = fromCurrent;
    } else if (fromBase.size > 0) {
      // Caller derived `incoming` from stale `base` to mutate unrelated fields: apply only `fromBase`.
      changed = fromBase;
    } else {
      // Caller passed exact `base` (reverting the last-touched field back to baseline without wiping older queued fields).
      const revertScope = current.lastTouchedKeys ?? priorDirty;
      changed = new Set<string>(Array.from(fromCurrent).filter((k) => revertScope.has(k)));
    }
  }
  const dirtyKeys = new Set<string>(current?.dirtyKeys ?? []);
  for (const k of changed) {
    dirtyKeys.add(k);
  }
  const merged = current === null ? incoming : applyFrontendDirtyKeys(current.next, incoming, changed);
  const lastTouchedKeys = changed.size > 0 ? changed : current?.lastTouchedKeys;
  const outMsg = message ?? current?.message;
  return {
    next: merged,
    base,
    dirtyKeys,
    ...(lastTouchedKeys !== undefined ? { lastTouchedKeys } : {}),
    ...(outMsg !== undefined ? { message: outMsg } : {}),
  };
}

/** Accumulates rapid settings patches into one coalesced `SettingsPatch`. */
export function coalescePendingSettings(
  current: SettingsPatch | null,
  incoming: SettingsPatch,
): SettingsPatch {
  return mergeSettingsPatch(current, incoming);
}

export interface ElectronHandlerDeps {
  readonly isCancelled: () => boolean;
  readonly mutationQueue: SessionMutationQueue;
  readonly getReconnectGen: () => number;
  readonly bumpReconnectGen: () => number;
  readonly setReconnecting: (v: boolean) => void;
  readonly resetWorldCaches: () => void;
  readonly bumpRevision: () => void;
  readonly setStatusMessage: (msg: string) => void;
  readonly setErrorMessage: (msg: string | null) => void;
  readonly drainQueuedMutations: () => void;
  readonly getLocale?: () => string;
  readonly replayPersistedSettings?: () => Promise<void>;
}

function toUiLocale(raw: string | undefined): SupportedUiLocale {
  if (raw === "vi" || raw === "zh_CN" || raw === PSEUDO_LOCALE) {
    return raw;
  }
  return "en";
}

/** Wires crash & reconnect lifecycle callbacks on `ElectronGameClient` with monotonic generation guarding. */
export function attachElectronClientHandlers(
  c: ElectronGameClient,
  deps: ElectronHandlerDeps,
): void {
  const tx = (en: string, vi: string, zh: string): string =>
    trUiText(toUiLocale(deps.getLocale?.()), en, vi, zh);

  c.setOnSimCrashed((info) => {
    if (deps.isCancelled()) return;
    const detail = info.error ? ` (${info.error})` : "";
    deps.setErrorMessage(
      tx(
        `Simulation process crashed${detail}. Please reload or restart the game.`,
        `Tiến trình mô phỏng gặp sự cố${detail}. Vui lòng tải lại hoặc khởi động lại trò chơi.`,
        `模拟进程崩溃${detail}。请重新加载或重启游戏。`,
      ),
    );
    deps.setStatusMessage(tx("Simulation crashed", "Mô phỏng gặp sự cố", "模拟已崩溃"));
  });
  c.setOnReconnect((info) => {
    if (deps.isCancelled()) return;
    const myGen = deps.bumpReconnectGen();
    deps.setReconnecting(true);
    deps.mutationQueue.pause();
    invalidateSharedGameData();
    if (info?.restarted) {
      deps.mutationQueue.clear("simulation utility process restarted");
      deps.resetWorldCaches();
    }
    deps.setStatusMessage(
      tx("Reconnecting simulation host...", "Đang kết nối lại máy chủ mô phỏng...", "正在重新连接模拟宿主..."),
    );
    void ensureSharedGameDataLoaded((msg) => {
      if (!deps.isCancelled() && deps.getReconnectGen() === myGen) deps.setStatusMessage(msg);
    })
      .then(async () => {
        if (deps.isCancelled() || deps.getReconnectGen() !== myGen) return;
        if (deps.replayPersistedSettings !== undefined) {
          await deps.replayPersistedSettings().catch((err: unknown) => reportMutationFailure("replay_settings", err));
        }
        if (deps.isCancelled() || deps.getReconnectGen() !== myGen) return;
        if (info?.restarted) {
          if (info.worldRestored) {
            markSharedWorldLoaded(true);
            deps.setErrorMessage(null);
            deps.setStatusMessage(
              tx(
                "Crash recovered (autosave restored)",
                "Đã khôi phục sau sự cố (từ bản lưu tự động)",
                "已从崩溃中恢复（已还原自动存档）",
              ),
            );
            deps.bumpRevision();
          } else {
            markSharedWorldLoaded(false);
            const detail = info.restoreError ? ` (${info.restoreError})` : "";
            deps.setErrorMessage(
              tx(
                `Simulation process crashed and the active world was lost${detail}. Load a save or start a new game.`,
                `Tiến trình mô phỏng gặp sự cố và thế giới hiện tại bị mất${detail}. Hãy tải bản lưu hoặc bắt đầu ván mới.`,
                `模拟进程崩溃，当前世界已丢失${detail}。请读取存档或开始新游戏。`,
              ),
            );
            deps.setStatusMessage(
              tx("World lost — load a save", "Mất thế giới — hãy tải bản lưu", "世界已丢失——请读取存档"),
            );
            deps.bumpRevision();
          }
          return;
        }
        deps.setErrorMessage(null);
        deps.setStatusMessage(
          `${tx("Connected", "Đã kết nối", "已连接")} (${c.transport})`,
        );
        deps.bumpRevision();
      })
      .catch((err: unknown) => {
        if (deps.isCancelled() || deps.getReconnectGen() !== myGen) return;
        if (isTransientReconnectError(err)) return;
        const msg = err instanceof Error ? err.message : String(err);
        deps.setErrorMessage(msg);
        deps.setStatusMessage(tx("Data reload failed", "Tải lại dữ liệu thất bại", "重新加载数据失败"));
      })
      .finally(() => {
        if (deps.getReconnectGen() !== myGen) return;
        deps.setReconnecting(false);
        deps.mutationQueue.resume();
        // If `resume()` started a queued item, `onIdle` will drain once idle; otherwise drain now.
        if (!deps.isCancelled() && !deps.mutationQueue.isRunning) {
          deps.drainQueuedMutations();
        }
      });
  });
}

/** Deduplicated in-flight + bounded-cache tooltip fetch helper (`RC8A-P2-13`). */
export async function fetchTooltipWithDedup(
  client: PortGameClient | null,
  cache: Map<string, TooltipView>,
  inFlight: Map<string, Promise<TooltipView | null>>,
  cacheKey: string,
  key: string,
  wireLocale: Locale,
  storeBounded: (map: Map<string, TooltipView>, k: string, v: TooltipView) => void,
  onResolved?: () => void,
): Promise<TooltipView | null> {
  const cached = cache.get(cacheKey);
  if (cached !== undefined) return cached;
  if (client === null) return null;
  const existing = inFlight.get(cacheKey);
  if (existing !== undefined) {
    const res = await existing;
    if (res !== null) onResolved?.();
    return res;
  }
  let promise: Promise<TooltipView | null> | null = null;
  promise = (async (): Promise<TooltipView | null> => {
    try {
      const req: WireRequest = { kind: "view", view: { kind: "tooltip_detail", key }, locale: wireLocale };
      const res = await client.post(makeWireEnvelope(req, wireLocale));
      if (!res.ok) return null;
      const reply = parseWireReply(res.payloadJson);
      if (reply.kind !== "tooltip_detail") return null;
      if (promise === null || inFlight.get(cacheKey) !== promise) return null;
      storeBounded(cache, cacheKey, reply);
      return reply;
    } catch {
      return null;
    }
  })();
  const pendingPromise = promise;
  inFlight.set(cacheKey, pendingPromise);
  const cleanup = (): void => { if (inFlight.get(cacheKey) === pendingPromise) inFlight.delete(cacheKey); };
  void pendingPromise.then(cleanup, cleanup);
  const resolved = await pendingPromise;
  if (resolved !== null && cache.get(cacheKey) === resolved) onResolved?.();
  return resolved;
}
