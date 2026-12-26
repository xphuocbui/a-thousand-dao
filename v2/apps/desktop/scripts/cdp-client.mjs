/* global WebSocket, fetch, setTimeout, clearTimeout */
/**
 * Minimal Chrome DevTools Protocol WebSocket client and DOM helpers extracted
 * from `measure_desktop_rss.mjs`.
 */

const CDP_REQUEST_TIMEOUT_MS = 30_000;

export function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

export async function waitForCdpTarget(port, timeoutMs) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    try {
      const res = await fetch(`http://127.0.0.1:${port}/json/list`);
      if (res.ok) {
        const targets = await res.json();
        const page = targets.find(
          (t) => t.type === "page" && typeof t.webSocketDebuggerUrl === "string",
        );
        if (page) {
          return page;
        }
      }
    } catch {
      // Wait for Chromium remote debugging port.
    }
    await sleep(150);
  }
  throw new Error(`Timed out waiting for Electron CDP target on port ${port}`);
}

export async function waitForCdpPortFromStderr(getStderr, timeoutMs) {
  const re = /DevTools listening on ws:\/\/127\.0\.0\.1:(\d+)\//;
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const m = re.exec(getStderr());
    if (m) {
      return Number.parseInt(m[1], 10);
    }
    await sleep(50);
  }
  throw new Error("Timed out waiting for Chromium DevTools listening port on stderr");
}

export class CdpClient {
  constructor(wsUrl, onEvent = null) {
    this.ws = new WebSocket(wsUrl);
    this.onEvent = onEvent;
    this.nextId = 1;
    this.pending = new Map();
    this.closed = false;
    this.readySettled = false;
    this.ready = new Promise((resolve, reject) => {
      this.resolveReady = resolve;
      this.rejectReady = reject;
    });
    this.ws.addEventListener("open", () => {
      if (!this.readySettled) {
        this.readySettled = true;
        this.resolveReady();
      }
    });
    this.ws.addEventListener("error", (ev) => {
      const msg = ev?.error?.message || ev?.message || "CDP WebSocket error";
      this.rejectAll(new Error(msg));
    });
    this.ws.addEventListener("close", (ev) => {
      const code = typeof ev?.code === "number" ? ev.code : 0;
      const reason =
        typeof ev?.reason === "string" && ev.reason.length > 0 ? `: ${ev.reason}` : "";
      this.rejectAll(new Error(`CDP WebSocket closed (code=${code}${reason})`));
    });
    this.ws.addEventListener("message", (ev) => {
      let msg;
      try {
        msg = JSON.parse(String(ev.data));
      } catch (err) {
        this.rejectAll(
          new Error(`CDP invalid JSON frame: ${err instanceof Error ? err.message : String(err)}`),
        );
        return;
      }
      if (typeof msg.id === "number" && this.pending.has(msg.id)) {
        const entry = this.pending.get(msg.id);
        this.pending.delete(msg.id);
        clearTimeout(entry.timer);
        if (msg.error) {
          entry.reject(new Error(msg.error.message || JSON.stringify(msg.error)));
        } else {
          entry.resolve(msg.result);
        }
      } else if (typeof msg.method === "string" && typeof this.onEvent === "function") {
        this.onEvent(msg.method, msg.params);
      }
    });
  }

  rejectAll(err) {
    this.closed = true;
    if (!this.readySettled) {
      this.readySettled = true;
      this.rejectReady(err);
    }
    for (const entry of this.pending.values()) {
      clearTimeout(entry.timer);
      entry.reject(err);
    }
    this.pending.clear();
  }

