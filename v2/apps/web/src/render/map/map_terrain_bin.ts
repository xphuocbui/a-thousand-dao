/**
 * Pure binary codec & CRC32 verifier for pre-baked target-resolution terrain data (`T-150`).
 *
 * Encodes and validates:
 * - `/map/terrain_target_v1.bin` (`TTDTRN01`, gzip-compressed):
 *   pre-downsampled `riverR8` (`2160x1440`), `reliefRgba` (`1080x720`), and `coastFineF16` (`2160x1440`)
 *   so cold start skips decompressing ~50 MiB of 4320x2880/Float32 source grids and ~18.7M JS loop iterations.
 * - `/map/terrain_noise_256.bin` (`TTDNS001`, raw binary):
 *   pre-baked `256x256` RGB8 seamless OpenSimplex2S noise (`RC-W6BT152-05`) removed from the JS entry bundle.
 *
 * Zero `three`, DOM, React, or Node dependencies.
 */

export const TERRAIN_TARGET_BIN_URL = "/map/terrain_target_v1.bin";
export const TERRAIN_NOISE_BIN_URL = "/map/terrain_noise_256.bin";

export const TERRAIN_TARGET_MAGIC = "TTDTRN01";
export const TERRAIN_TARGET_VERSION = 1;
export const TERRAIN_TARGET_HEADER_BYTES = 48;

export const TERRAIN_NOISE_MAGIC = "TTDNS001";
export const TERRAIN_NOISE_VERSION = 1;
export const TERRAIN_NOISE_HEADER_BYTES = 20;

export const FLAG_HAS_RIVER = 1 << 0;
export const FLAG_HAS_RELIEF = 1 << 1;
export const FLAG_HAS_COAST_FINE = 1 << 2;

const REQUIRED_FLAGS = FLAG_HAS_RIVER | FLAG_HAS_RELIEF;
const VALID_FLAGS_MASK = REQUIRED_FLAGS | FLAG_HAS_COAST_FINE;

const CRC32_TABLE: Uint32Array = (() => {
  const table = new Uint32Array(256);
  for (let i = 0; i < 256; i += 1) {
    let c = i;
    for (let k = 0; k < 8; k += 1) {
      c = (c & 1) !== 0 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    }
    table[i] = c >>> 0;
  }
  return table;
})();

/** Computes standard IEEE 802.3 CRC32 over `bytes[offset .. offset + length)`. */
export function computeCrc32(bytes: Uint8Array, offset = 0, length = bytes.byteLength - offset): number {
  let crc = 0xffffffff;
  const end = Math.min(bytes.byteLength, offset + length);
  for (let i = offset; i < end; i += 1) {
    const idx = (crc ^ (bytes[i] ?? 0)) & 0xff;
    crc = (CRC32_TABLE[idx] ?? 0) ^ (crc >>> 8);
  }
  return (crc ^ 0xffffffff) >>> 0;
}

function writeAscii(dst: Uint8Array, offset: number, text: string): void {
  for (let i = 0; i < text.length; i += 1) {
    dst[offset + i] = text.charCodeAt(i) & 0xff;
  }
}

function matchesAscii(src: Uint8Array, offset: number, expected: string): boolean {
  if (offset + expected.length > src.byteLength) return false;
  for (let i = 0; i < expected.length; i += 1) {
    if (src[offset + i] !== expected.charCodeAt(i)) return false;
  }
  return true;
}

export interface TerrainTargetPayload {
  readonly riverW: number;
  readonly riverH: number;
  readonly reliefW: number;
  readonly reliefH: number;
  readonly coastW: number;
  readonly coastH: number;
  readonly metaSlices: number;
  readonly riverR8: Uint8Array;
  readonly reliefRgba: Uint8Array;
  readonly coastFineF16: Uint16Array | null;
}

