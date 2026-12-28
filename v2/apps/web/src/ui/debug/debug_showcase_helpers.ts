/**
 * Shared showcase constants, `FighterLookDto` factory, and canonical v2 `ShowcaseRowBuilder`
 * shared by `debug_showcase_core.ts` and `debug_showcase_extra.ts`.
 */

import type { FightPlaybackView, FighterLookDto, LogRowDto } from "@ttd/bridge-types";
import type { SimLogKind } from "../../audio/combat_row_state.js";
import { toLivingElementSlug, type DebugConsoleBundle } from "./debug_console_data.js";

export const DUMMY_HP_MAX = 999_999_999;
export const DUMMY_QI_MAX = 999_999;

export const DUMMY_ELEMENTS: readonly string[] = [
  "fire", "ice", "earth", "metal", "wood", "water", "wind", "thunder", "chaos", "soul", "phys",
];

/** Exact 20 curated arts from legacy `debug_console.gd:_DUMMY_ALL_CURATED`. */
export const DUMMY_ALL_CURATED: readonly string[] = [
  "answering-cut", "apricot-second-spring", "flint-volley", "ice-toll-stamp",
  "a-thousand-sleeves", "ambush-talisman", "aftershock-slam", "earth-mountain-presses-sky",
  "metal-golden-coin-rain", "corona-lance-of-totality", "stilled-instant", "water-abyss-seal-descends",
  "wind-heron-takes-wing", "tribulation-seal", "blade-thousand-cut-return", "ash-feather-gale",
  "umbral-eclipse-shroud", "soul-song-seal-thousand-string-dirge", "returning-light", "penumbra-mirror-ward",
];

/** Friendly display names for flagship rigged fighters & beasts. */
export const FIGHTER_DISPLAY_NAMES: Readonly<Record<string, string>> = {
  lang_hong_tieu: "Lăng Hồng Tiêu", so_ngoc_ho: "Sở Ngọc Hồ", mac_tam_phong: "Mạc Tam Phong",
  cao_thiet_nhai: "Cao Thiết Nhai", tieu_lac_anh: "Tiêu Lạc Anh", tong_toa_van: "Tống Tỏa Vân",
  mai_le_tuyen: "Mai Lệ Tuyền", bac_dich_thanh: "Bắc Địch Thành", doan_ngoc_hanh: "Đoàn Ngọc Hạnh",
  hung_phan_vu: "Hùng Phàn Vũ", bach_ho_vuong: "Bạch Hổ Vương", han_suong_lang: "Hàn Sương Lang",
  huyen_bang_quy: "Huyền Băng Quy", loi_van_ky: "Lôi Vân Kỳ", thanh_phong_bang: "Thanh Phong Bằng",
  thuong_hai_giao: "Thương Hải Giao", xich_diem_loan: "Xích Diễm Loan", bich_lam_dieu: "Bích Lam Điểu",
};

/** Formats a snake_case fighter/beast key into a readable title when absent from `FIGHTER_DISPLAY_NAMES`. */
export function prettySlugName(slug: string): string {
  const clean = slug.trim().toLowerCase();
  const known = FIGHTER_DISPLAY_NAMES[clean];
  if (known !== undefined) return known;
  return clean
    .replace(/^family_/, "")
    .split(/[_-]+/)
    .filter((w) => w.length > 0)
    .map((w) => (w[0] ? w[0].toUpperCase() + w.slice(1) : w))
    .join(" ");
}

/** Builds a valid `FighterLookDto` with Living Fighters metadata populated cleanly. */
export function makeShowcaseLook(
  side: "A" | "B",
  overrides: Partial<FighterLookDto> = {},
): FighterLookDto {
  const el = overrides.element ?? (side === "A" ? "fire" : "ice");
  const hpMax = overrides.hp_max ?? 24_000;
  const qiMax = overrides.qi_max ?? 12_000;
  const castKey = overrides.cast_key !== undefined ? overrides.cast_key : null;
  const defaultPortrait = castKey !== null && castKey.length > 0 ? `/assets/portraits/cast/${castKey}.webp` : null;
  return {
    side,
    person_id: overrides.person_id ?? null,
    name: overrides.name ?? (side === "A" ? "Lăng Hồng Tiêu" : "Sở Ngọc Hồ"),
    realm_index: overrides.realm_index ?? 4,
    portrait_path: overrides.portrait_path !== undefined ? overrides.portrait_path : defaultPortrait,
    element: el,
    hp_max: hpMax, qi_max: qiMax,
    hp_end: overrides.hp_end ?? hpMax, qi_end: overrides.qi_end ?? qiMax,
    dealt: overrides.dealt ?? 0, healed: overrides.healed ?? 0, ward_paid: overrides.ward_paid ?? 0,
    down: overrides.down ?? false, fled: overrides.fled ?? false,
    cast_key: castKey,
    gender: overrides.gender ?? "female",
    is_beast: overrides.is_beast ?? false,
    species: overrides.species ?? null,
    boss_id: overrides.boss_id ?? null,
    is_tribulation: overrides.is_tribulation ?? false,
    is_player: overrides.is_player ?? (side === "A"),
    fighter_preset: overrides.fighter_preset ?? null,
    weapon_type: overrides.weapon_type ?? "sword",
    root_elements: overrides.root_elements ?? [toLivingElementSlug(el)],
    ward_style_hint: overrides.ward_style_hint ?? null,
  };
}

