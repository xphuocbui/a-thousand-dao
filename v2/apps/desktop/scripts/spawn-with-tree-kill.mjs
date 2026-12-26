/* global process, setTimeout, clearTimeout */
/**
 * Spawns a child process asynchronously with a hard timeout that kills the
 * entire process tree (preventing orphaned Electron renderer/GPU/utility
 * processes on Windows when `spawnSync` timeouts only kill the root PID).
 */
import { spawn, spawnSync } from "node:child_process";
import { StringDecoder } from "node:string_decoder";

const MAX_BUFFER_CHARS = 16 * 1024 * 1024;

function appendBounded(current, text) {
  if (!text) return current;
  const next = current + text;
  return next.length > MAX_BUFFER_CHARS ? next.slice(-MAX_BUFFER_CHARS) : next;
}

function killTree(child) {
  if (!child || typeof child.pid !== "number") {
    return;
  }
  if (process.platform === "win32") {
    spawnSync("taskkill", ["/PID", String(child.pid), "/T", "/F"], { stdio: "ignore" });
    return;
  }
  try {
    process.kill(-child.pid, "SIGTERM");
  } catch {
    try {
      child.kill("SIGTERM");
    } catch {
      // Already exited.
    }
  }
  const killTimer = setTimeout(() => {
    try {
      process.kill(-child.pid, "SIGKILL");
    } catch {
      try {
        child.kill("SIGKILL");
      } catch {
        // Already exited.
      }
    }
  }, 2000);
  if (typeof killTimer.unref === "function") {
    killTimer.unref();
  }
}

export function spawnWithTreeKill(command, args, options = {}) {
  const { cwd, env, timeoutMs = 60_000 } = options;
  return new Promise((resolve) => {
    let stdout = "";
    let stderr = "";
    let timedOut = false;
    let settled = false;
    let timer = null;

    const finish = (result) => {
      if (settled) {
        return;
      }
      settled = true;
      if (timer !== null) {
        clearTimeout(timer);
        timer = null;
      }
      resolve(result);
    };

    let child;
    try {
      child = spawn(command, args, {
        cwd,
        env,
        stdio: ["ignore", "pipe", "pipe"],
        detached: process.platform !== "win32",
      });
    } catch (error) {
      finish({ status: null, signal: null, stdout, stderr, timedOut: false, error });
      return;
    }

    const stdoutDecoder = new StringDecoder("utf8");
    const stderrDecoder = new StringDecoder("utf8");

    child.stdout?.on("data", (chunk) => {
      stdout = appendBounded(stdout, stdoutDecoder.write(chunk));
    });
    child.stderr?.on("data", (chunk) => {
      stderr = appendBounded(stderr, stderrDecoder.write(chunk));
    });

    child.once("error", (error) => {
      stdout = appendBounded(stdout, stdoutDecoder.end());
      stderr = appendBounded(stderr, stderrDecoder.end());
      finish({ status: null, signal: null, stdout, stderr, timedOut, error });
    });

    child.once("close", (status, signal) => {
      stdout = appendBounded(stdout, stdoutDecoder.end());
      stderr = appendBounded(stderr, stderrDecoder.end());
      finish({
        status,
        signal,
        stdout,
        stderr,
        timedOut,
        error: timedOut ? new Error(`Process timed out after ${timeoutMs}ms`) : undefined,
      });
    });

    if (timeoutMs > 0) {
      timer = setTimeout(() => {
        timedOut = true;
        killTree(child);
      }, timeoutMs);
    }
  });
}
