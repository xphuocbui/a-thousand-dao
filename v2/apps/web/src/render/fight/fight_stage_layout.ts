/**
 * Exact v1 Duel Scroll stage layout math, per-realm portrait frame apertures,
 * and defeated / side-accent RGB constants (`my-game-oracle/src/ui/fight/fight_screen.gd:75-82`,
 * `src/ui/windows/illustrated.gd:32-38`).
 */

/** Card dimensions matching `frame_portrait_realm_{0..4}.png` (`320x426` = `0.751`). */
export const PORTRAIT_CARD_W = 3.0;
export const PORTRAIT_CARD_H = 4.0;

export interface PortraitPixelSize {
  readonly width: number;
  readonly height: number;
}

/** v1 `PORTRAIT_SIZE_1080 = Vector2(200, 250)` and `PORTRAIT_SIZE_720 = Vector2(145, 180)`. */
export const PORTRAIT_SIZE_1080: PortraitPixelSize = { width: 200, height: 250 };
export const PORTRAIT_SIZE_720: PortraitPixelSize = { width: 145, height: 180 };

/** v1 stage edge margins (`DUEL_MARGIN_H_1080=40`, `DUEL_MARGIN_TOP_1080=42`). */
export const DUEL_MARGIN_H_1080 = 40;
export const DUEL_MARGIN_TOP_1080 = 42;
export const DUEL_MARGIN_H_720 = 24;
export const DUEL_MARGIN_TOP_720 = 18;

/**
 * Exact 5 per-realm portrait aperture rectangles `[left, top, right, bottom]` in top-down UV
 * coordinates from `my-game-oracle/src/ui/windows/illustrated.gd:32-38`.
 */
export const REALM_FRAME_APERTURES: readonly (readonly [number, number, number, number])[] = [
  [0.05, 0.04, 0.95, 0.96],   // 0: Luyện Khí
  [0.07, 0.05, 0.93, 0.94],   // 1: Trúc Cơ
  [0.09, 0.09, 0.91, 0.93],   // 2: Kết Đan
  [0.09, 0.105, 0.91, 0.93],  // 3: Nguyên Anh
  [0.08, 0.15, 0.92, 0.92],   // 4: Hóa Thần
];

/** v1 `DEFEATED_BORDER = Color("#6B2A26")`. */
export const DEFEATED_BORDER_RGB: readonly [number, number, number] = [0.42, 0.165, 0.149];

/** v1 `PortraitSideAccent`: `lerp(#C9A25A, sideColor, 0.65)` for Side A (`#284177`) and Side B (`#8C3318`). */
export const SIDE_A_ACCENT_RGB: readonly [number, number, number] = [0.378, 0.388, 0.427];
export const SIDE_B_ACCENT_RGB: readonly [number, number, number] = [0.633, 0.352, 0.185];

/** Resolves the clamped per-realm aperture tuple `[l, t, r, b]` (`0..4`). */
export function getRealmFrameAperture(realmIndex: number): readonly [number, number, number, number] {
  const idx = Math.min(REALM_FRAME_APERTURES.length - 1, Math.max(0, Math.round(realmIndex)));
  return REALM_FRAME_APERTURES[idx] ?? REALM_FRAME_APERTURES[0]!;
}

export interface FightStageLayout {
  readonly cardScale: number;
  readonly flankOffsetX: number;
  readonly baseY: number;
  readonly cardFramePxW: number;
  readonly cardFramePxH: number;
}

/** Portrait plane depth (`z = 0.25`) used for perspective parallax margin compensation (`W21-06-07`). */
export const PORTRAIT_CARD_Z = 0.25;

/**
 * Computes exact v1 top-pinned portrait placement and scale on the Duel Scroll stage.
 *
 * At 1080p (`1920x431` stage): `200x250` portrait, `marginH = 40px`, `marginTop = 42px`.
 * At 720p (`1280x310` stage): `145x180` portrait, `marginH = 24px`, `marginTop = 18px`.
 * When `cameraDist` is provided, compensates `z = PORTRAIT_CARD_Z` perspective magnification
 * so outer screen margins remain at v1's `40px` (`24px` @720p) instead of collapsing to `~9px`.
 * Preserves `[0.76, 1.08]` `cardScale` invariant across all viewport sizes.
 */
export function computeFightStageLayout(
  stageW: number,
  stageH: number,
  visibleHalfX: number,
  visibleHalfY: number,
  fallbackScale: number,
  cameraDist?: number,
): FightStageLayout {
  const isCompact = stageW < 1500 && stageH < 390;
  const spec = isCompact ? PORTRAIT_SIZE_720 : PORTRAIT_SIZE_1080;
  const marginHPx = isCompact ? DUEL_MARGIN_H_720 : DUEL_MARGIN_H_1080;
  const marginTopPx = isCompact ? DUEL_MARGIN_TOP_720 : DUEL_MARGIN_TOP_1080;

  const depthScale =
    cameraDist !== undefined && Number.isFinite(cameraDist) && cameraDist > PORTRAIT_CARD_Z + 0.5
      ? (cameraDist - PORTRAIT_CARD_Z) / cameraDist
      : 1;
  const effHalfX = visibleHalfX * depthScale;
  const effHalfY = visibleHalfY * depthScale;

  const pxPerWorldY = stageH / Math.max(effHalfY * 2, 0.01);
  // Keep exact v1 pixel-height portraits on real Duel Scroll stages (`stageH <= 560`),
  // while gracefully falling back to `fallbackScale` on tall synthetic test viewports.
  const desiredWorldH = spec.height / Math.max(pxPerWorldY, 1);
  const rawScale = stageH <= 560 ? desiredWorldH / PORTRAIT_CARD_H : fallbackScale;
  const cardScale = Math.min(1.08, Math.max(0.76, rawScale));

  const cardHalfW = PORTRAIT_CARD_W * 0.5 * cardScale;
  const cardHalfH = PORTRAIT_CARD_H * 0.5 * cardScale;
  const marginHWorld = marginHPx / Math.max(pxPerWorldY, 1);
  const marginTopWorld = marginTopPx / Math.max(pxPerWorldY, 1);

  const flankIdeal = Math.max(effHalfX - cardHalfW - marginHWorld, 3.6);
  const flankOffsetX = Math.min(effHalfX - cardHalfW * 0.85, Math.max(3.6, flankIdeal));

  const maxBaseY = Math.max(0.02, effHalfY - cardHalfH - 0.08);
  const minBaseY = Math.min(0.02, -effHalfY + cardHalfH + 0.12);
  const topPinnedY = effHalfY - marginTopWorld - cardHalfH;
  const baseY = stageH <= 560 ? Math.min(maxBaseY, Math.max(minBaseY, topPinnedY)) : 0.02;

  const cardFramePxW = Math.max(48, Math.round(PORTRAIT_CARD_W * cardScale * pxPerWorldY));
  const cardFramePxH = Math.max(64, Math.round(PORTRAIT_CARD_H * cardScale * pxPerWorldY));

  return { cardScale, flankOffsetX, baseY, cardFramePxW, cardFramePxH };
}
