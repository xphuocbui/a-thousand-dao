/**
 * Pure guard presets, predicate types, trivial-guard detector, and rule serializer
 * for `CharacterGuardInspector`.
 *
 * Strictly zero JSX, zero raw `#hex`/`rgb`/`hsl`, zero `as any`.
 */

export interface GuardPredicate {
  readonly read: "own.hp_share" | "own.qi_share" | "foe.hp_share" | "fight.time";
  readonly op: "<=" | "<" | ">=" | ">";
  readonly value: number;
}

export interface GuardPresetSpec {
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly ruleExpr: string;
  readonly predicates: readonly GuardPredicate[];
}

export const GUARD_PRESET_SPECS: readonly GuardPresetSpec[] = [
  { id: "always", en: "Always (On Ready)", vi: "Luôn kích hoạt", zh: "就绪即发", ruleExpr: "always", predicates: [] },
  {
    id: "emergency_hp",
    en: "Emergency (HP <= 30%)",
    vi: "Khẩn cấp (Khí huyết <= 30%)",
    zh: "危急保命（气血 <= 30%）",
    ruleExpr: "hp_le_30",
    predicates: [{ read: "own.hp_share", op: "<=", value: 0.3 }],
  },
  {
    id: "low_hp",
    en: "Low HP (HP <= 50%)",
    vi: "Khí huyết thấp (<= 50%)",
    zh: "低气血（<= 50%）",
    ruleExpr: "hp_le_50",
    predicates: [{ read: "own.hp_share", op: "<=", value: 0.5 }],
  },
  {
    id: "low_power",
    en: "Low Power (Qi <= 50%)",
    vi: "Linh lực thấp (<= 50%)",
    zh: "低灵力（<= 50%）",
    ruleExpr: "own.qi_share<=0.50",
    predicates: [{ read: "own.qi_share", op: "<=", value: 0.5 }],
  },
  {
    id: "mid_fight",
    en: "Mid Fight (Time >= 6s)",
    vi: "Giữa trận (>= 6 giây)",
    zh: "中盘爆发（>= 6 秒）",
    ruleExpr: "after_6s",
    predicates: [{ read: "fight.time", op: ">=", value: 6 }],
  },
  {
    id: "finisher",
    en: "Finisher (Foe HP <= 35%)",
    vi: "Kết liễu (Địch <= 35% máu)",
    zh: "斩杀（敌方气血 <= 35%）",
    ruleExpr: "foe_hp_le_35",
    predicates: [{ read: "foe.hp_share", op: "<=", value: 0.35 }],
  },
];

export const GUARD_READ_OPTIONS: readonly {
  readonly id: GuardPredicate["read"];
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly isPct: boolean;
}[] = [
  { id: "own.hp_share", en: "Own Health %", vi: "Khí huyết bản thân %", zh: "自身气血 %", isPct: true },
  { id: "own.qi_share", en: "Own Spiritual Power %", vi: "Linh lực bản thân %", zh: "自身灵力 %", isPct: true },
  { id: "foe.hp_share", en: "Foe Health %", vi: "Khí huyết đối thủ %", zh: "敌方气血 %", isPct: true },
  { id: "fight.time", en: "Fight Time (s)", vi: "Thời gian trận (giây)", zh: "斗法时长（秒）", isPct: false },
];

export const GUARD_OPS: readonly GuardPredicate["op"][] = ["<=", "<", ">=", ">"];

/** Returns true when a guard rule string is trivially always-firing (risky on Phù Bảo). */
export function isTrivialGuardRule(rule: string | null | undefined): boolean {
  const clean = (rule ?? "").trim().toLowerCase();
  return clean.length === 0 || clean === "always" || clean === "true" || clean === "auto";
}

/** Formats 1–2 predicates + combinator into a readable guard expression. */
export function serializeGuardPredicates(
  preds: readonly GuardPredicate[],
  combinator: "AND" | "OR",
): string {
  if (preds.length === 0) return "always";
  return preds
    .map((p) => {
      const val = p.read === "fight.time" ? `${Math.round(p.value)}s` : `${Math.round(p.value * 100)}%`;
      return `${p.read} ${p.op} ${val}`;
    })
    .join(` ${combinator} `);
}

/** Canonical Rust-accepted `VALID_TALISMAN_GUARDS` IDs. */
export const CANONICAL_RUST_GUARD_IDS: ReadonlySet<string> = new Set([
  "auto",
  "always",
  "hp_le_50",
  "hp_le_30",
  "hp_lt_50",
  "hp_lt_25",
  "qi_ge_25",
  "qi_ge_40",
  "qi_ge_65",
  "foe_hp_le_35",
  "cleanse_any",
  "after_6s",
  "manual",
]);

/**
 * Serializes 1–2 predicates + AND/OR combinator into a compound guard clause string
 * accepted verbatim by Rust `is_valid_talisman_guard` (`refining_talisman_guards.rs`),
 * preserving operator polarity, thresholds, 2nd predicate, and combinator.
 */
export function serializeRustGuardExpr(
  preds: readonly GuardPredicate[],
  combinator: "AND" | "OR",
): string {
  if (preds.length === 0) return "always";
  return preds
    .map((p) => {
      const rhs =
        p.read === "fight.time"
          ? String(Math.max(0, Number(p.value.toFixed(2))))
          : Math.max(0, Math.min(1, p.value)).toFixed(2);
      return `${p.read}${p.op}${rhs}`;
    })
    .join(` ${combinator} `);
}

/**
 * Legacy helper kept for single-predicate display/mapping; compound custom guards
 * should use `serializeRustGuardExpr` so no predicate, combinator, or polarity is lost.
 */
export function resolveCanonicalGuardId(
  preds: readonly GuardPredicate[],
  combinator: "AND" | "OR" = "AND",
): string {
  return serializeRustGuardExpr(preds, combinator);
}