  async send(method, params = {}, timeoutMs = CDP_REQUEST_TIMEOUT_MS) {
    if (this.closed) {
      throw new Error(`CDP socket already closed before ${method}`);
    }
    await this.ready;
    if (this.closed || this.ws.readyState !== WebSocket.OPEN) {
      throw new Error(`CDP socket not open for ${method} (readyState=${this.ws.readyState})`);
    }
    const id = this.nextId++;
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        if (this.pending.has(id)) {
          this.pending.delete(id);
          reject(new Error(`CDP request ${method} timed out after ${timeoutMs}ms`));
        }
      }, timeoutMs);
      this.pending.set(id, { resolve, reject, timer });
      try {
        this.ws.send(JSON.stringify({ id, method, params }));
      } catch (err) {
        this.pending.delete(id);
        clearTimeout(timer);
        reject(err instanceof Error ? err : new Error(String(err)));
      }
    });
  }

  async eval(expression) {
    const res = await this.send("Runtime.evaluate", {
      expression,
      awaitPromise: true,
      returnByValue: true,
    });
    if (res.exceptionDetails) {
      throw new Error(`CDP eval error: ${JSON.stringify(res.exceptionDetails)}`);
    }
    return res.result?.value;
  }

  close(reason = "CDP client closed") {
    this.rejectAll(new Error(reason));
    try {
      this.ws.close();
    } catch {
      // Socket may already be closing or closed.
    }
  }
}

export function isTransientContextError(err) {
  const msg = err instanceof Error ? err.message : String(err);
  return (
    msg.includes("Execution context was destroyed") ||
    msg.includes("Cannot find context with specified id") ||
    msg.includes("Inspected target navigated or closed")
  );
}

export async function waitForAppReady(cdp, timeoutMs = 30000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    try {
      const state = await cdp.eval(`
        ({
          url: String(window.location?.href || ""),
          readyState: String(document?.readyState || ""),
        })
      `);
      if (
        state &&
        typeof state.url === "string" &&
        state.url.startsWith("app://local/") &&
        state.readyState === "complete"
      ) {
        return state;
      }
    } catch (err) {
      if (!isTransientContextError(err)) {
        throw err;
      }
    }
    await sleep(150);
  }
  throw new Error(`Timed out waiting for app://local/ document readyState === "complete"`);
}

export async function waitSelector(cdp, selector, timeoutMs = 20000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    try {
      const found = await cdp.eval(`Boolean(document.querySelector(${JSON.stringify(selector)}))`);
      if (found) {
        return;
      }
    } catch (err) {
      if (!isTransientContextError(err)) {
        throw err;
      }
    }
    await sleep(120);
  }
  throw new Error(`Timed out waiting for selector: ${selector}`);
}

export async function clickTestId(cdp, testId) {
  const clicked = await cdp.eval(`
    (() => {
      const el = document.querySelector(${JSON.stringify(`[data-testid="${testId}"]`)});
      if (!el) return false;
      el.click();
      return true;
    })()
  `);
  if (!clicked) {
    throw new Error(`Could not click missing data-testid="${testId}"`);
  }
}

export async function clickSelector(cdp, selector) {
  const clicked = await cdp.eval(`
    (() => {
      const el = document.querySelector(${JSON.stringify(selector)});
      if (!el) return false;
      el.click();
      return true;
    })()
  `);
  if (!clicked) {
    throw new Error(`Could not click missing selector: ${selector}`);
  }
}

export async function openRailWindow(cdp, windowId) {
  const direct = await cdp.eval(`
    (() => {
      const candidates = document.querySelectorAll(${JSON.stringify(`[data-testid="btn-open-window-${windowId}"]`)});
      for (const el of candidates) {
        if (el.offsetParent !== null && !el.closest(".ttd-sr-only")) {
          el.click();
          return true;
        }
      }
      return false;
    })()
  `);
  if (direct) {
    return;
  }
  await clickTestId(cdp, "btn-rail-more");
  const drawerSel = `[data-testid="rail-more-drawer"] [data-testid="btn-open-window-${windowId}"]`;
  await waitSelector(cdp, drawerSel, 5000);
  await clickSelector(cdp, drawerSel);
}
