/**
 * Inline spike harness served over `app://local/__spike__.{html,js}` ONLY
 * when Electron is started with `--spike`.
 *
 * Exercises Wave 0a Spike S2 end-to-end across:
 *   Renderer <-> MessagePort <-> utilityProcess <-> napi-sim.node (SimHost)
 */

export const SPIKE_HTML = `<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8" />
    <title>TTD v2 Spike S1/S2</title>
  </head>
  <body>
    <script src="app://local/__spike__.js"></script>
  </body>
</html>
`;

export const SPIKE_SCRIPT = `"use strict";
(function () {
  const ROUNDTRIPS = 10000;
  const TARGET_64K_BYTES = 64 * 1024;
  const LARGE_PARSE_RUNS = 50;
  const TARGET_COLUMNAR_BYTES = 256 * 1024;
  const decoder = new TextDecoder();
  const encoder = new TextEncoder();

  function percentile(sorted, p) {
    if (sorted.length === 0) return 0;
    const idx = Math.min(
      sorted.length - 1,
      Math.max(0, Math.ceil((p / 100) * sorted.length) - 1)
    );
    return sorted[idx];
  }

  function buildColumnarJson(targetBytes) {
    const ids = [];
    const realms = [];
    const ages = [];
    const qi = [];
    const sectIds = [];
    const xs = [];
    const ys = [];
    const moods = [];
    const flags = [];
    let count = 0;
    let json = "";
    while (json.length < targetBytes) {
      const batch = count === 0 ? 3200 : 400;
      for (let i = 0; i < batch; i++) {
        const n = count + i;
        ids.push("npc_" + n);
        realms.push(n % 9);
        ages.push(16 + (n % 420));
        qi.push(1000 + ((n * 137) % 90000));
        sectIds.push(n % 24);
        xs.push(((n * 73) % 1000) / 10);
        ys.push(((n * 41) % 1000) / 10);
        moods.push((n % 100) - 50);
        flags.push(n & 0x3f);
      }
      count += batch;
      json = JSON.stringify({
        schema: 1,
        count,
        ids,
        realms,
        ages,
        qi,
        sectIds,
        xs,
        ys,
        moods,
        flags,
      });
    }
    return { json, count };
  }

  function waitForPort(requestNow) {
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error("timed out waiting for MessagePort")), 15000);
      function onMessage(event) {
        if (event.data && event.data.type === "ttd:sim-port" && event.ports && event.ports[0]) {
          clearTimeout(timer);
          window.removeEventListener("message", onMessage);
          resolve(event.ports[0]);
        }
      }
      window.addEventListener("message", onMessage);
      if (requestNow && window.ttdDesktop && typeof window.ttdDesktop.requestSimPort === "function") {
        void window.ttdDesktop.requestSimPort();
      }
    });
  }

  function createRequester(port) {
    let nextId = 1;
    const pending = new Map();
    const progressWaiters = new Map();
    port.onmessage = (event) => {
      const msg = event.data;
      if (!msg || typeof msg.reqId !== "number") return;
      if (msg.op === "step-progress") {
        const waiter = progressWaiters.get(msg.reqId);
        if (waiter) {
          progressWaiters.delete(msg.reqId);
          waiter(msg);
        }
        return;
      }
      const entry = pending.get(msg.reqId);
      if (!entry) return;
      pending.delete(msg.reqId);
      entry.resolve(msg);
    };
    port.start();

    return {
      postRaw(bytes) {
        const reqId = nextId++;
        return new Promise((resolve, reject) => {
          pending.set(reqId, { resolve, reject });
          port.postMessage({ op: "post", reqId, bytes, rawBytes: true });
        });
      },
      step(steps) {
        const reqId = nextId++;
        const firstProgress = new Promise((resolve) => {
          progressWaiters.set(reqId, resolve);
        });
        const promise = new Promise((resolve, reject) => {
          pending.set(reqId, { resolve, reject });
          port.postMessage(steps && steps > 1 ? { op: "step", reqId, steps } : { op: "step", reqId });
        });
        return { reqId, promise, firstProgress };
      },
      cancel(targetReqId) {
        const reqId = nextId++;
        return new Promise((resolve, reject) => {
          pending.set(reqId, { resolve, reject });
          port.postMessage({ op: "cancel", reqId, targetReqId });
        });
      },
      triggerTestCrash() {
        const reqId = nextId++;
        port.postMessage({ op: "test-crash", reqId });
      },
      close() {
        port.close();
      },
    };
  }

  async function run() {
    try {
      // Attach the MessagePort listener synchronously before any await so a port
      // brokered on did-finish-load can never arrive before the listener exists.
      const initialPortPromise = waitForPort(true);
      const steamStatus = await window.ttdDesktop.getSteamStatus();
      const appInfo = await window.ttdDesktop.getAppInfo();

      // Verify malformed percent-encoding on app:// protocol returns HTTP 400 (not throw).
      const badResp = await fetch("app://local/%E0%A4%A");
      const malformedUrlStatus = badResp.status;

      const port = await initialPortPromise;
      const req = createRequester(port);

      // Warm up one Ping + one Step + one SaveSnapshot.
      const warmPingBytes = encoder.encode(
        JSON.stringify({ kind: "command", command: { kind: "ping", nonce: "warmup" }, locale: null })
      );
      const warmResp = await req.postRaw(warmPingBytes);
      const warmDecoded = JSON.parse(decoder.decode(warmResp.replyBytes));
      if (warmDecoded.kind !== "pong" || warmDecoded.nonce !== "warmup") {
        throw new Error("unexpected warmup pong: " + JSON.stringify(warmDecoded));
      }

      const stepResp = await req.step(1).promise;
      if (!stepResp || !stepResp.reply || stepResp.reply.ok !== true || stepResp.reply.season < 2) {
        throw new Error("unexpected step reply: " + JSON.stringify(stepResp));
      }

      const saveReqBytes = encoder.encode(
        JSON.stringify({ kind: "command", command: { kind: "save_snapshot" }, locale: null })
      );
      const saveResp = await req.postRaw(saveReqBytes);
      const saveReply = JSON.parse(decoder.decode(saveResp.replyBytes));
      if (saveReply.kind !== "save_snapshot" || typeof saveReply.ttd2_base64 !== "string" || saveReply.raw_len <= 0) {
        throw new Error("invalid save_snapshot: " + JSON.stringify(saveReply));
      }

      // 10,000 x 64 KB roundtrips through Renderer <-> MessagePort <-> utilityProcess <-> napi-sim.node.
      const prefix = '{"kind":"command","command":{"kind":"ping","nonce":"rt_';
      const mid = ':';
      const suffix = '"},"locale":null}';
      const padLen = Math.max(0, TARGET_64K_BYTES - prefix.length - 5 - mid.length - suffix.length);
      const expectedNonceLen = 3 + 5 + 1 + padLen;
      const reqBuf = encoder.encode(prefix + "00000" + mid + "x".repeat(padLen) + suffix);
      const digitOffset = prefix.length;
      const latenciesMs = new Array(ROUNDTRIPS);
      let lastStateHash = "";

      const wallStart = performance.now();
      for (let i = 0; i < ROUNDTRIPS; i++) {
        const d0 = Math.floor(i / 10000) % 10;
        const d1 = Math.floor(i / 1000) % 10;
        const d2 = Math.floor(i / 100) % 10;
        const d3 = Math.floor(i / 10) % 10;
        const d4 = i % 10;
        reqBuf[digitOffset] = 48 + d0;
        reqBuf[digitOffset + 1] = 48 + d1;
        reqBuf[digitOffset + 2] = 48 + d2;
        reqBuf[digitOffset + 3] = 48 + d3;
        reqBuf[digitOffset + 4] = 48 + d4;
        const expectedPrefix = "rt_" + d0 + d1 + d2 + d3 + d4 + ":";

        const t0 = performance.now();
        const resp = await req.postRaw(reqBuf);
        const reply = JSON.parse(decoder.decode(resp.replyBytes));
        const dt = performance.now() - t0;
        latenciesMs[i] = dt;

        if (
          reply.kind !== "pong" ||
          typeof reply.nonce !== "string" ||
          reply.nonce.length !== expectedNonceLen ||
          !reply.nonce.startsWith(expectedPrefix)
        ) {
          throw new Error("invalid 64KB pong at i=" + i);
        }
        lastStateHash = reply.state_hash;
      }
      const wallMs = performance.now() - wallStart;
      const sorted = latenciesMs.slice().sort((a, b) => a - b);

      // Large >= 256 KB (~270 KB) columnar JSON echo/parse benchmark.
      const columnar = buildColumnarJson(TARGET_COLUMNAR_BYTES);
      const largeReqBytes = encoder.encode(
        JSON.stringify({ kind: "command", command: { kind: "ping", nonce: columnar.json }, locale: null })
      );
      const largeRoundtripMs = [];
      const largeParseMs = [];
      let largeReplyBytes = 0;
      for (let i = 0; i < LARGE_PARSE_RUNS; i++) {
        const tRt0 = performance.now();
        const resp = await req.postRaw(largeReqBytes);
        const tRt1 = performance.now();
        const tP0 = performance.now();
        const envelope = JSON.parse(decoder.decode(resp.replyBytes));
        const parsed = JSON.parse(envelope.nonce);
        const tP1 = performance.now();
        if (envelope.kind !== "pong" || parsed.count !== columnar.count) {
          throw new Error("columnar echo mismatch at run " + i);
        }
        largeReplyBytes = resp.replyBytes.byteLength;
        largeRoundtripMs.push(tRt1 - tRt0);
        largeParseMs.push(tP1 - tP0);
      }
      const sortedLargeRt = largeRoundtripMs.slice().sort((a, b) => a - b);
      const sortedLargeParse = largeParseMs.slice().sort((a, b) => a - b);

      // Cancel <= 20 ms test: start a multi-step run (500 seasons), wait until at least
      // step 1 completes so cancellation proves true mid-flight preemption.
      const multiStep = req.step(500);
      await multiStep.firstProgress;
      const tCancel0 = performance.now();
      const [cancelAck, multiOutcome] = await Promise.all([
        req.cancel(multiStep.reqId),
        multiStep.promise,
      ]);
      const cancelElapsedMs = performance.now() - tCancel0;
      const cancelOk =
        cancelAck &&
        cancelAck.reply &&
        cancelAck.reply.ok === true &&
        cancelAck.reply.cancelled === true &&
        multiOutcome &&
        multiOutcome.reply &&
        multiOutcome.reply.cancelled === true &&
        multiOutcome.reply.completedSteps >= 1 &&
        multiOutcome.reply.completedSteps < 500 &&
        cancelElapsedMs <= 20.0;

      // utilityProcess crash recovery test: first crash restarts ONCE cleanly and ping succeeds;
      // second crash triggers main verification that no infinite restart loop occurs.
      const nextPortPromise = waitForPort(false);
      req.triggerTestCrash();
      const respawnedPort = await nextPortPromise;
      req.close();
      const req2 = createRequester(respawnedPort);
      const recoveryPingBytes = encoder.encode(
        JSON.stringify({ kind: "command", command: { kind: "ping", nonce: "post_crash_recovery" }, locale: null })
      );
      const recoveryResp = await req2.postRaw(recoveryPingBytes);
      const recoveryReply = JSON.parse(decoder.decode(recoveryResp.replyBytes));
      const postCrashPingOk =
        recoveryReply.kind === "pong" && recoveryReply.nonce === "post_crash_recovery";

      // Trigger controlled second crash; main awaits exit and verifies restartCount stays 1.
      req2.triggerTestCrash();

      window.ttdDesktop.reportSpikeResult({
        ok: true,
        steamStatus,
        appInfo,
        s2: {
          windowOrigin: window.location.origin,
          malformedUrlStatus,
          roundtrips: ROUNDTRIPS,
          roundtripPayloadBytes: reqBuf.byteLength,
          pingCount: ROUNDTRIPS,
          snapshotCount: 1,
          lastSnapshotBytes: saveReply.raw_len,
          lastStateHash,
          stepSeason: stepResp.reply.season,
          wallMs: Number(wallMs.toFixed(3)),
          p50Ms: Number(percentile(sorted, 50).toFixed(4)),
          p95Ms: Number(percentile(sorted, 95).toFixed(4)),
          p99Ms: Number(percentile(sorted, 99).toFixed(4)),
          maxMs: Number(sorted[sorted.length - 1].toFixed(4)),
          columnarNpcCount: columnar.count,
          columnarJsonBytes: columnar.json.length,
          largeRequestBytes: largeReqBytes.byteLength,
          largeReplyBytes,
          largeRuns: LARGE_PARSE_RUNS,
          largeRoundtripP50Ms: Number(percentile(sortedLargeRt, 50).toFixed(4)),
          largeRoundtripP99Ms: Number(percentile(sortedLargeRt, 99).toFixed(4)),
          largeParseP50Ms: Number(percentile(sortedLargeParse, 50).toFixed(4)),
          largeParseP99Ms: Number(percentile(sortedLargeParse, 99).toFixed(4)),
          largeParseMaxMs: Number(sortedLargeParse[sortedLargeParse.length - 1].toFixed(4)),
          under4msBudget:
            percentile(sorted, 99) <= 4.0 && percentile(sortedLargeParse, 99) < 4.0,
          cancel: {
            ok: cancelOk,
            elapsedMs: Number(cancelElapsedMs.toFixed(4)),
            completedSteps: multiOutcome?.reply?.completedSteps ?? -1,
            cancelledFlag: multiOutcome?.reply?.cancelled === true,
          },
          crashRecovery: {
            postCrashPingOk,
            awaitSecondExit: true,
          },
        },
      });
    } catch (err) {
      window.ttdDesktop.reportSpikeResult({
        ok: false,
        error: err instanceof Error ? err.stack || err.message : String(err),
      });
    }
  }

  void run();
})();
`;