/** Encodes pre-baked target-resolution terrain layers into a checksummed `TTDTRN01` buffer. */
export function encodeTerrainTargetBin(payload: TerrainTargetPayload): Uint8Array {
  const riverBytes = payload.riverR8;
  const reliefBytes = payload.reliefRgba;
  const coastByteLen = payload.coastFineF16 !== null ? payload.coastFineF16.length * 2 : 0;

  const totalLen =
    TERRAIN_TARGET_HEADER_BYTES + riverBytes.byteLength + reliefBytes.byteLength + coastByteLen;
  const out = new Uint8Array(totalLen);
  const view = new DataView(out.buffer, out.byteOffset, out.byteLength);

  let flags = REQUIRED_FLAGS;
  if (coastByteLen > 0) flags |= FLAG_HAS_COAST_FINE;

  writeAscii(out, 0, TERRAIN_TARGET_MAGIC);
  view.setUint32(8, TERRAIN_TARGET_VERSION, true);
  view.setUint32(12, flags, true);
  view.setUint16(16, payload.riverW, true);
  view.setUint16(18, payload.riverH, true);
  view.setUint16(20, payload.reliefW, true);
  view.setUint16(22, payload.reliefH, true);
  view.setUint16(24, payload.coastW, true);
  view.setUint16(26, payload.coastH, true);
  view.setUint16(28, payload.metaSlices, true);
  view.setUint16(30, 0, true);
  view.setUint32(32, riverBytes.byteLength, true);
  view.setUint32(36, reliefBytes.byteLength, true);
  view.setUint32(40, coastByteLen, true);

  let cursor = TERRAIN_TARGET_HEADER_BYTES;
  out.set(riverBytes, cursor);
  cursor += riverBytes.byteLength;
  out.set(reliefBytes, cursor);
  cursor += reliefBytes.byteLength;
  if (payload.coastFineF16 !== null && coastByteLen > 0) {
    for (let i = 0; i < payload.coastFineF16.length; i += 1) {
      view.setUint16(cursor + i * 2, payload.coastFineF16[i] ?? 0, true);
    }
  }

  const checksum = computeCrc32(out, TERRAIN_TARGET_HEADER_BYTES, totalLen - TERRAIN_TARGET_HEADER_BYTES);
  view.setUint32(44, checksum, true);
  return out;
}

/**
 * Decodes and validates a `TTDTRN01` pre-baked terrain payload.
 * Returns `null` on magic/version/dimension/length/CRC32 mismatch so callers fall back cleanly.
 */
export function decodeTerrainTargetBin(
  bytes: Uint8Array,
  expected?: {
    readonly riverW: number;
    readonly riverH: number;
    readonly reliefW: number;
    readonly reliefH: number;
    readonly coastW: number;
    readonly coastH: number;
  },
): TerrainTargetPayload | null {
  if (bytes.byteLength < TERRAIN_TARGET_HEADER_BYTES) return null;
  if (!matchesAscii(bytes, 0, TERRAIN_TARGET_MAGIC)) return null;

  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const version = view.getUint32(8, true);
  if (version !== TERRAIN_TARGET_VERSION) return null;

  const flags = view.getUint32(12, true);
  if ((flags & ~VALID_FLAGS_MASK) !== 0 || (flags & REQUIRED_FLAGS) !== REQUIRED_FLAGS) {
    return null;
  }

  const riverW = view.getUint16(16, true);
  const riverH = view.getUint16(18, true);
  const reliefW = view.getUint16(20, true);
  const reliefH = view.getUint16(22, true);
  const coastW = view.getUint16(24, true);
  const coastH = view.getUint16(26, true);
  if (riverW === 0 || riverH === 0 || reliefW === 0 || reliefH === 0) return null;

  const metaSlices = view.getUint16(28, true);
  const riverLen = view.getUint32(32, true);
  const reliefLen = view.getUint32(36, true);
  const coastLen = view.getUint32(40, true);
  const storedCrc = view.getUint32(44, true);

  if (expected !== undefined) {
    if (
      riverW !== expected.riverW ||
      riverH !== expected.riverH ||
      reliefW !== expected.reliefW ||
      reliefH !== expected.reliefH ||
      coastW !== expected.coastW ||
      coastH !== expected.coastH
    ) {
      return null;
    }
  }

  if (riverLen !== riverW * riverH || reliefLen !== reliefW * reliefH * 4) return null;
  const hasCoast = (flags & FLAG_HAS_COAST_FINE) !== 0;
  if (hasCoast) {
    if (coastW === 0 || coastH === 0 || coastLen !== coastW * coastH * 2) return null;
  } else if (coastLen !== 0) {
    return null;
  }

  const expectedTotal = TERRAIN_TARGET_HEADER_BYTES + riverLen + reliefLen + coastLen;
  if (bytes.byteLength !== expectedTotal) return null;

  const actualCrc = computeCrc32(bytes, TERRAIN_TARGET_HEADER_BYTES, expectedTotal - TERRAIN_TARGET_HEADER_BYTES);
  if (actualCrc !== storedCrc) return null;

  let cursor = TERRAIN_TARGET_HEADER_BYTES;
  const riverR8 = bytes.slice(cursor, cursor + riverLen);
  cursor += riverLen;
  const reliefRgba = bytes.slice(cursor, cursor + reliefLen);
  cursor += reliefLen;

  let coastFineF16: Uint16Array | null = null;
  if (hasCoast) {
    const count = coastW * coastH;
    coastFineF16 = new Uint16Array(count);
    for (let i = 0; i < count; i += 1) {
      coastFineF16[i] = view.getUint16(cursor + i * 2, true);
    }
  }

  return {
    riverW,
    riverH,
    reliefW,
    reliefH,
    coastW,
    coastH,
    metaSlices,
    riverR8,
    reliefRgba,
    coastFineF16,
  };
}

