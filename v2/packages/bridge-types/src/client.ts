/**
 * Unified async simulation client contract shared by Electron MessagePort
 * and Web/WASM Worker transports.
 *
 * Wire rules (Blueprint §3.1):
 * - UTF-8 JSON payloads (`JSON.parse` / `JSON.stringify`).
 * - No bare `u64`/`i64` numbers; large integers travel as decimal strings (`U64Str`).
 * - Tagged unions use `{ kind: "...", ... }`.
 */

import type { U64Str } from "./generated/U64Str.js";

/** Supported UI/sim locales (including QA pseudo-locale `en_PSEUDO`). */
export type Locale = "en" | "vi" | "zh_CN" | "en_PSEUDO";

/** Structured error returned from the simulation host. */
export interface SimError {
  readonly code: "invalid_command" | "busy" | "sim_fault" | "transport_closed" | "aborted";
  readonly message: string;
  /** Optional simulation domain error slug (e.g. `"insufficient_funds"`, `"glimpse_waiting"`). */
  readonly domainCode?: string;
}

/**
 * Envelope sent to `GameClient.post(cmd)`. Lane A extends payload variants via `src/generated/`.
 *
 * Note: `Command::SetFrontendBlock` is a deprecated legacy alias for `Command::UpdateFrontend`;
 * prefer `Command::UpdateFrontend` so new callers stay on the canonical ADR-0007 patch path.
 */
export interface CommandEnvelope {
  readonly kind: string;
  readonly locale?: Locale;
  readonly payloadJson?: string;
}

/** Successful reply returned by `GameClient.post(cmd)`. */
export interface ReplyOk {
  readonly ok: true;
  readonly revision: number;
  readonly simHash: U64Str;
  readonly rngState: U64Str;
  readonly payloadJson: string;
}

/** Error reply returned by `GameClient.post(cmd)`. */
export interface ReplyErr {
  readonly ok: false;
  readonly error: SimError;
}

/** Discriminated union returned by `GameClient.post(cmd)`. */
export type Reply = ReplyOk | ReplyErr;

/** Reply returned by `GameClient.step()` after advancing one deterministic step/season. */
export interface StepReplyOk {
  readonly ok: true;
  readonly revision: number;
  readonly season: number;
  readonly simHash: U64Str;
  readonly rngState: U64Str;
  readonly done: boolean;
  readonly elapsedMs: number;
}

/** Discriminated union returned by `GameClient.step()`. */
export type StepReply = StepReplyOk | ReplyErr;

/** Transport identifier for diagnostics and telemetry. */
export type ClientTransport = "electron" | "wasm-worker";

/** Unified async client interface implemented over Desktop MessagePort or Web Worker. */
export interface GameClient {
  readonly transport: ClientTransport;
  post(cmd: CommandEnvelope): Promise<Reply>;
  step(): Promise<StepReply>;
  dispose(): Promise<void>;
}

/** Desktop Steam initialization status exposed by preload IPC. */
export interface SteamStatus {
  readonly available: boolean;
  readonly mode: "steam" | "offline_fallback";
  readonly appId: number;
  readonly reason: string | null;
}

/** Read-only desktop shell metadata exposed by preload IPC. */
export interface AppInfo {
  readonly name: string;
  readonly version: string;
  readonly platform: string;
  readonly isPackaged: boolean;
  readonly inProcessGpu: boolean;
}
