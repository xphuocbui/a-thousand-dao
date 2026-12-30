/**
 * Pure per-source fight tables for Autopsy Tab 2 (`T-014`), matching v1
 * `FightPlayback.compute_autopsy_breakdowns` (`src/ui/fight/fight_playback.gd`).
 *
 * Every table describes `playerSide` only. Amounts come from the fight log; ward, body-shield,
 * healing and fatigue totals come from the host's per-side telemetry when it is on the wire.
 */

import type { FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import { postMitigationDamage } from "../../../audio/combat_row_state.js";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { trFight } from "./fight_l10n.js";
import { computeHitBreakdownNumbers } from "./fight_log_rows.js";
import { prettyChannelSlug } from "./fight_verdict_data.js";

export type AutopsyTableId = "dealt" | "incoming" | "qi_spent" | "sustain";

export interface AutopsyTableRow {
  readonly id: string;
  readonly label: string;
  readonly amount: number;
  /** Number of log rows behind `amount`; `0` when it is a host total with no per-event count. */
  readonly count: number;
  /** Share of the table total, `0..1`. */
  readonly share: number;
}

export interface AutopsyTable {
  readonly id: AutopsyTableId;
  readonly total: number;
  /** Largest first; ties keep a stable id order. */
  readonly rows: readonly AutopsyTableRow[];
}

type Bucket = Map<string, { readonly label: string; amount: number; count: number }>;

const DAMAGE_KINDS = new Set(["hit", "soul", "tick", "reflect", "return"]);

function add(bucket: Bucket, id: string, label: string, amount: number, count = 1): void {
  if (!Number.isFinite(amount) || amount <= 0) return;
  const cur = bucket.get(id);
  if (cur === undefined) bucket.set(id, { label, amount, count });
  else {
    cur.amount += amount;
    cur.count += count;
  }
}

function toTable(id: AutopsyTableId, bucket: Bucket): AutopsyTable {
  let total = 0;
  for (const e of bucket.values()) total += e.amount;
  const rows = [...bucket.entries()]
    .map(([rowId, e]) => ({ id: rowId, ...e, share: total > 0 ? e.amount / total : 0 }))
    .sort((a, b) => b.amount - a.amount || (a.id < b.id ? -1 : 1));
  return { id, total, rows };
}

/** Side a combat row lands on: `other` when logged, else the actor's opponent. */
function targetSide(row: LogRowDto): "A" | "B" {
  return row.other === "A" || row.other === "B" ? row.other : row.side === "A" ? "B" : "A";
}

function damageSource(row: LogRowDto, lang: SupportedUiLocale): readonly [id: string, label: string] {
  const name = row.name.trim();
  if (row.kind === "hit") {
    const src = name || row.hit_kind.trim() || "basic";
    return [src, prettyChannelSlug(src)];
  }
  const kindLabel =
    row.kind === "tick"
      ? trFight(lang, "over time", "duy trì", "持续")
      : row.kind === "soul"
        ? trFight(lang, "soul", "thần hồn", "神魂")
        : row.kind === "reflect"
          ? trFight(lang, "Reflected damage", "Sát thương phản", "反伤")
          : trFight(lang, "Returned damage", "Sát thương trả lại", "返还伤害");
  if (name.length === 0) {
    return [row.kind, row.kind === "tick" || row.kind === "soul" ? prettyChannelSlug(kindLabel) : kindLabel];
  }
  return [`${row.kind}:${name}`, `${prettyChannelSlug(name)} (${kindLabel})`];
}

/** Builds the four Autopsy tables (Damage Dealt, Incoming, Spiritual Power Spent, Mitigation & Sustain). */
export function buildAutopsyTables(
  playback: FightPlaybackView | null,
  playerSide: "A" | "B",
  lang: SupportedUiLocale = "en",
): readonly AutopsyTable[] {
  if (playback === null) return [];
  const look = playerSide === "A" ? playback.side_a : playback.side_b;
  const dealt: Bucket = new Map();
  const incoming: Bucket = new Map();
  const qi: Bucket = new Map();
  const sustain: Bucket = new Map();
  let wardSoak = 0;
  let bodySoak = 0;
  let stopped = 0;
  let stoppedHits = 0;
  let fatigueLogged = 0;
  let fatigueRows = 0;

  for (const row of playback.log_rows) {
    if (row.kind === "art") {
      // `values[0]` is the Spiritual Power part of the cost; Health costs never enter it.
      if (row.side === playerSide) add(qi, row.name || "art", prettyChannelSlug(row.name || "art"), row.values[0] ?? 0);
      continue;
    }
    if (row.kind === "fatigue") {
      if (row.side === playerSide) {
        fatigueLogged += postMitigationDamage(row);
        fatigueRows += 1;
      }
      continue;
    }
    if (!DAMAGE_KINDS.has(row.kind)) continue;
    const target = targetSide(row);
    if (row.kind === "hit" && target === playerSide) {
      wardSoak += Math.max(0, row.values[7] ?? 0);
      bodySoak += Math.max(0, row.values[8] ?? 0);
      // Standing wards stop damage for Spiritual Power without soaking it, so it shows only in this gap.
      const cut = computeHitBreakdownNumbers(row).stoppedByResBlock;
      stopped += cut;
      if (cut > 0) stoppedHits += 1;
    }
    const [id, label] = damageSource(row, lang);
    if (target === playerSide) add(incoming, id, label, postMitigationDamage(row));
    else if (row.side === playerSide) add(dealt, id, label, postMitigationDamage(row));
  }

  add(
    incoming,
    "fatigue",
    trFight(lang, "Fatigue", "Kiệt Sức", "力竭"),
    look.fatigue_damage ?? fatigueLogged,
    look.fatigue_ticks ?? fatigueRows,
  );
  add(qi, "ward", trFight(lang, "Ward upkeep", "Duy trì hộ thuẫn", "护盾维持"), look.ward_paid, 0);
  add(sustain, "mitigated", trFight(lang, "Stopped by wards, resistance and block", "Chặn bởi hộ thuẫn, kháng và đỡ đòn", "护罩、抗性与格挡减免"), stopped, stoppedHits);
  add(sustain, "ward_absorbed", trFight(lang, "Absorbed by ward shields", "Linh thuẫn hấp thụ", "灵盾吸收"), look.ward_shield_soaked ?? wardSoak, 0);
  add(sustain, "body_absorbed", trFight(lang, "Absorbed by body shield", "Hộ thể hấp thụ", "护体盾吸收"), look.body_shield_soaked ?? bodySoak, 0);
  add(sustain, "healed", trFight(lang, "Health restored", "Khí huyết hồi phục", "恢复气血"), look.healed, 0);

  return [toTable("dealt", dealt), toTable("incoming", incoming), toTable("qi_spent", qi), toTable("sustain", sustain)];
}

/** Localized reason an art did not fire; covers every token `sim-combat` records (`act.rs`, `act_pay.rs`). */
export function formatMissedCastReason(reason: string, lang: SupportedUiLocale): string {
  switch (reason.trim().toLowerCase()) {
    case "oom":
    case "no_qi":
    case "low_qi":
    case "insufficient_qi":
      return trFight(lang, "No Qi", "Thiếu linh lực", "灵力不足");
    case "low_hp":
    case "no_hp":
      return trFight(lang, "Low Health", "Thiếu khí huyết", "气血不足");
    case "cooldown":
    case "on_cooldown":
      return trFight(lang, "Cooldown", "Đang hồi chiêu", "冷却中");
    case "stunned":
    case "cc":
    case "incapacitated":
      return trFight(lang, "Stunned", "Bị choáng", "受控无法施法");
    case "silenced":
    case "suppressed":
      return trFight(lang, "Silenced", "Bị cấm pháp", "被禁法");
    case "sealed":
      return trFight(lang, "Sealed", "Bị phong ấn", "被封印");
    case "sealed_qi":
      return trFight(lang, "Qi Sealed", "Linh lực bị phong", "灵力被封");
    case "soul_locked":
      return trFight(lang, "Soul Locked", "Thần hồn bị khóa", "神魂被锁");
    case "guard":
    case "ai_guard":
      return trFight(lang, "Guard Not Met", "Chưa đạt điều kiện", "守御条件未满足");
    case "held":
    case "held_rest":
      return trFight(lang, "Held", "Đang giữ chiêu", "蓄势保留");
    case "pool_empty":
      return trFight(lang, "Pool Empty", "Cạn nguồn lực", "资源耗尽");
    case "no_charges":
    case "out_of_charges":
    case "stock_empty":
      return trFight(lang, "No Charges", "Hết lượt dùng", "次数耗尽");
    case "channeling":
    case "stopped":
    case "hesitated":
      return trFight(lang, "Busy", "Đang bận", "施法受阻");
    default:
      return prettyChannelSlug(reason);
  }
}
