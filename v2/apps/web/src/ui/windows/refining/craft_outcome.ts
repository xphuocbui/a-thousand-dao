/**
 * Structured craft-outcome plumbing shared by Refining, Alchemy and Talismans (`T-048`).
 *
 * `dispatchWindowCommand` flattens replies to `{ ok, message }` and drops
 * `craft_outcome`, so crafting screens post through the session's serialized queue here and
 * read the server's `CraftOutcomeDto` directly. No outcome is ever inferred from message text:
 * a failed roll is an accepted command (`ok: true`) with `succeeded: false`, while a wire
 * error means the command was refused and nothing was consumed.
 */

import type { Command, CraftOutcomeDto, WireReply } from "@ttd/bridge-types";
import type { UiLang, WindowCommandResult } from "../../components/index.js";
import { humanizeSlug, uiText } from "../../components/panel_styles.js";
import { wireReplyToCommandResult } from "../../components/window_runtime_helpers.js";
import { AFFIX_DISPLAY_LABELS, GRADE_LABELS } from "./refining_labels.js";

export type RefiningOutcomeKind =
  | "success"
  | "crit"
  | "safe_fail"
  | "cracked_billet"
  | "natal_attuned"
  | "stepped";

const OUTCOME_KINDS: ReadonlySet<string> = new Set<RefiningOutcomeKind>([
  "success",
  "crit",
  "safe_fail",
  "cracked_billet",
  "natal_attuned",
  "stepped",
]);

/** Dao craft whose level and XP an operation trains. */
export type CraftDiscipline = "refining" | "alchemy" | "talisman";

/** Command result that keeps the authoritative `CraftOutcomeDto`. */
export interface CraftCommandResult extends WindowCommandResult {
  readonly craftOutcome: CraftOutcomeDto | null;
}

/** Session queue used to post commands (`useSimSession().postCommand`). */
export type PostCraftCommand = (command: Command) => Promise<WireReply>;

export type RefiningFxCue = "alchemy" | "refining" | "craft_masterwork";
export type RefiningSfxCue = "craft_forge" | "craft_pill";
export type RunRefiningAction = (req: CraftRunRequest<RefiningFxCue, RefiningSfxCue>) => Promise<void>;

/** One player craft action: the commands to post in order plus its presentation cues. */
export interface CraftRunRequest<Fx extends string = string, Sfx extends string = string> {
  readonly commands: readonly Command[];
  readonly fxCue?: Fx;
  readonly sfxCue?: Sfx;
  /** Name shown when a failed roll carries no item name. */
  readonly targetName?: string;
  /** True when the result card may offer to repeat exactly the same commands. */
  readonly repeatable?: boolean;
}

/** Aggregate result of a [`CraftRunRequest`]. */
export interface CraftRunResult {
  readonly status: WindowCommandResult;
  readonly outcomes: readonly { readonly outcome: CraftOutcomeDto; readonly message: string }[];
}

/** View model rendered by `RefiningOutcomeModal`. */
export interface RefiningOutcomePayload {
  readonly outcome: RefiningOutcomeKind;
  readonly isNatal?: boolean;
  readonly op?: string;
  readonly discipline?: CraftDiscipline;
  readonly itemName: string;
  readonly tierLabel: string;
  readonly gradeLabel?: string | null;
  readonly qty?: number;
  readonly rolledStats: readonly string[];
  readonly oddsPct: number;
  readonly fuelBurnedLt: number;
  readonly commissionFeeLt: number;
  readonly refundLt?: number;
  readonly xpGained: number;
  readonly leveledUp: boolean;
  readonly oldLevel: number;
  readonly newLevel: number;
  readonly exhaustionSeasons?: number;
  readonly message: string;
}

/** Reads the structured outcome from an action ack or a season report (`DrawTalisman`). */
export function craftOutcomeFromReply(reply: WireReply): CraftOutcomeDto | null {
  if (reply.kind === "action_ack" || reply.kind === "season_report") return reply.craft_outcome ?? null;
  return null;
}

/** Posts one craft command and keeps its structured outcome. */
export async function postCraftCommand(post: PostCraftCommand, command: Command): Promise<CraftCommandResult> {
  try {
    const reply = await post(command);
    return { ...wireReplyToCommandResult(reply), craftOutcome: craftOutcomeFromReply(reply) };
  } catch (err: unknown) {
    return {
      ok: false,
      message: err instanceof Error ? err.message : String(err),
      errorCode: "sim_fault",
      craftOutcome: null,
    };
  }
}

/** Posts every command in order, stopping at the first refusal and keeping earlier outcomes. */
export async function runCraftCommands(
  post: PostCraftCommand,
  commands: readonly Command[],
): Promise<CraftRunResult> {
  const outcomes: { readonly outcome: CraftOutcomeDto; readonly message: string }[] = [];
  let status: WindowCommandResult = { ok: false, message: "", errorCode: "no_command" };
  for (const command of commands) {
    const res = await postCraftCommand(post, command);
    status = { ok: res.ok, message: res.message, errorCode: res.errorCode };
    if (res.craftOutcome !== null) outcomes.push({ outcome: res.craftOutcome, message: res.message });
    if (!res.ok) break;
  }
  return { status, outcomes };
}

