/**
 * Runtime-detecting `GameClient` factory.
 *
 * Isolates Electron vs browser detection inside `src/client/` so `src/ui/` and
 * `src/render/` stay strictly free of environment forks.
 */

import type { ClientTransport } from "@ttd/bridge-types";
import {
  ElectronGameClient,
  isElectronBridgeAvailable,
  type ElectronClientOptions,
} from "./electron_client.js";
import type { PortGameClient } from "./port_protocol.js";
import {
  WasmWorkerGameClient,
  type WasmWorkerClientOptions,
} from "./wasm_worker_client.js";

/** Optional transport-specific configuration passed to `createGameClient()`. */
export interface CreateGameClientOptions {
  readonly electron?: ElectronClientOptions;
  readonly wasm?: WasmWorkerClientOptions;
}

/** Detects which simulation transport the current runtime will use. */
export function detectClientTransport(): ClientTransport {
  return isElectronBridgeAvailable() ? "electron" : "wasm-worker";
}

/** Creates the active `GameClient`: Electron `MessagePort` in desktop, or WASM Worker in browsers. */
export async function createGameClient(
  options?: CreateGameClientOptions,
): Promise<PortGameClient> {
  if (isElectronBridgeAvailable()) {
    return ElectronGameClient.connect(options?.electron);
  }
  return new WasmWorkerGameClient(options?.wasm);
}
