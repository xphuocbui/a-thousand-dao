/**
 * Pure world-space polyline generators for all 26+ custom v1 formation array figures
 * (`src/ui/formations/formation_board.gd:_figure_lines`, lines 1650-2026).
 */

export interface RawDiagramFigureSpec {
  readonly shape: string;
  readonly c?: readonly [number, number];
  readonly from?: readonly [number, number];
  readonly to?: readonly [number, number];
  readonly points?: readonly (readonly [number, number])[];
  readonly closed?: boolean;
  readonly r?: number;
  readonly r0?: number;
  readonly r1?: number;
  readonly a0?: number;
  readonly a1?: number;
  readonly amp?: number;
  readonly waves?: number;
  readonly turns?: number;
  readonly n?: number;
  readonly step?: number;
  readonly w?: number;
  readonly h?: number;
  readonly leaves?: number;
  readonly gap?: number;
  readonly horizontal?: boolean;
  readonly rings?: number;
  readonly spokes?: number;
  readonly size?: number;
  readonly sag?: number;
  readonly len?: number;
  readonly arms?: number;
}

const DEG2RAD = Math.PI / 180;
const TAU = Math.PI * 2;

function pt2(arr: readonly [number, number] | undefined): readonly [number, number] {
  return arr !== undefined && arr.length >= 2 ? [Number(arr[0]) || 0, Number(arr[1]) || 0] : [0, 0];
}

function arcWorld(cx: number, cy: number, rx: number, a0: number, a1: number, step = 8, ry = -1): [number, number][] {
  const out: [number, number][] = [];
  const yr = ry < 0 ? rx : ry;
  for (let a = a0; a <= a1 + 0.01; a += step) {
    out.push([cx + rx * Math.cos(a * DEG2RAD), cy + yr * Math.sin(a * DEG2RAD)]);
  }
  return out;
}