/** Maps an operation slug onto the discipline whose XP it trains. */
export function craftDisciplineForOp(op: string): CraftDiscipline {
  if (op === "alchemy_craft") return "alchemy";
  if (op === "draw_talisman" || op === "seal_phu_bao") return "talisman";
  return "refining";
}

/** Localized discipline name (`Khí Đạo` / `Đan Đạo` / `Phù Đạo`). */
export function formatCraftDiscipline(discipline: CraftDiscipline, lang: UiLang): string {
  if (discipline === "alchemy") return uiText(lang, "Đan Đạo", "Đan Đạo", "丹道");
  if (discipline === "talisman") return uiText(lang, "Phù Đạo", "Phù Đạo", "符道");
  return uiText(lang, "Khí Đạo", "Khí Đạo", "器道");
}

/** Refining and drawing number tiers from T0; alchemy recipes and Phù Bảo seals from T1. */
function outcomeTierLabel(outcome: CraftOutcomeDto): string {
  if (typeof outcome.tier !== "number" || !Number.isFinite(outcome.tier)) return "";
  const oneBased = outcome.op === "alchemy_craft" || outcome.op === "seal_phu_bao";
  return `T${Math.max(0, Math.trunc(outcome.tier)) + (oneBased ? 1 : 0)}`;
}

function outcomeGradeLabel(outcome: CraftOutcomeDto, lang: UiLang): string | null {
  if (!outcome.succeeded || typeof outcome.grade !== "number") return null;
  if (outcome.op === "alchemy_craft") {
    return uiText(lang, `Quality ${outcome.grade}`, `Phẩm chất ${outcome.grade}`, `丹质 ${outcome.grade}`);
  }
  const grade = GRADE_LABELS[Math.trunc(outcome.grade)];
  return grade === undefined ? null : uiText(lang, grade.en, grade.vi, grade.zh);
}

/** Localizes a server stat chip for display; unknown chips are shown exactly as sent. */
export function formatRolledStatChip(chip: string, lang: UiLang): string {
  const art = /^Art: (.+)$/.exec(chip)?.[1];
  if (art !== undefined) return uiText(lang, `Art: ${humanizeSlug(art)}`, `Tuyệt kỹ: ${humanizeSlug(art)}`, `招式：${humanizeSlug(art)}`);
  const sealed = /^Sealed: (.+)$/.exec(chip)?.[1];
  if (sealed !== undefined) return uiText(lang, `Sealed: ${humanizeSlug(sealed)}`, `Phong ấn: ${humanizeSlug(sealed)}`, `封印：${humanizeSlug(sealed)}`);
  const charges = /^Charges: (\d+)$/.exec(chip)?.[1];
  if (charges !== undefined) return uiText(lang, `Charges: ${charges}`, `Số lần dùng: ${charges}`, `可用次数：${charges}`);
  const pills = /^Yield (\d+) pill\(s\)$/.exec(chip)?.[1];
  if (pills !== undefined) return uiText(lang, `Yield: ${pills}`, `Sản lượng: ${pills}`, `产出：${pills}`);
  const sheets = /^Yield (\d+)x T\d+$/.exec(chip)?.[1];
  if (sheets !== undefined) return uiText(lang, `Sheets: ${sheets}`, `Số lá: ${sheets}`, `张数：${sheets}`);
  const affix = /^([a-z_]+)( \+[\d.]+)?$/.exec(chip);
  const label = affix?.[1] !== undefined ? AFFIX_DISPLAY_LABELS[affix[1]] : undefined;
  if (label !== undefined) return `${uiText(lang, label.en, label.vi, label.zh)}${affix?.[2] ?? ""}`;
  return chip;
}

/** Quality is already shown as the grade pill, so its duplicate chip is dropped. */
function visibleStatChips(outcome: CraftOutcomeDto, lang: UiLang): readonly string[] {
  return outcome.rolled_stats
    .filter((chip) => !(outcome.op === "alchemy_craft" && /^Quality Q\d+$/.test(chip)))
    .map((chip) => formatRolledStatChip(chip, lang));
}

