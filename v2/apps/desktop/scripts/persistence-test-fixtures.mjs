/* global process, Buffer, setTimeout */
/**
 * Shared fixtures for `test-desktop-persistence*.mjs` (TTD2 builders, temp dirs, mock sim-process host).
 */
import crypto from "node:crypto";
import fs from "node:fs";
import { createRequire } from "node:module";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const require = createRequire(import.meta.url);
export const desktopRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const LZ4_MAGIC = Buffer.from([0x04, 0x22, 0x4d, 0x18]);

export function makeTtd2(metaObj, bodyBytes = Buffer.concat([LZ4_MAGIC, Buffer.from("world-body")])) {
  const metaBuf = Buffer.from(typeof metaObj === "string" ? metaObj : JSON.stringify(metaObj), "utf8");
  const header = Buffer.alloc(46);
  header.write("TTD2", 0, "ascii");
  header.writeUInt16LE(1, 4);
  header.writeUInt32LE(metaBuf.length, 6);
  header.writeUInt32LE(bodyBytes.length, 10);
  crypto.createHash("sha256").update(bodyBytes).digest().copy(header, 14);
  return Buffer.concat([header, metaBuf, bodyBytes]);
}

export function makeSlotMeta(slotId, overrides = {}) {
  return { slot_id: slotId, label: "Kim Đan Đột Phá", year: 1247, season: 2, seed: "11", byte_len: 128, schema_version: 1, is_autosave: false, ...overrides };
}

export function withTempDir(prefix, fn) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), prefix));
  const done = () => fs.rmSync(dir, { recursive: true, force: true });
  try {
    const res = fn(dir);
    return res && typeof res.then === "function" ? res.finally(done) : (done(), res);
  } catch (err) { done(); throw err; }
}

export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

export async function withMockSimProcess(simAddonClass, fn) {
  const simProcPath = path.join(desktopRoot, "src", "main", "sim-process.js");
  const ctrlPath = path.join(desktopRoot, "src", "main", "sim-control.js");
  const origParentPort = process.parentPort;
  const origExists = fs.existsSync;
  const Module = require("node:module");
  const origLoad = Module._load;
  let parentHandler = null;
  let portHandler = null;
  const parentMsgs = [];
  const portMsgs = [];
  let portClosed = false;

  fs.existsSync = (p) => String(p).endsWith("napi-sim.node") || origExists.call(fs, p);
  Module._load = function (request, parent, isMain) {
    if (String(request).endsWith("napi-sim.node")) return { SimAddon: simAddonClass };
    return origLoad.call(this, request, parent, isMain);
  };
  process.parentPort = {
    on: (ev, cb) => { if (ev === "message") parentHandler = cb; },
    postMessage: (m) => parentMsgs.push(m),
  };
  const fakePort = {
    on: (ev, cb) => { if (ev === "message") portHandler = cb; },
    start: () => {},
    close: () => { portClosed = true; },
    postMessage: (m) => portMsgs.push(m),
  };
  delete require.cache[simProcPath];
  delete require.cache[ctrlPath];
  try {
    require(simProcPath);
    return await fn({ parentHandler, getPortHandler: () => portHandler, fakePort, parentMsgs, portMsgs, isPortClosed: () => portClosed });
  } finally {
    fs.existsSync = origExists; Module._load = origLoad; process.parentPort = origParentPort;
    delete require.cache[simProcPath]; delete require.cache[ctrlPath];
  }
}