export interface HitRowSpec {
  readonly raw: number;
  readonly post: number;
  readonly targetHp: number;
  readonly targetQi: number;
  readonly actorHp: number;
  readonly actorQi: number;
  readonly crit?: boolean | undefined;
  readonly soaked?: number | undefined;
  readonly drained?: number | undefined;
  readonly hitKind?: string | undefined;
  readonly vfxKey?: string | null | undefined;
  readonly sfxKey?: string | null | undefined;
}

/** Deterministic canonical v2 `LogRowDto` builder enforcing `combat_row_state.ts` layouts. */
export class ShowcaseRowBuilder {
  private readonly rows: LogRowDto[] = [];
  private readonly vfxKeys = new Set<string>();
  private readonly sfxKeys = new Set<string>();

  add(
    tMs: number,
    kind: SimLogKind,
    side: "A" | "B",
    name: string,
    values: readonly number[],
    other: "A" | "B" | null = null,
    hitKind = "",
    vfxRecipeKey: string | null = null,
    sfxCueKey: string | null = null,
  ): void {
    if (vfxRecipeKey !== null && vfxRecipeKey.length > 0) this.vfxKeys.add(vfxRecipeKey);
    if (sfxCueKey !== null && sfxCueKey.length > 0) this.sfxKeys.add(sfxCueKey);
    this.rows.push({
      index: this.rows.length,
      t_ms: Math.max(0, Math.round(tMs)),
      kind,
      side,
      other,
      hit_kind: hitKind,
      name,
      values: [...values],
      vfx_recipe_key: vfxRecipeKey,
      sfx_cue_key: sfxCueKey,
    });
  }

  pulse(tMs: number, side: "A" | "B", hp: number, qi: number): void {
    this.add(tMs, "pulse", side, "", [hp, qi]);
  }

  art(
    tMs: number, side: "A" | "B", artId: string, qiCost: number,
    actorHp: number, actorQi: number, vfxKey?: string,
  ): void {
    this.add(tMs, "art", side, artId, [qiCost, actorHp, actorQi], null, "", vfxKey ?? artId);
  }

  hit(tMs: number, side: "A" | "B", other: "A" | "B", name: string, spec: HitRowSpec): void {
    const vals = [
      spec.raw, spec.post, spec.targetHp, spec.targetQi, spec.actorHp, spec.actorQi,
      spec.crit ? 1 : 0, spec.soaked ?? 0, 0, spec.drained ?? 0,
    ];
    this.add(
      tMs, "hit", side, name, vals, other, spec.hitKind ?? "elem",
      spec.vfxKey !== undefined ? spec.vfxKey : name, spec.sfxKey ?? null,
    );
  }

  /** Emits canonical v2 ward raise: `effect` + `name: "ward_raise:<ward_id>"` + `[left, untilMs, barId, cap, fresh]`. */
  wardRaise(
    tMs: number, side: "A" | "B", wardId: string, left: number,
    untilMs: number, barId: number, cap?: number, fresh = 1,
  ): void {
    this.add(tMs, "effect", side, `ward_raise:${wardId}`, [left, untilMs, barId, cap ?? left, fresh]);
  }

  talWard(tMs: number, side: "A" | "B", talId: string, amount: number, untilMs = -1): void {
    this.add(tMs, "tal_ward", side, talId, [amount, untilMs], null, "", talId);
  }

  status(tMs: number, side: "A" | "B", other: "A" | "B", statusName: string, stacks: number, untilMs: number): void {
    this.add(tMs, "status", side, statusName, [stacks, untilMs], other);
  }

  stacks(
    tMs: number, side: "A" | "B", other: "A" | "B", element: string,
    count: number, untilMs: number, isBuff: boolean,
  ): void {
    this.add(tMs, "stacks", side, element, [count, untilMs, isBuff ? 1 : 0], other);
  }

  cleanse(tMs: number, side: "A" | "B", other: "A" | "B", name: string, removed = 4): void {
    this.add(tMs, "cleanse", side, name, [removed], other);
  }