/** Builds the result-card view model purely from the server's `CraftOutcomeDto`. */
export function buildRefiningOutcomePayload(params: {
  readonly outcome: CraftOutcomeDto;
  readonly lang: UiLang;
  readonly targetName?: string | undefined;
  readonly message?: string | undefined;
}): RefiningOutcomePayload {
  const { outcome, lang } = params;
  const kind: RefiningOutcomeKind = OUTCOME_KINDS.has(outcome.outcome)
    ? (outcome.outcome as RefiningOutcomeKind)
    : outcome.succeeded
      ? "success"
      : "cracked_billet";
  const rawName = (outcome.item_name ?? "").trim();
  // An unnamed forge is stored as "Forged <slug> T<n>", so the localized recipe name is shown instead.
  const serverName = params.targetName !== undefined && /^Forged [a-z_]+ T\d+$/.test(rawName) ? "" : rawName;
  return {
    outcome: kind,
    isNatal: kind === "natal_attuned",
    op: outcome.op,
    discipline: craftDisciplineForOp(outcome.op),
    itemName: serverName.length > 0 ? serverName : (params.targetName ?? humanizeSlug(outcome.op)),
    tierLabel: outcomeTierLabel(outcome),
    gradeLabel: outcomeGradeLabel(outcome, lang),
    qty: outcome.qty,
    rolledStats: visibleStatChips(outcome, lang),
    oddsPct: outcome.odds_pct,
    fuelBurnedLt: outcome.fuel_lt,
    commissionFeeLt: outcome.fee_lt,
    refundLt: outcome.refund_lt,
    xpGained: Math.round(outcome.xp_gained * 10) / 10,
    leveledUp: outcome.leveled_up,
    oldLevel: outcome.old_skill_level,
    newLevel: outcome.new_skill_level,
    exhaustionSeasons: outcome.exhaustion_seasons,
    message: params.message ?? "",
  };
}

/** A mid-job kiln step has no product, so it gets a status line instead of a result card. */
export function isInterimStep(outcome: CraftOutcomeDto): boolean {
  return outcome.outcome === "stepped";
}

/** One-line localized status for the workbench notice bar. */
export function describeCraftOutcome(payload: RefiningOutcomePayload, lang: UiLang): string {
  const name = payload.itemName;
  switch (payload.outcome) {
    case "crit":
      return uiText(lang, `Critical craft: ${name}.`, `Chế tác chí mạng: ${name}.`, `暴击成品：${name}。`);
    case "safe_fail":
      return uiText(lang, `${name}: the attempt failed, the original is intact.`, `${name}: thất bại, vật gốc còn nguyên.`, `${name}：失手，原物无损。`);
    case "cracked_billet":
      return uiText(lang, `${name}: the attempt failed.`, `${name}: chế tác thất bại.`, `${name}：炼制失败。`);
    case "natal_attuned":
      return uiText(lang, `${name} is now your natal artifact.`, `${name} đã thành bản mệnh.`, `${name}已祭炼为本命。`);
    case "stepped":
      return uiText(lang, `Kiln advanced one season (${payload.rolledStats.join(", ")}).`, `Lò đã qua một mùa (${payload.rolledStats.join(", ")}).`, `炉中工序推进一季（${payload.rolledStats.join("，")}）。`);
    default:
      return uiText(lang, `Crafted ${name}.`, `Đã chế tác ${name}.`, `已制成${name}。`);
  }
}

function commandMaterialIds(command: Command): readonly string[] {
  if (command.kind === "refining_op") return command.material_ids;
  if (command.kind === "run_turn_verb") {
    const catalyst = command.catalyst_id ?? "";
    return [...(command.manual_material_ids ?? []), ...(catalyst.length > 0 ? [catalyst] : [])];
  }
  return [];
}

/**
 * Explains why the last craft cannot be repeated right now, or `null` when it can.
 * Checked against live inventory, balance and season time, never against the old snapshot.
 */
export function craftAgainBlockReason(params: {
  readonly commands: readonly Command[];
  readonly ownedQty: (itemId: string) => number;
  readonly balanceLt: number;
  readonly lastCostLt: number;
  readonly focusRemainingPct: number | null;
  readonly focusNeededPct: number;
  readonly recipeReady?: (recipeId: string) => boolean;
  readonly lang: UiLang;
}): string | null {
  const { commands, lang } = params;
  const needed = new Map<string, number>();
  for (const command of commands) {
    for (const id of commandMaterialIds(command)) needed.set(id, (needed.get(id) ?? 0) + 1);
    if (
      command.kind === "craft_action" &&
      params.recipeReady !== undefined &&
      !params.recipeReady(command.recipe_id)
    ) {
      return uiText(lang, "Not enough herbs left.", "Không còn đủ dược liệu.", "药材不足。");
    }
  }
  for (const [id, qty] of needed) {
    if (params.ownedQty(id) < qty) {
      return uiText(lang, "Those materials are used up.", "Nguyên liệu đó đã hết.", "所用材料已耗尽。");
    }
  }
  if (params.focusRemainingPct !== null && params.focusRemainingPct + 1e-6 < params.focusNeededPct) {
    return uiText(lang, "No season time left.", "Đã hết thời gian mùa này.", "本季时间已用尽。");
  }
  if (params.balanceLt < params.lastCostLt) {
    return uiText(lang, "Not enough Spirit Stones.", "Không đủ Linh Thạch.", "灵石不足。");
  }
  return null;
}
