/**
 * Pure IEEE-754 binary16 (half-float) packers for WebGL2 linear-filterable `R16F` textures.
 * Zero `three` / `react` dependencies.
 */

const F32_BUF = new Float32Array(1);
const U32_VIEW = new Uint32Array(F32_BUF.buffer);

/** Converts a JS number into an IEEE-754 binary16 bit pattern (`Uint16`) with round-to-nearest-even. */
export function floatToHalf(value: number): number {
  if (Number.isNaN(value)) return 0x7e00;
  F32_BUF[0] = value;
  const x = U32_VIEW[0] ?? 0;
  const sign = (x >> 16) & 0x8000;
  const exp = ((x >> 23) & 0xff) - 127 + 15;
  let mant = x & 0x007fffff;

  if (exp <= 0) {
    if (exp < -10) return sign;
    mant = (mant | 0x00800000) >> (1 - exp);
    return sign | ((mant + 0x00000fff + ((mant >> 13) & 1)) >> 13);
  }
  if (exp >= 31) {
    return sign | 0x7c00;
  }
  return sign | ((exp << 10) + ((mant + 0x00000fff + ((mant >> 13) & 1)) >> 13));
}

/** Packs `2160x1440` raw float32 signed coastal distance (`coast.bin`) into `R16F`. */
export function packSignedCoastHalf(
  coastRaw: Uint8Array | null,
  fineW: number,
  fineH: number,
): Uint16Array | null {
  const count = fineW * fineH;
  if (coastRaw === null || coastRaw.byteLength < count * 4) {
    return null;
  }
  const view = new DataView(coastRaw.buffer, coastRaw.byteOffset, coastRaw.byteLength);
  const out = new Uint16Array(count);
  for (let i = 0; i < count; i += 1) {
    const d = view.getFloat32(i * 4, true);
    out[i] = floatToHalf(Number.isFinite(d) ? Math.max(-64, Math.min(64, d)) : 32);
  }
  return out;
}

/** Packs `540x360` signed elevation metres into `R16F` for full ocean bathymetry below -200 m. */
export function packSignedElevHalf(elevMeters: Int16Array): Uint16Array {
  const out = new Uint16Array(elevMeters.length);
  for (let i = 0; i < elevMeters.length; i += 1) {
    out[i] = floatToHalf(elevMeters[i] ?? 0);
  }
  return out;
}
