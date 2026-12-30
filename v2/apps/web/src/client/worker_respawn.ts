/**
 * Bounded WASM Worker panic/trap respawn controller & session lifecycle wiring (`T-133`).
 *
 * Extracted from `use_world_session.ts` so `use_world_session.ts` stays <= 595 LOC while
 * giving browser WASM sessions the same bounded crash-recovery semantics as Electron.
 */

import { isObjectRecord } from "./port_protocol_helpers.js";
import type { WasmWorkerGameClient } from "./wasm_worker_client.js";
import { PSEUDO_LOCALE, trUiText, type SupportedUiLocale } from "../l10n/index.js";
import { reportMutationFailure } from "../ui/components/mutation_feedback.js";
import {
  isTransientReconnectError,
  type ElectronHandlerDeps,
} from "../ui/hud/session_mutation_queue.js";
import {
  ensureSharedGameDataLoaded,
  invalidateSharedGameData,
  markSharedWorldLoaded,
} from "../ui/shell/shared_session.js";

/** Maximum automatic WASM Worker respawns permitted within one rolling window (matches Electron). */
export const DEFAULT_MAX_WORKER_RESPAWNS = 3;

/** Rolling time window (ms) for bounded automatic WASM Worker respawns. */
export const DEFAULT_RESPAWN_WINDOW_MS = 60_000;

/** Payload emitted when a poisoned or crashed WASM Worker is cleanly respawned. */
export interface WasmWorkerRespawnInfo {
  readonly attempt: number;
  readonly maxRespawns: number;
  readonly reason: string;
}

/** Out-of-band fault frame posted by `wasm_worker.ts` before self-closing on a WASM panic/trap. */
export interface WasmWorkerFaultFrame {
  readonly op: "worker-fault";
  readonly poisoned: true;
  readonly code: "sim_fault";
  readonly message: string;
}

/** Rolling-window rate limiter preventing infinite WASM Worker crash/respawn loops. */
export class WorkerRespawnBudget {
  private readonly maxRespawns: number;
  private readonly windowMs: number;
  private readonly now: () => number;
  private readonly timestamps: number[] = [];

  constructor(options?: {
    readonly maxRespawns?: number;
    readonly windowMs?: number;
    readonly now?: () => number;
  }) {
    const rawMax = options?.maxRespawns ?? DEFAULT_MAX_WORKER_RESPAWNS;
    this.maxRespawns = Number.isFinite(rawMax) ? Math.max(0, Math.floor(rawMax)) : DEFAULT_MAX_WORKER_RESPAWNS;
    const rawWin = options?.windowMs ?? DEFAULT_RESPAWN_WINDOW_MS;
    this.windowMs = Number.isFinite(rawWin) && rawWin > 0 ? rawWin : DEFAULT_RESPAWN_WINDOW_MS;
    this.now = options?.now ?? (() => Date.now());
  }

  private prune(currentMs: number): void {
    const cutoff = currentMs - this.windowMs;
    while (this.timestamps.length > 0 && (this.timestamps[0] ?? 0) < cutoff) {
      this.timestamps.shift();
    }
  }

  /** Number of respawns recorded within the current rolling window. */
  get recentCount(): number {
    this.prune(this.now());
    return this.timestamps.length;
  }

  /** Consumes one respawn slot if within budget, or returns `{ allowed: false }` when exhausted. */
  tryConsume(): { readonly allowed: boolean; readonly attempt: number; readonly maxRespawns: number } {
    const currentMs = this.now();
    this.prune(currentMs);
    if (this.timestamps.length >= this.maxRespawns) {
      return { allowed: false, attempt: this.timestamps.length, maxRespawns: this.maxRespawns };
    }
    this.timestamps.push(currentMs);
    return { allowed: true, attempt: this.timestamps.length, maxRespawns: this.maxRespawns };
  }

  /** Clears recorded respawn timestamps. */
  reset(): void {
    this.timestamps.length = 0;
  }
}

/** Recognizes an out-of-band `{ op: "worker-fault", poisoned: true }` frame from `wasm_worker.ts`. */
export function isWorkerFaultFrame(data: unknown): { readonly message: string } | null {
  if (!isObjectRecord(data)) {
    return null;
  }
  if (data["op"] !== "worker-fault" || data["poisoned"] !== true) {
    return null;
  }
  const message =
    typeof data["message"] === "string" && data["message"].length > 0
      ? data["message"]
      : "wasm simulation host poisoned";
  return { message };
}

