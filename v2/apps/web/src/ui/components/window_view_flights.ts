/**
 * In-flight registry for panel view requests: identical concurrent `ViewReq`s share one round trip, and
 * the request is aborted once every caller that supplied an `AbortSignal` has gone away.
 */

import type { WireReply } from "@ttd/bridge-types";

interface WindowFlight {
  readonly promise: Promise<WireReply>;
  readonly controller: AbortController;
  refs: number;
}

const flights = new Map<string, WindowFlight>();

function makeAbortError(): Error & { readonly errorCode: string } {
  return Object.assign(new Error("window view request aborted"), { errorCode: "aborted" });
}

/** Joins the in-flight request for `key`, starting it when absent. Callers without a signal keep it alive. */
export function joinWindowFlight(
  key: string,
  start: (signal: AbortSignal) => Promise<WireReply>,
  signal?: AbortSignal,
): Promise<WireReply> {
  if (signal?.aborted === true) return Promise.reject(makeAbortError());
  let flight = flights.get(key);
  if (flight === undefined) {
    const controller = new AbortController();
    const started: WindowFlight = { promise: start(controller.signal), controller, refs: 0 };
    flight = started;
    flights.set(key, started);
    const settle = (): void => { if (flights.get(key) === started) flights.delete(key); };
    void started.promise.then(settle, settle);
  }
  const joined = flight;
  joined.refs += 1;
  if (signal === undefined) return joined.promise;
  return new Promise<WireReply>((resolve, reject) => {
    const onAbort = (): void => {
      joined.refs -= 1;
      // Deferred so a StrictMode remount in the same tick rejoins instead of refetching.
      queueMicrotask(() => {
        if (joined.refs > 0 || flights.get(key) !== joined) return;
        flights.delete(key);
        joined.controller.abort();
      });
      reject(makeAbortError());
    };
    signal.addEventListener("abort", onAbort, { once: true });
    const settled = (): void => signal.removeEventListener("abort", onAbort);
    joined.promise.then(
      (reply) => { settled(); resolve(reply); },
      (err: unknown) => { settled(); reject(err instanceof Error ? err : new Error(String(err))); },
    );
  });
}
