#!/usr/bin/env node
/* global process, console, TextEncoder, TextDecoder, Buffer */
/**
 * Native `SimHost` (`sim-cli post`) vs `WasmSimHost` (`edge/sim-wasm/pkg`) parity test.
 *
 * Runs the identical command sequence (`ping`, `step`, `pass_season`, `hud_summary`,
 * `save_snapshot`, `ping`, `step`) against both targets with the same seed and asserts
 * byte-identical UTF-8 JSON replies and identical `state_hash` values.
 */
import { spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const webRoot = path.resolve(__dirname, "..");
const v2Root = path.resolve(webRoot, "../..");
const repoRoot = path.resolve(v2Root, "..");
const wasmPkgDir = path.join(v2Root, "edge", "sim-wasm", "pkg");
const wasmJsPath = path.join(wasmPkgDir, "sim_wasm.js");
const wasmBinPath = path.join(wasmPkgDir, "sim_wasm_bg.wasm");

const rawTargetDir = process.env["CARGO_TARGET_DIR"];
const targetDir = rawTargetDir
  ? path.isAbsolute(rawTargetDir)
    ? rawTargetDir
    : path.resolve(repoRoot, rawTargetDir)
  : path.join(v2Root, ".targets", "slot-0");

const cliExeName = process.platform === "win32" ? "sim-cli.exe" : "sim-cli";
const simCliPath = path.join(targetDir, "debug", cliExeName);

const SEED = "20261223";
const UPDATED_FRONTEND = {
  outliner_pins: ["p42"],
  focus_baselines: { p42: "high" },
  once_per_bottleneck: true,
  once_per_lifespan: false,
  observer_last_run_speed: "2x",
  observer_auto_pause: {
    watched_npc_death: true,
    watched_npc_duel: true,
    world_realm_ascension_hoa_than_plus: true,
    watched_sect_war_or_treaty: true,
    watched_sect_succession_or_rebellion: true,
    world_catastrophe_or_cycle: true,
    watched_betrayal: true,
    watched_npc_arc_climax: true,
    watched_milestone: true,
    watched_npc_realm_breakthrough: true,
    watched_npc_major_bond: false,
    watched_arc_stage_advance: false,
    world_artifact_forged_or_claimed: false,
    world_era_change: true,
    run_until_target_reached: true,
    era_shift: true,
    great_power_shift: true,
    preset: "story",
    spoiler_safe_duels: true,
  },
  observer_drawer_open: true,
  map_traveler_filter: { mortal: "off", observer: "all" },
  observer_map_lens: "qi_density",
};

const COMMANDS = [
  '{"kind":"command","command":{"kind":"ping","nonce":"parity_0"},"locale":"en"}',
  '{"kind":"step"}',
  '{"kind":"command","command":{"kind":"pass_season","observer_only":false},"locale":"en"}',
  '{"kind":"command","command":{"kind":"pass_season","observer_only":true},"locale":"en"}',
  '{"kind":"command","command":{"kind":"pass_season","observer_only":false},"locale":"en"}',
  '{"kind":"command","command":{"kind":"pass_season","observer_only":true},"locale":"en"}',
  '{"kind":"view","view":{"kind":"hud_summary"},"locale":"en"}',
  '{"kind":"view","view":{"kind":"world_summary"},"locale":"en"}',
  JSON.stringify({
    kind: "command",
    command: { kind: "update_frontend", frontend: UPDATED_FRONTEND },
    locale: "en",
  }),
  '{"kind":"view","view":{"kind":"world_summary"},"locale":"en"}',
  '{"kind":"view","view":{"kind":"province_list","offset":0,"limit":5},"locale":"en"}',
  '{"kind":"command","command":{"kind":"save_snapshot"},"locale":"en"}',
  '{"kind":"command","command":{"kind":"ping","nonce":"parity_final"},"locale":"en"}',
  '{"kind":"step"}',
];

function ensureWasmPkg() {
  const forceRebuild = process.argv.includes("--rebuild-wasm");
  if (!forceRebuild && fs.existsSync(wasmJsPath) && fs.existsSync(wasmBinPath)) {
    return;
  }
  console.log("[wasm-parity] building edge/sim-wasm pkg via canonical build-wasm.mjs...");
  const buildScript = path.join(__dirname, "build-wasm.mjs");
  const build = spawnSync(process.execPath, [buildScript], {
    cwd: webRoot,
    env: { ...process.env, CARGO_TARGET_DIR: targetDir },
    stdio: "inherit",
  });
  if (build.error || build.status !== 0) {
    console.error("[wasm-parity] build-wasm.mjs failed:", build.error?.message ?? build.status);
    process.exit(1);
  }
}

function ensureSimCli() {
  if (fs.existsSync(simCliPath)) {
    return;
  }
  console.log(`[wasm-parity] building sim-cli into ${targetDir}...`);
  const build = spawnSync("cargo", ["build", "-p", "sim-cli"], {
    cwd: v2Root,
    env: { ...process.env, CARGO_TARGET_DIR: targetDir },
    stdio: "inherit",
  });
  if (build.error || build.status !== 0) {
    console.error("[wasm-parity] cargo build -p sim-cli failed:", build.error?.message ?? build.status);
    process.exit(1);
  }
}

/**
 * Minimal LZ4 block decoder per the LZ4 block format specification.
 */
function decodeLz4Block(src, maxOutputLen) {
  const out = [];
  let pos = 0;
  while (pos < src.length) {
    const token = src[pos++];
    let litLen = token >>> 4;
    if (litLen === 15) {
      let add = 255;
      while (add === 255 && pos < src.length) {
        add = src[pos++];
        litLen += add;
      }
    }
    for (let i = 0; i < litLen; i++) {
      out.push(src[pos++]);
    }
    if (pos >= src.length) {
      break;
    }
    const offset = src[pos] | (src[pos + 1] << 8);
    pos += 2;
    if (offset <= 0 || offset > out.length) {
      throw new Error(`invalid LZ4 match offset ${offset} at outLen=${out.length}`);
    }
    let matchLen = (token & 0x0f) + 4;
    if ((token & 0x0f) === 15) {
      let add = 255;
      while (add === 255 && pos < src.length) {
        add = src[pos++];
        matchLen += add;
      }
    }
    for (let i = 0; i < matchLen; i++) {
      out.push(out[out.length - offset]);
    }
    if (out.length > maxOutputLen) {
      throw new Error(`LZ4 output exceeded raw_len ${maxOutputLen}`);
    }
  }
  return Buffer.from(out);
}

/**
 * Decodes a `TTD2` archive and verifies magic, format, SHA-256, and LZ4 frame payload.
 */
function decodeTtd2Archive(b64) {
  const archive = Buffer.from(b64, "base64");
  if (archive.length < 46 || archive.subarray(0, 4).toString("ascii") !== "TTD2") {
    throw new Error("invalid TTD2 header/magic");
  }
  const format = archive.readUInt16LE(4);
  const metaLen = archive.readUInt32LE(6);
  const rawLen = archive.readUInt32LE(10);
  const expectedSha = archive.subarray(14, 46);
  const meta = archive.subarray(46, 46 + metaLen);
  const compressed = archive.subarray(46 + metaLen);
  const actualSha = crypto.createHash("sha256").update(compressed).digest();
  if (!actualSha.equals(expectedSha)) {
    throw new Error("TTD2 SHA-256 mismatch");
  }
  // Parse LZ4 frame (magic 0x184D2204).
  if (compressed.readUInt32LE(0) !== 0x184d2204) {
    throw new Error(`unexpected LZ4 frame magic: 0x${compressed.readUInt32LE(0).toString(16)}`);
  }
  const flg = compressed[4];
  const blockChecksumFlag = (flg & 0x10) !== 0;
  const contentSizeFlag = (flg & 0x08) !== 0;
  const contentChecksumFlag = (flg & 0x04) !== 0;
  const dictIdFlag = (flg & 0x01) !== 0;
  let pos = 6; // magic (4) + FLG (1) + BD (1)
  if (contentSizeFlag) pos += 8;
  if (dictIdFlag) pos += 4;
  pos += 1; // header checksum (HC)

  const chunks = [];
  while (pos + 4 <= compressed.length) {
    const blockSizeRaw = compressed.readUInt32LE(pos);
    pos += 4;
    if (blockSizeRaw === 0) {
      break;
    }
    const isUncompressed = (blockSizeRaw & 0x80000000) !== 0;
    const blockSize = blockSizeRaw & 0x7fffffff;
    const block = compressed.subarray(pos, pos + blockSize);
    pos += blockSize;
    if (blockChecksumFlag) pos += 4;
    chunks.push(isUncompressed ? Buffer.from(block) : decodeLz4Block(block, rawLen));
  }
  const expectedEnd = contentChecksumFlag ? pos + 4 : pos;
  if (expectedEnd !== compressed.length) {
    throw new Error(`TTD2 LZ4 trailing bytes mismatch: end=${expectedEnd}, len=${compressed.length}`);
  }
  const rawMsgpack = Buffer.concat(chunks);
  if (rawMsgpack.length !== rawLen) {
    throw new Error(`TTD2 decoded rawLen mismatch: got ${rawMsgpack.length}, expected ${rawLen}`);
  }
  return { format, meta, rawLen, rawMsgpack, compressedBytes: compressed.length };
}

async function main() {
  ensureWasmPkg();
  ensureSimCli();

  // 1. Run sequence against native sim-cli post.
  const cliInput = `${COMMANDS.join("\n")}\n`;
  const nativeRes = spawnSync(simCliPath, ["post", "--seed", SEED], {
    cwd: v2Root,
    input: cliInput,
    encoding: "utf8",
    timeout: 30000,
  });
  if (nativeRes.error || nativeRes.status !== 0) {
    console.error("[wasm-parity] sim-cli post failed:", nativeRes.error?.message ?? nativeRes.status);
    console.error(nativeRes.stderr ?? "");
    process.exit(1);
  }
  const nativeLines = (nativeRes.stdout ?? "")
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter((line) => line.length > 0);
  if (nativeLines.length !== COMMANDS.length) {
    console.error(
      `[wasm-parity] FAIL: expected ${COMMANDS.length} native replies, got ${nativeLines.length}`,
    );
    process.exit(1);
  }

  // 2. Run identical sequence against WasmSimHost in Node.
  const wasmMod = await import(pathToFileURL(wasmJsPath).href);
  const wasmBytes = fs.readFileSync(wasmBinPath);
  wasmMod.initSync({ module: wasmBytes });
  const host = new wasmMod.WasmSimHost(SEED);
  const encoder = new TextEncoder();
  const decoder = new TextDecoder();

  let hashChecks = 0;
  let snapshotVerified = false;
  let simHashBeforeFrontend = null;
  let simHashAfterFrontend = null;
  let provinceListVerified = false;
  try {
    for (let i = 0; i < COMMANDS.length; i++) {
      const cmd = COMMANDS[i];
      const wasmReplyBytes =
        cmd === '{"kind":"step"}' ? host.step() : host.post(encoder.encode(cmd));
      const wasmBuf = Buffer.from(wasmReplyBytes);
      const nativeBuf = Buffer.from(nativeLines[i], "utf8");

      const parsed = JSON.parse(nativeLines[i]);
      const wasmParsed = JSON.parse(decoder.decode(wasmBuf));

      if (parsed.kind === "save_snapshot" && wasmParsed.kind === "save_snapshot") {
        const nativeArchive = decodeTtd2Archive(parsed.ttd2_base64);
        const wasmArchive = decodeTtd2Archive(wasmParsed.ttd2_base64);
        if (
          parsed.raw_len !== wasmParsed.raw_len ||
          nativeArchive.format !== wasmArchive.format ||
          !nativeArchive.meta.equals(wasmArchive.meta) ||
          !nativeArchive.rawMsgpack.equals(wasmArchive.rawMsgpack)
        ) {
          console.error(`[wasm-parity] FAIL: save_snapshot decoded payload mismatch at #${i}`);
          process.exit(1);
        }
        if (nativeArchive.rawLen <= 0) {
          console.error(`[wasm-parity] FAIL: empty save_snapshot at #${i}`);
          process.exit(1);
        }
        console.log(
          `[wasm-parity] save_snapshot decoded TTD2 byte-identical: raw_len=${nativeArchive.rawLen}, ` +
            `native_lz4=${nativeArchive.compressedBytes}B, wasm_lz4=${wasmArchive.compressedBytes}B ` +
            `(lz4_flex uses usize word width: x86_64 vs wasm32; both SHA-256 verified)`,
        );
        snapshotVerified = true;
        continue;
      }

      if (Buffer.compare(nativeBuf, wasmBuf) !== 0) {
        console.error(`[wasm-parity] FAIL: byte mismatch at command #${i}: ${cmd}`);
        console.error(`  native: ${nativeBuf.toString("utf8")}`);
        console.error(`  wasm  : ${decoder.decode(wasmBuf)}`);
        process.exit(1);
      }

      if (typeof parsed.state_hash === "string") {
        hashChecks += 1;
      }
      if (parsed.kind === "world_summary") {
        hashChecks += 1;
        if (simHashBeforeFrontend === null) {
          simHashBeforeFrontend = parsed.sim_hash;
        } else {
          simHashAfterFrontend = parsed.sim_hash;
          if (parsed.frontend?.observer_map_lens !== "qi_density") {
            console.error("[wasm-parity] FAIL: update_frontend did not persist observer_map_lens");
            process.exit(1);
          }
        }
      }
      if (parsed.kind === "province_list") {
        if (parsed.offset !== 0 || parsed.limit !== 5 || !Array.isArray(parsed.rows)) {
          console.error(`[wasm-parity] FAIL: unexpected province_list shape: ${nativeLines[i]}`);
          process.exit(1);
        }
        provinceListVerified = true;
      }
    }
  } finally {
    host.free();
  }

  if (
    simHashBeforeFrontend === null ||
    simHashAfterFrontend === null ||
    simHashBeforeFrontend !== simHashAfterFrontend
  ) {
    console.error(
      `[wasm-parity] FAIL: ADR-0007 sim_hash drifted across update_frontend ` +
        `(${simHashBeforeFrontend} -> ${simHashAfterFrontend})`,
    );
    process.exit(1);
  }
  if (!provinceListVerified) {
    console.error("[wasm-parity] FAIL: province_list reply was not verified");
    process.exit(1);
  }

  if (hashChecks < 6 || !snapshotVerified) {
    console.error(
      `[wasm-parity] FAIL: insufficient parity coverage (hashChecks=${hashChecks}, snapshotVerified=${snapshotVerified})`,
    );
    process.exit(1);
  }

  console.log(
    `[wasm-parity] PASS: ${COMMANDS.length - 1}/${COMMANDS.length - 1} byte-identical JSON replies, ` +
      `${hashChecks} hash matches, ADR-0007 sim_hash invariant (${simHashBeforeFrontend}), ` +
      `province_list + save_snapshot TTD2 meta/raw MessagePack byte-identical (seed=${SEED}).`,
  );
}

await main();