/** Encodes `size x size` RGB8 seamless terrain noise into a checksummed `TTDNS001` buffer. */
export function encodeTerrainNoiseBin(rgb: Uint8Array, size: number): Uint8Array {
  const expectedRgb = size * size * 3;
  if (rgb.byteLength !== expectedRgb) {
    throw new Error(`Expected ${expectedRgb} RGB bytes for ${size}x${size} noise, got ${rgb.byteLength}`);
  }
  const out = new Uint8Array(TERRAIN_NOISE_HEADER_BYTES + expectedRgb);
  const view = new DataView(out.buffer, out.byteOffset, out.byteLength);
  writeAscii(out, 0, TERRAIN_NOISE_MAGIC);
  view.setUint32(8, TERRAIN_NOISE_VERSION, true);
  view.setUint16(12, size, true);
  view.setUint16(14, 3, true);
  out.set(rgb, TERRAIN_NOISE_HEADER_BYTES);
  view.setUint32(16, computeCrc32(out, TERRAIN_NOISE_HEADER_BYTES, expectedRgb), true);
  return out;
}

/**
 * Decodes and validates a `TTDNS001` binary noise payload into an RGBA8 (`alpha = 255`) buffer.
 * Returns `null` on magic/version/size/CRC32 mismatch.
 */
export function decodeTerrainNoiseBin(bytes: Uint8Array, expectedSize = 256): Uint8Array | null {
  if (bytes.byteLength < TERRAIN_NOISE_HEADER_BYTES) return null;
  if (!matchesAscii(bytes, 0, TERRAIN_NOISE_MAGIC)) return null;
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const version = view.getUint32(8, true);
  const size = view.getUint16(12, true);
  const channels = view.getUint16(14, true);
  const storedCrc = view.getUint32(16, true);
  if (version !== TERRAIN_NOISE_VERSION || size !== expectedSize || channels !== 3) return null;

  const expectedRgb = size * size * 3;
  if (bytes.byteLength !== TERRAIN_NOISE_HEADER_BYTES + expectedRgb) return null;
  if (computeCrc32(bytes, TERRAIN_NOISE_HEADER_BYTES, expectedRgb) !== storedCrc) return null;

  const rgba = new Uint8Array(size * size * 4);
  for (let i = TERRAIN_NOISE_HEADER_BYTES, j = 0; j < rgba.length; i += 3, j += 4) {
    rgba[j] = bytes[i] ?? 0;
    rgba[j + 1] = bytes[i + 1] ?? 0;
    rgba[j + 2] = bytes[i + 2] ?? 0;
    rgba[j + 3] = 255;
  }
  return rgba;
}