  down(tMs: number, side: "A" | "B", subName = "down"): void {
    this.add(tMs, "down", side, subName, []);
  }

  /** Emits canonical v2 cull row with culled defender's side in `row.side` (matching Rust `defeat.rs:93`). */
  cull(tMs: number, victimSide: "A" | "B", attackerSide: "A" | "B", name: string, dmg: number): void {
    this.add(tMs, "cull", victimSide, name, [dmg], attackerSide, "elem", name);
  }

  finish(durationMs: number): {
    readonly rows: LogRowDto[];
    readonly durationMs: number;
    readonly vfxKeys: string[];
    readonly sfxKeys: string[];
  } {
    const sorted = this.rows
      .slice()
      .sort((a, b) => a.t_ms - b.t_ms || a.index - b.index)
      .map((row, idx) => ({ ...row, index: idx }));
    const maxRowMs = sorted.reduce((acc, r) => Math.max(acc, r.t_ms), 0);
    return {
      rows: sorted,
      durationMs: Math.max(durationMs, maxRowMs + 400),
      vfxKeys: Array.from(this.vfxKeys),
      sfxKeys: Array.from(this.sfxKeys),
    };
  }
}

export interface ShowcaseFightOptions {
  readonly fightId: string;
  readonly sideA: FighterLookDto;
  readonly sideB: FighterLookDto;
  readonly builder: ShowcaseRowBuilder;
  readonly durationMs: number;
  readonly winCode?: string;
  readonly ending?: number;
  readonly seed?: string;
}

/** Finalizes a `ShowcaseRowBuilder` + two fighter looks into a complete `FightPlaybackView`. */
export function makeShowcaseFight(opts: ShowcaseFightOptions): FightPlaybackView {
  const { rows, durationMs, vfxKeys, sfxKeys } = opts.builder.finish(opts.durationMs);
  return {
    fight_id: opts.fightId,
    seed: opts.seed ?? "8888",
    win_code: opts.winCode ?? "A",
    ending: opts.ending ?? 0,
    duration_ms: durationMs,
    side_a: opts.sideA,
    side_b: opts.sideB,
    log_rows: rows,
    autopsy: [],
    missed_casts: [],
    vfx_recipe_keys: vfxKeys,
    sfx_cue_keys: sfxKeys,
  };
}

/** Resolves an art ID if present in `bundle.vfxRecipes.arts`, otherwise falls back to first matching tier. */
export function resolveArtId(
  preferred: string,
  bundle: DebugConsoleBundle,
  fallbackTier?: number,
  used?: Set<string>,
): string {
  if (preferred in bundle.vfxRecipes.arts && !used?.has(preferred)) {
    used?.add(preferred);
    return preferred;
  }
  for (const id of bundle.artIds) {
    if (used?.has(id)) continue;
    const rec = bundle.vfxRecipes.arts[id];
    if (fallbackTier === undefined || (rec?.tier ?? 1) === fallbackTier) {
      used?.add(id);
      return id;
    }
  }
  return preferred;
}

export function tierDamage(tier: number, idx: number): number {
  return (tier >= 3 ? 2100 : tier === 2 ? 1200 : 650) + (idx % 4) * 140;
}

export function tierCost(tier: number): number {
  return tier >= 3 ? 160 : tier === 2 ? 95 : 45;
}

/** Resolves a rigged fighter key from `fighters.json` by exact, substring, or `"random"`. */
export function resolveFighterKey(
  query: string | undefined,
  bundle: DebugConsoleBundle,
  fallback: string,
): string {
  const q = (query ?? "").trim().toLowerCase();
  if (q.length === 0) return fallback;
  if (q === "random" && bundle.fighterKeys.length > 0) {
    return bundle.fighterKeys[Math.floor(Math.random() * bundle.fighterKeys.length)] ?? fallback;
  }
  if (q in bundle.fighters.fighters) return q;
  return bundle.fighterKeys.find((k) => k.includes(q)) ?? fallback;
}

/** Resolves a rigged spirit-beast key from `fighters.json` by exact, substring, or `"random"`. */
export function resolveBeastKey(
  query: string | undefined,
  bundle: DebugConsoleBundle,
  fallback = "bach_ho_vuong",
): string {
  const q = (query ?? "").trim().toLowerCase();
  if (q.length === 0) return bundle.beastKeys.includes(fallback) ? fallback : (bundle.beastKeys[0] ?? fallback);
  if (q === "random" && bundle.beastKeys.length > 0) {
    return bundle.beastKeys[Math.floor(Math.random() * bundle.beastKeys.length)] ?? fallback;
  }
  if (bundle.beastKeys.includes(q)) return q;
  return bundle.beastKeys.find((k) => k.includes(q)) ?? (bundle.beastKeys[0] ?? fallback);
}