/** Recognizes a Frame-1 `post`/`step` error reply tagged `domainCode: "wasm_poisoned"` (`T-133`). */
export function isPoisonedReplyFrame(data: unknown): { readonly message: string } | null {
  if (!isObjectRecord(data) || (data["op"] !== "post" && data["op"] !== "step")) return null;
  const reply = data["reply"];
  if (!isObjectRecord(reply) || reply["ok"] !== false) return null;
  const error = reply["error"];
  if (!isObjectRecord(error) || error["domainCode"] !== "wasm_poisoned") return null;
  const message =
    typeof error["message"] === "string" && error["message"].length > 0
      ? error["message"]
      : "wasm simulation host poisoned";
  return { message };
}

/** Dependencies passed from `use_world_session.ts` to coordinate WASM Worker respawn recovery. */
export interface WasmRespawnHandlerDeps extends ElectronHandlerDeps {
  readonly setBootFailed?: (failed: boolean) => void;
  readonly clearClient?: () => void;
}

function toUiLocale(raw: string | undefined): SupportedUiLocale {
  if (raw === "vi" || raw === "zh_CN" || raw === PSEUDO_LOCALE) {
    return raw;
  }
  return "en";
}

/** Wires bounded WASM Worker respawn & fatal-fault callbacks onto `WasmWorkerGameClient`. */
export function attachWasmRespawnHandlers(
  client: WasmWorkerGameClient,
  deps: WasmRespawnHandlerDeps,
): void {
  const tx = (en: string, vi: string, zh: string): string =>
    trUiText(toUiLocale(deps.getLocale?.()), en, vi, zh);

  client.setOnFault((message) => {
    if (deps.isCancelled()) return;
    deps.bumpReconnectGen();
    deps.setReconnecting(false);
    deps.mutationQueue.clear("wasm simulation worker faulted");
    deps.clearClient?.();
    deps.resetWorldCaches();
    const detail = message ? ` (${message})` : "";
    deps.setErrorMessage(
      tx(
        `Simulation worker crashed${detail}. Please reload or restart the game.`,
        `Bộ mô phỏng gặp sự cố nghiêm trọng${detail}. Vui lòng tải lại trò chơi.`,
        `模拟工作线程崩溃${detail}。请重新加载游戏。`,
      ),
    );
    deps.setStatusMessage(tx("Simulation crashed", "Mô phỏng gặp sự cố", "模拟已崩溃"));
    deps.setBootFailed?.(true);
    deps.mutationQueue.resume();
  });

  client.setOnRespawn((info) => {
    if (deps.isCancelled()) return;
    const myGen = deps.bumpReconnectGen();
    deps.setReconnecting(true);
    deps.mutationQueue.pause();
    deps.mutationQueue.clear("wasm simulation worker respawned");
    invalidateSharedGameData();
    deps.resetWorldCaches();
    deps.setStatusMessage(
      tx(
        "Restarting simulation worker...",
        "Đang khởi động lại bộ mô phỏng...",
        "正在重启模拟工作线程...",
      ),
    );
    void ensureSharedGameDataLoaded((msg) => {
      if (!deps.isCancelled() && deps.getReconnectGen() === myGen) deps.setStatusMessage(msg);
    })
      .then(async () => {
        if (deps.isCancelled() || deps.getReconnectGen() !== myGen) return;
        if (deps.replayPersistedSettings !== undefined) {
          await deps
            .replayPersistedSettings()
            .catch((err: unknown) => reportMutationFailure("replay_settings", err));
        }
        if (deps.isCancelled() || deps.getReconnectGen() !== myGen) return;
        deps.setBootFailed?.(false);
        markSharedWorldLoaded(false);
        const detail = info.reason ? ` (${info.reason})` : "";
        deps.setErrorMessage(
          tx(
            `Simulation worker recovered from a fault${detail}. Load a save or start a new game.`,
            `Bộ mô phỏng đã khôi phục sau sự cố${detail}. Hãy tải bản lưu hoặc bắt đầu ván mới.`,
            `模拟工作线程已从异常中恢复${detail}。请读取存档或开始新游戏。`,
          ),
        );
        deps.setStatusMessage(
          tx("Worker restarted — load a save", "Đã khởi động lại — hãy tải bản lưu", "已重启——请读取存档"),
        );
        deps.bumpRevision();
      })
      .catch((err: unknown) => {
        if (deps.isCancelled() || deps.getReconnectGen() !== myGen) return;
        if (isTransientReconnectError(err)) return;
        const msg = err instanceof Error ? err.message : String(err);
        deps.setErrorMessage(msg);
        deps.setStatusMessage(tx("Data reload failed", "Tải lại dữ liệu thất bại", "重新加载数据失败"));
        deps.setBootFailed?.(true);
      })
      .finally(() => {
        if (deps.isCancelled() || deps.getReconnectGen() !== myGen) return;
        deps.setReconnecting(false);
        deps.mutationQueue.resume();
        if (!deps.mutationQueue.isRunning) {
          deps.drainQueuedMutations();
        }
      });
  });
}