/** Mulberry32: the same scatter on every draw. */
function seededRandom(seed: number): () => number {
  let s = seed;
  return () => {
    s = (s + 0x6d2b79f5) | 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** Generates raw world-space polylines for all 26+ v1 formation array figure shapes. */
export function generateFigureWorldPolylines(f: RawDiagramFigureSpec): readonly (readonly [number, number][])[] {
  const lines: [number, number][][] = [];
  const [cx, cy] = pt2(f.c);
  const [ax, ay] = pt2(f.from);
  const [bx, by] = pt2(f.to);
  const r = f.r ?? 1;
  const n = Math.max(1, Math.round(f.n ?? 4));
  const seg = (p0: [number, number], p1: [number, number]): void => { lines.push([p0, p1]); };

  switch (f.shape) {
    case "circle": lines.push(arcWorld(cx, cy, r, 0, 360, 8)); break;
    case "arc": lines.push(arcWorld(cx, cy, r, f.a0 ?? 0, f.a1 ?? 180, 8)); break;
    case "poly":
    case "chevron": {
      const pts: [number, number][] = (f.points ?? []).map((p) => [p[0], p[1]]);
      if (f.closed && pts.length > 0) pts.push([...pts[0]!]);
      if (pts.length >= 2) lines.push(pts);
      break;
    }
    case "wave": {
      const dx = bx - ax; const dy = by - ay;
      const len = Math.max(1e-4, Math.hypot(dx, dy));
      const nx = -dy / len; const ny = dx / len;
      const amp = f.amp ?? 0.25; const waves = f.waves ?? 2;
      const pts: [number, number][] = [];
      for (let i = 0; i <= 40; i += 1) {
        const t = i / 40;
        const s = amp * Math.sin(t * waves * TAU);
        pts.push([ax + dx * t + nx * s, ay + dy * t + ny * s]);
      }
      lines.push(pts);
      break;
    }
    case "spiral": {
      const r0 = f.r0 ?? 0.2; const r1 = f.r1 ?? 1.2; const turns = f.turns ?? 2;
      const pts: [number, number][] = [];
      for (let i = 0; i <= 80; i += 1) {
        const t = i / 80; const rr = r0 + (r1 - r0) * t;
        pts.push([cx + rr * Math.cos(t * turns * TAU), cy + rr * Math.sin(t * turns * TAU)]);
      }
      lines.push(pts);
      break;
    }
    case "taiji": {
      lines.push(arcWorld(cx, cy, r, 0, 360, 8));
      const s: [number, number][] = [];
      for (let k = 90; k >= -90; k -= 10) s.push([cx + (r / 2) * Math.cos(k * DEG2RAD), cy - r / 2 + (r / 2) * Math.sin(k * DEG2RAD)]);
      for (let k = 270; k >= 90; k -= 10) s.push([cx + (r / 2) * Math.cos(k * DEG2RAD), cy + r / 2 + (r / 2) * Math.sin(k * DEG2RAD)]);
      lines.push(s);
      break;
    }
    case "star": {
      const step = Math.max(1, Math.round(f.step ?? 2));
      const pts: [number, number][] = [];
      for (let i = 0; i <= n; i += 1) {
        const ang = (-90 + (360 * ((i * step) % n)) / n) * DEG2RAD;
        pts.push([cx + r * Math.cos(ang), cy + r * Math.sin(ang)]);
      }
      lines.push(pts);
      break;
    }
    case "rays": {
      const a0 = (f.a0 ?? 0) * DEG2RAD; const a1 = (f.a1 ?? 360) * DEG2RAD;
      const denom = (f.a1 ?? 360) - (f.a0 ?? 0) >= 360 ? n : Math.max(1, n - 1);
      const r0 = f.r0 ?? 0.2; const r1 = f.r1 ?? 1.2;
      for (let i = 0; i < n; i += 1) {
        const ang = a0 + ((a1 - a0) * i) / denom;
        seg([cx + r0 * Math.cos(ang), cy + r0 * Math.sin(ang)], [cx + r1 * Math.cos(ang), cy + r1 * Math.sin(ang)]);
      }
      break;
    }
    case "trigrams": {
      for (let i = 0; i < 8; i += 1) {
        const ang = -Math.PI / 2 + (TAU * i) / 8;
        const px = cx + r * Math.cos(ang); const py = cy + r * Math.sin(ang);
        const tx = -Math.sin(ang); const ty = Math.cos(ang);
        for (let row = 0; row < 3; row += 1) {
          const off = (row - 1) * 0.07;
          const ox = px + Math.cos(ang) * off; const oy = py + Math.sin(ang) * off;
          if ((i >> row) & 1) {
            for (const sg of [-1, 1]) seg([ox + tx * 0.04 * sg, oy + ty * 0.04 * sg], [ox + tx * 0.14 * sg, oy + ty * 0.14 * sg]);
          } else seg([ox - tx * 0.14, oy - ty * 0.14], [ox + tx * 0.14, oy + ty * 0.14]);
        }
      }
      break;
    }
    case "petals": {
      const w = f.w ?? 0.4;
      for (let i = 0; i < n; i += 1) {
        const ang = -Math.PI / 2 + (TAU * i) / n;
        const pts: [number, number][] = [];
        for (let k = 0; k <= 360; k += 15) {
          const tt = (k <= 180 ? k : 360 - k) * DEG2RAD;
          const qx = r * Math.sin(tt);
          const qy = w * Math.sin(tt) * (1 - Math.abs(Math.cos(tt))) * 0.9 * (k <= 180 ? 1 : -1);
          pts.push([cx + qx * Math.cos(ang) - qy * Math.sin(ang), cy + qx * Math.sin(ang) + qy * Math.cos(ang)]);
        }
        lines.push(pts);
      }
      break;
    }
    case "wheel": {
      lines.push(arcWorld(cx, cy, r, 0, 360, 10), arcWorld(cx, cy, r * 0.25, 0, 360, 18));
      for (let i = 0; i < n; i += 1) {
        const ang = (TAU * i) / n;
        seg([cx + r * 0.25 * Math.cos(ang), cy + r * 0.25 * Math.sin(ang)], [cx + r * Math.cos(ang), cy + r * Math.sin(ang)]);
      }
      break;
    }
    case "sword": {
      const dx = bx - ax; const dy = by - ay;
      const len = Math.max(1e-4, Math.hypot(dx, dy));
      const ux = dx / len; const uy = dy / len; const nx = -uy; const ny = ux;
      const w = f.w ?? 0.18; const hx = ax + dx * 0.18; const hy = ay + dy * 0.18;
      const tx1 = bx - ux * w * 2 + nx * w * 0.6; const ty1 = by - uy * w * 2 + ny * w * 0.6;
      const tx2 = bx - ux * w * 2 - nx * w * 0.6; const ty2 = by - uy * w * 2 - ny * w * 0.6;
      seg([hx + nx * w, hy + ny * w], [tx1, ty1]); seg([tx1, ty1], [bx, by]);
      seg([bx, by], [tx2, ty2]); seg([tx2, ty2], [hx - nx * w, hy - ny * w]);
      seg([hx + nx * w * 2.6, hy + ny * w * 2.6], [hx - nx * w * 2.6, hy - ny * w * 2.6]);
      seg([ax, ay], [hx, hy]);
      break;
    }
    case "branch": {
      const stem: [number, number][] = [];
      for (let i = 0; i <= 24; i += 1) {
        const t = i / 24;
        stem.push([ax + (bx - ax) * t + 0.15 * Math.sin(t * 6), ay + (by - ay) * t]);
      }
      lines.push(stem);
      const leaves = Math.max(1, Math.round(f.leaves ?? 4));
      for (let k = 0; k < leaves; k += 1) {
        const q = stem[Math.min(24, Math.floor(((k + 1) * 24) / (leaves + 1)))]!;
        const sg = k % 2 ? 1 : -1;
        lines.push([q, [q[0] + sg * 0.45, q[1] - 0.15], [q[0] + sg * 0.2, q[1] - 0.3], q]);
      }
      break;
    }
    case "zigzag": {
      const dx = bx - ax; const dy = by - ay;
      const len = Math.max(1e-4, Math.hypot(dx, dy));
      const nx = -dy / len; const ny = dx / len; const amp = f.amp ?? 0.25;
      const pts: [number, number][] = [];
      for (let i = 0; i <= n; i += 1) {
        const off = i === 0 || i === n ? 0 : i % 2 ? 1 : -1;
        pts.push([ax + (dx * i) / n + nx * amp * off, ay + (dy * i) / n + ny * amp * off]);
      }
      lines.push(pts);
      break;
    }
    case "mountains": {
      const h = f.h ?? 0.6;
      const pts: [number, number][] = [];
      for (let i = 0; i < n; i += 1) {
        const x0 = ax + ((bx - ax) * i) / n; const x1 = ax + ((bx - ax) * (i + 1)) / n;
        pts.push([x0, ay], [(x0 + x1) / 2, ay - h * (0.8 + 0.2 * (i % 2))]);
      }
      pts.push([bx, by]);
      lines.push(pts); seg([ax, ay], [bx, by]);
      break;
    }
    case "gates": {
      for (let k = 0; k < 4; k += 1) {
        const ang = (Math.PI / 2) * k;
        const gx = cx + r * Math.cos(ang); const gy = cy + r * Math.sin(ang);
        const tx = -Math.sin(ang); const ty = Math.cos(ang);
        const ox = Math.cos(ang) * 0.25; const oy = Math.sin(ang) * 0.25;
        lines.push([
          [gx + tx * 0.28 + ox, gy + ty * 0.28 + oy], [gx + tx * 0.28, gy + ty * 0.28],
          [gx - tx * 0.28, gy - ty * 0.28], [gx - tx * 0.28 + ox, gy - ty * 0.28 + oy],
        ]);
      }
      break;
    }
    case "strings": {
      const gap = f.gap ?? 0.22;
      for (let i = 0; i < n; i += 1) {
        if (f.horizontal) seg([ax, ay + gap * i], [bx, by + gap * i]);
        else seg([ax + gap * i, ay], [bx + gap * i, by]);
      }
      break;
    }
    case "flame": {
      for (const sc of [1.0, 0.6]) {
        const rr = r * sc; const pts: [number, number][] = [];
        for (let k = -180; k <= 180; k += 15) {
          const tt = k * DEG2RAD;
          pts.push([cx + rr * Math.sin(tt) * (0.6 + 0.4 * Math.cos(tt)), cy - rr * 1.4 * (0.5 - 0.5 * Math.cos(tt)) + rr * 0.5]);
        }
        lines.push(pts);
      }
      break;
    }
    case "crystal": {
      for (let i = 0; i < 6; i += 1) {
        const ang = (TAU * i) / 6 - Math.PI / 2;
        seg([cx, cy], [cx + r * Math.cos(ang), cy + r * Math.sin(ang)]);
        for (const fr of [0.45, 0.7]) {
          const mx = cx + r * fr * Math.cos(ang); const my = cy + r * fr * Math.sin(ang);
          for (const da of [0.5, -0.5]) seg([mx, my], [mx + 0.25 * r * Math.cos(ang + da), my + 0.25 * r * Math.sin(ang + da)]);
        }
      }
      break;
    }
    case "net": {
      const rings = Math.max(1, Math.round(f.rings ?? 3));
      const spokes = Math.max(3, Math.round(f.spokes ?? 8));
      for (let k = 1; k <= rings; k += 1) lines.push(arcWorld(cx, cy, (r * k) / rings, 0, 360, 12));
      for (let i = 0; i < spokes; i += 1) {
        const ang = (TAU * i) / spokes;
        seg([cx, cy], [cx + r * Math.cos(ang), cy + r * Math.sin(ang)]);
      }
      break;
    }
    case "cloud": {
      for (const [ex, ey, er] of [[-0.5, 0.1, 0.45], [0, -0.2, 0.55], [0.5, 0.1, 0.45]] as const) {
        const pts: [number, number][] = [];
        for (let k = 0; k <= 540; k += 20) {
          const rr = er * r * (1 - k / 900);
          pts.push([cx + ex * r + rr * Math.cos(k * DEG2RAD), cy + ey * r + rr * Math.sin(k * DEG2RAD)]);
        }
        lines.push(pts);
      }
      break;
    }
    case "bell": {
      const bellPts: readonly [number, number][] = [
        [-0.25, -1], [-0.35, -0.6], [-0.45, 0.2], [-0.75, 0.75],
        [0.75, 0.75], [0.45, 0.2], [0.35, -0.6], [0.25, -1], [-0.25, -1],
      ];
      lines.push(bellPts.map(([qx, qy]) => [cx + qx * r, cy + qy * r]));
      seg([cx - 0.6 * r, cy + 0.5 * r], [cx + 0.6 * r, cy + 0.5 * r]);
      lines.push(arcWorld(cx, cy - 1.12 * r, 0.12 * r, 0, 360, 30));
      break;
    }
    case "crescent": {
      const pts = arcWorld(cx, cy, r, 60, 300, 10);
      for (let a2 = 285; a2 >= 75; a2 -= 10) {
        pts.push([cx + 0.45 * r + r * 0.8 * Math.cos(a2 * DEG2RAD), cy + r * 0.8 * Math.sin(a2 * DEG2RAD)]);
      }
      lines.push(pts);
      break;
    }
    case "grid": {
      const sz = f.size ?? 2; const half = sz / 2;
      for (let i = 0; i <= n; i += 1) {
        const v = -half + (sz * i) / n;
        seg([cx + v, cy - half], [cx + v, cy + half]); seg([cx - half, cy + v], [cx + half, cy + v]);
      }
      break;
    }
    case "band": {
      const w = f.w ?? 0.3; const sag = f.sag ?? 0.2;
      for (const off of [-w / 2, w / 2]) {
        const pts: [number, number][] = [];
        for (let i = 0; i <= 24; i += 1) {
          const t = i / 24;
          pts.push([ax + (bx - ax) * t, ay + (by - ay) * t + sag * 4 * t * (1 - t) + off]);
        }
        lines.push(pts);
      }
      break;
    }
    case "vajra": {
      const ln = f.len ?? 1.8;
      seg([cx, cy - 0.15], [cx, cy + 0.15]);
      for (const sg of [-1, 1]) {
        for (const dx of [-0.35, 0, 0.35]) {
          lines.push([[cx + dx * 0.4, cy + sg * 0.2], [cx + dx, cy + sg * ln * 0.3], [cx, cy + (sg * ln) / 2]]);
        }
      }
      lines.push(arcWorld(cx, cy, 0.25, 0, 360, 20));
      break;
    }
    case "lanterns": {
      const pts: [number, number][] = [];
      for (let i = 0; i <= 20; i += 1) {
        const t = i / 20;
        pts.push([ax + (bx - ax) * t, ay + (by - ay) * t + 0.25 * Math.sin(t * Math.PI)]);
      }
      lines.push(pts);
      for (let i = 0; i < n; i += 1) {
        const t = (i + 0.5) / n;
        const lx = ax + (bx - ax) * t; const ly = ay + (by - ay) * t + 0.25 * Math.sin(t * Math.PI);
        seg([lx, ly], [lx, ly + 0.15]); lines.push(arcWorld(lx, ly + 0.3, 0.12, 0, 360, 30, 0.16));
      }
      break;
    }
    case "drill": {
      const w = f.w ?? 0.5; const turns = f.turns ?? 3;
      lines.push([[ax, ay - w / 2], [bx, by], [ax, ay + w / 2], [ax, ay - w / 2]]);
      const pts: [number, number][] = [];
      for (let i = 0; i <= 40; i += 1) {
        const t = i / 40;
        pts.push([ax + (bx - ax) * t, ay + (w / 2) * (1 - t) * Math.sin(t * turns * TAU)]);
      }
      lines.push(pts);
      break;
    }
    case "wings": {
      for (const sg of [-1, 1]) {
        for (let k = 0; k < 3; k += 1) {
          const fr = [1.0, 0.75, 0.5][k]!; const pts: [number, number][] = [];
          for (let i = 0; i <= 16; i += 1) {
            const t = i / 16;
            pts.push([cx + sg * r * fr * t, cy - r * 0.5 * fr * Math.sin(t * Math.PI) + 0.1 * k]);
          }
          lines.push(pts);
        }
      }
      break;
    }
    case "cauldron": {
      lines.push(arcWorld(cx, cy, r, 0, 180, 12, r * 0.75));
      seg([cx - r * 1.05, cy], [cx + r * 1.05, cy]);
      for (const dx of [-0.6, 0, 0.6]) seg([cx + dx * r, cy + r * 0.65], [cx + dx * r * 1.15, cy + r * 1.15]);
      for (const sg of [-1, 1]) {
        lines.push([[cx + sg * r * 0.6, cy], [cx + sg * r * 0.65, cy - 0.35 * r], [cx + sg * r * 0.4, cy - 0.35 * r]]);
      }
      break;
    }
    case "swirl": {
      const arms = Math.max(2, Math.round(f.arms ?? 3));
      for (let k = 0; k < arms; k += 1) {
        const ph = (TAU * k) / arms; const pts: [number, number][] = [];
        for (let i = 0; i <= 30; i += 1) {
          const t = i / 30;
          pts.push([cx + r * t * Math.cos(ph + t * 4), cy + r * t * Math.sin(ph + t * 4)]);
        }
        lines.push(pts);
      }
      break;
    }
    case "stars": {
      // v1 scatters dots with a fixed seed; drawn here as small hexagons so they are polylines like the rest.
      const rnd = seededRandom(7);
      for (let i = 0; i < n; i += 1) {
        const ang = rnd() * TAU;
        const rr = r * Math.sqrt(0.05 + 0.95 * rnd());
        lines.push(arcWorld(cx + rr * Math.cos(ang), cy + rr * Math.sin(ang), 0.015 * r, 0, 360, 60));
      }
      break;
    }
    default: break;
  }
  return lines;
}
