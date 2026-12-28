/**
 * Pure v1-parity helpers for `CharacterInteractTab`: attitude bands, trait-hook
 * metadata from `assets/data/npc_interactions.json`, seasonal focus yield, open
 * loans / remembered flags normalization, and per-verb acceptance score & lock
 * evaluation (`character_window.gd` `_build_interact` / `_build_verb_row`).
 *
 * Strictly zero JSX, zero raw `#hex` literals, zero `as any`, zero `three` imports.
 */

import type { CharacterView, TieRowDto } from "@ttd/bridge-types";
import type { UiLang } from "../../components/index.js";
import { humanizeSlug } from "../../components/index.js";
import { trChar } from "./character_helpers.js";
import type { NpcInteractVerbEntry } from "./character_interact_catalog.js";

export type AttitudeBandId = "hostile" | "cold" | "neutral" | "warm" | "friendly" | "close";

export interface AttitudeBandInfo {
  readonly id: AttitudeBandId;
  readonly label: string;
  readonly tone: "good" | "bad" | "neutral";
}

export interface InteractVerbMeta {
  readonly timeCost: number;
  readonly alwaysAccept: boolean;
  readonly baseScore: number;
  readonly realmGapWeight: number;
  readonly traitHook?: string;
  readonly sourceTrait?: string;
  readonly sourceTraitName?: string;
  readonly side?: "self" | "other" | "either";
  readonly bypassSeasonLimit?: boolean;
  readonly f7Warning?: string;
}

export interface OpenLoanDto {
  readonly amount: number;
  readonly seasons_left?: number;
  readonly status?: string;
}

export interface ServerVerbRow {
  readonly id: string;
  readonly time?: number;
  readonly greyed?: boolean;
  readonly grey_reason?: string;
  readonly disabled?: boolean;
  readonly disabled_reason?: string;
  readonly will_accept?: boolean;
  readonly always_accept?: boolean;
  readonly score?: number;
  readonly score_parts?: ReadonlyArray<{ readonly label?: string; readonly value?: number } | string>;
  readonly threat_chance?: number;
  readonly f7_warning?: string;
  readonly trait_hook?: string;
  readonly source_trait?: string;
  readonly source_trait_name?: string;
  readonly side?: string;
}

/** Optional extended interact snapshot read safely from `CharacterView` once Rust sync lands. */
export interface InteractServerPayload {
  readonly met?: boolean;
  readonly attitude?: number;
  readonly band?: string;
  readonly here?: boolean;
  readonly home?: string;
  readonly archetype?: string;
  readonly is_beast?: boolean;
  readonly owned_by_player?: boolean;
  readonly interactions_used?: number;
  readonly interactions_max?: number;
  readonly season_time_used?: number;
  readonly focus_yield_pct?: number;
  readonly open_loans?: readonly OpenLoanDto[];
  readonly flags?: ReadonlyArray<string | { readonly key?: string; readonly label?: string }>;
  readonly verbs?: readonly ServerVerbRow[];
}

export interface EvaluatedVerbState {
  readonly timeCost: number;
  readonly timeLabel: string;
  readonly traitHook: string;
  readonly sourceTraitName: string;
  readonly traitSide: string;
  readonly locked: boolean;
  readonly lockReason: string;
  readonly willAccept: boolean;
  readonly alwaysAccept: boolean;
  readonly score: number;
  readonly threatChance: number | null;
  readonly statusLabel: string;
  readonly f7Warning: string;
  readonly scoreParts: readonly string[];
}

/** Exact per-verb metadata from `assets/data/npc_interactions.json`. */
export const INTERACT_VERB_META: Readonly<Record<string, InteractVerbMeta>> = {
  greet: { timeCost: 0, alwaysAccept: true, baseScore: 0, realmGapWeight: 0 },
  news: { timeCost: 0, alwaysAccept: false, baseScore: 0, realmGapWeight: 0 },
  about: { timeCost: 0, alwaysAccept: false, baseScore: 0, realmGapWeight: 0 },
  gift: { timeCost: 0, alwaysAccept: true, baseScore: 0, realmGapWeight: 0 },
  work: { timeCost: 0, alwaysAccept: false, baseScore: 0, realmGapWeight: 0 },
  teach: { timeCost: 0.25, alwaysAccept: false, baseScore: -25, realmGapWeight: -5 },
  help: { timeCost: 0, alwaysAccept: false, baseScore: -20, realmGapWeight: -10 },
  trade: { timeCost: 0, alwaysAccept: false, baseScore: 10, realmGapWeight: 0 },
  spar: { timeCost: 0.1, alwaysAccept: false, baseScore: -10, realmGapWeight: -15 },
  threaten: { timeCost: 0, alwaysAccept: false, baseScore: 0, realmGapWeight: 0, f7Warning: "Hostile coercion — raises Heart Demon and damages standing." },
  provoke: { timeCost: 0, alwaysAccept: true, baseScore: 0, realmGapWeight: 0, f7Warning: "Hostile act — may trigger a duel and lowers standing." },
  declare_enmity: { timeCost: 0, alwaysAccept: true, baseScore: 0, realmGapWeight: 0, f7Warning: "Permanent enmity — severs friendly ties." },
  companion: { timeCost: 0, alwaysAccept: false, baseScore: -40, realmGapWeight: -10 },
  disciple: { timeCost: 0, alwaysAccept: false, baseScore: -45, realmGapWeight: -10 },
  brotherhood: { timeCost: 0, alwaysAccept: false, baseScore: -50, realmGapWeight: -10 },
  dao_lu: { timeCost: 0, alwaysAccept: false, baseScore: -70, realmGapWeight: -10 },
  repay: { timeCost: 0, alwaysAccept: true, baseScore: 0, realmGapWeight: 0, bypassSeasonLimit: true },
  call_favour: { timeCost: 0, alwaysAccept: false, baseScore: -10, realmGapWeight: -5 },
  invoke_clan: { timeCost: 0, alwaysAccept: false, baseScore: -5, realmGapWeight: -5, traitHook: "verb:invoke_clan", sourceTrait: "clan_heir", sourceTraitName: "Clan Heir", side: "self" },
  command_mortals: { timeCost: 0, alwaysAccept: false, baseScore: 0, realmGapWeight: 0, traitHook: "verb:command_mortals", sourceTrait: "mortal_noble", sourceTraitName: "Mortal Noble", side: "self" },
  haggle: { timeCost: 0, alwaysAccept: false, baseScore: -5, realmGapWeight: 0, traitHook: "verb:haggle", sourceTrait: "merchant_child", sourceTraitName: "Merchant Child", side: "self" },
  charm: { timeCost: 0, alwaysAccept: false, baseScore: -10, realmGapWeight: 0, traitHook: "verb:charm", sourceTrait: "comely", sourceTraitName: "Comely", side: "self" },
  tempt: { timeCost: 0, alwaysAccept: false, baseScore: -20, realmGapWeight: -5, traitHook: "verb:tempt", sourceTrait: "demonic_path", sourceTraitName: "Demonic Path", side: "self", f7Warning: "Demonic temptation — raises Heart Demon and risks scandal." },
  exhort: { timeCost: 0, alwaysAccept: false, baseScore: -15, realmGapWeight: 0, traitHook: "verb:exhort", sourceTrait: "buddhist_path", sourceTraitName: "Buddhist Path", side: "self" },
  propose_dual_cultivation: { timeCost: 0.25, alwaysAccept: false, baseScore: -30, realmGapWeight: -10, traitHook: "verb:propose_dual_cultivation", sourceTrait: "dual_cultivator", sourceTraitName: "Dual Cultivator", side: "self", f7Warning: "Scandalous proposal — -8 standing if refused." },
  challenge: { timeCost: 0.1, alwaysAccept: false, baseScore: -5, realmGapWeight: -10, traitHook: "verb:challenge", sourceTrait: "duel_seeker", sourceTraitName: "Duel Seeker", side: "self" },
  take_disciple: { timeCost: 0, alwaysAccept: false, baseScore: -30, realmGapWeight: -10, traitHook: "verb:take_disciple", sourceTrait: "teacher_at_heart", sourceTraitName: "Teacher at Heart", side: "self" },
  counsel: { timeCost: 0.1, alwaysAccept: false, baseScore: -10, realmGapWeight: -5, traitHook: "verb:counsel", sourceTrait: "temple_raised", sourceTraitName: "Temple Raised", side: "other" },
  counsel_deviation: { timeCost: 0.1, alwaysAccept: false, baseScore: -15, realmGapWeight: -5, traitHook: "verb:counsel_deviation", sourceTrait: "deviation_survivor", sourceTraitName: "Deviation Survivor", side: "other" },
  ask_history: { timeCost: 0, alwaysAccept: false, baseScore: -5, realmGapWeight: 0, traitHook: "verb:ask_history", sourceTrait: "chronicler", sourceTraitName: "Chronicler", side: "other" },
  share_tea: { timeCost: 0, alwaysAccept: false, baseScore: -5, realmGapWeight: 0, traitHook: "verb:share_tea", sourceTrait: "tea_master", sourceTraitName: "Tea Master", side: "either" },
  exchange_poems: { timeCost: 0, alwaysAccept: false, baseScore: -5, realmGapWeight: 0, traitHook: "verb:exchange_poems", sourceTrait: "poet", sourceTraitName: "Poet", side: "either" },
  play_for: { timeCost: 0, alwaysAccept: false, baseScore: -5, realmGapWeight: 0, traitHook: "verb:play_for", sourceTrait: "qin_player", sourceTraitName: "Qin Player", side: "either" },
  play_go: { timeCost: 0.1, alwaysAccept: false, baseScore: -5, realmGapWeight: 0, traitHook: "verb:play_go", sourceTrait: "go_player", sourceTraitName: "Go Player", side: "either" },
  trade_curio: { timeCost: 0, alwaysAccept: false, baseScore: -10, realmGapWeight: 0, traitHook: "verb:trade_curio", sourceTrait: "collector", sourceTraitName: "Collector", side: "either" },
  wager: { timeCost: 0, alwaysAccept: false, baseScore: -5, realmGapWeight: 0, traitHook: "verb:wager", sourceTrait: "gambler", sourceTraitName: "Gambler", side: "either" },
  drink_with: { timeCost: 0, alwaysAccept: false, baseScore: -5, realmGapWeight: 0, traitHook: "verb:drink_with", sourceTrait: "drinker", sourceTraitName: "Drinker", side: "either" },
};

/** Classifies numeric attitude into v1's 6 `npc_interactions.json` bands. */
export function classifyAttitudeBand(score: number, lang: UiLang): AttitudeBandInfo {
  if (score >= 60) return { id: "close", label: trChar(lang, "Close", "Thân thiết", "挚交"), tone: "good" };
  if (score >= 30) return { id: "friendly", label: trChar(lang, "Friendly", "Hữu hảo", "友善"), tone: "good" };
  if (score >= 10) return { id: "warm", label: trChar(lang, "Warm", "Thiện cảm", "亲近"), tone: "good" };
  if (score >= -9) return { id: "neutral", label: trChar(lang, "Neutral", "Bình thường", "中立"), tone: "neutral" };
  if (score >= -29) return { id: "cold", label: trChar(lang, "Cold", "Lạnh nhạt", "冷淡"), tone: "bad" };
  return { id: "hostile", label: trChar(lang, "Hostile", "Thù địch", "敌视"), tone: "bad" };
}

/** Safely extracts optional server-side interact metadata from `CharacterView`. */
export function readInteractPayload(data: CharacterView): InteractServerPayload {
  const raw: unknown = Reflect.get(data, "interact") ?? Reflect.get(data, "interact_view");
  if (raw !== null && typeof raw === "object") return raw as InteractServerPayload;
  return {};
}

/** Merges server-provided `open_loans` with any positive LT debt on `TieRowDto`. */
export function collectOpenLoans(
  payload: InteractServerPayload,
  tieRow: TieRowDto | null,
): readonly OpenLoanDto[] {
  if (payload.open_loans && payload.open_loans.length > 0) return payload.open_loans;
  if (tieRow !== null && tieRow.debt_lt > 0) {
    return [{ amount: Math.round(tieRow.debt_lt), seasons_left: 8, status: "open" }];
  }
  return [];
}

/** Normalizes remembered flags (`string | { key, label }`) to display strings. */
export function collectRememberedFlags(payload: InteractServerPayload): readonly string[] {
  if (!payload.flags || payload.flags.length === 0) return [];
  const out: string[] = [];
  for (const item of payload.flags) {
    if (typeof item === "string" && item.trim().length > 0) {
      out.push(humanizeSlug(item.trim()));
    } else if (item !== null && typeof item === "object") {
      const label = (item.label ?? item.key ?? "").trim();
      if (label.length > 0) out.push(humanizeSlug(label));
    }
  }
  return out;
}

/** Evaluates acceptance score, odds, trait unlock badge, focus cost, and lock reason for one verb. */
export function evaluateInteractVerb(
  verb: NpcInteractVerbEntry,
  npc: CharacterView,
  player: CharacterView | null,
  attitudeScore: number,
  met: boolean,
  here: boolean,
  usedCount: number,
  maxCount: number,
  eventLocked: boolean,
  lang: UiLang,
  serverRow?: ServerVerbRow,
): EvaluatedVerbState {
  const meta = INTERACT_VERB_META[verb.id] ?? { timeCost: 0, alwaysAccept: false, baseScore: 0, realmGapWeight: 0 };
  const timeCost = serverRow?.time ?? meta.timeCost;
  const timeLabel =
    timeCost > 0
      ? trChar(
          lang,
          `${timeCost.toFixed(2)} season (${Math.round(timeCost * 100)}% focus)`,
          `${timeCost.toFixed(2)} mùa (${Math.round(timeCost * 100)}% tâm lực)`,
          `${timeCost.toFixed(2)} 季（${Math.round(timeCost * 100)}% 专注）`,
        )
      : trChar(lang, "Free", "Miễn phí", "免费");

  const traitHook = serverRow?.trait_hook ?? meta.traitHook ?? "";
  const sourceTrait = serverRow?.source_trait ?? meta.sourceTrait ?? "";
  const sourceTraitName =
    serverRow?.source_trait_name ??
    meta.sourceTraitName ??
    (sourceTrait.length > 0 ? humanizeSlug(sourceTrait) : "");
  const traitSide = serverRow?.side ?? meta.side ?? "";

  const playerTraits = new Set((player?.traits ?? []).map((t) => t.id.toLowerCase()));
  const npcTraits = new Set(npc.traits.map((t) => t.id.toLowerCase()));
  const hasTraitUnlock =
    sourceTrait.length === 0 ||
    (traitSide === "self" && (player === null || playerTraits.has(sourceTrait))) ||
    (traitSide === "other" && npcTraits.has(sourceTrait)) ||
    (traitSide === "either" && (player === null || playerTraits.has(sourceTrait) || npcTraits.has(sourceTrait)));

  let locked = Boolean(serverRow?.greyed || serverRow?.disabled);
  let lockReason = (serverRow?.grey_reason || serverRow?.disabled_reason || "").trim();

  if (!locked && !here) {
    locked = true;
    lockReason = trChar(
      lang,
      `Not here — travel to ${npc.location_name ?? "?"}`,
      `Không ở đây — hãy tới ${npc.location_name ?? "?"}`,
      `不在此处 — 请前往 ${npc.location_name ?? "?"}`,
    );
  } else if (!locked && eventLocked && timeCost > 0) {
    locked = true;
    lockReason = trChar(lang, "An event is waiting", "Có sự kiện đang chờ", "有待处理事件");
  } else if (!locked && !met && verb.id !== "greet") {
    locked = true;
    lockReason = trChar(lang, "Not met yet — Greet first", "Chưa quen biết — hãy Hàn huyên trước", "尚未相识 — 请先拜会");
  } else if (!locked && !meta.bypassSeasonLimit && usedCount >= maxCount) {
    locked = true;
    lockReason = trChar(lang, "Season limit reached", "Đã hết lượt mùa này", "本季互动次数已满");
  } else if (!locked && sourceTrait.length > 0 && !hasTraitUnlock) {
    locked = true;
    lockReason = trChar(
      lang,
      `Requires trait: ${sourceTraitName}`,
      `Cần đặc tính: ${sourceTraitName}`,
      `需要特质：${sourceTraitName}`,
    );
  }

  const realmGap = Math.max(0, npc.realm_index - (player?.realm_index ?? npc.realm_index));
  const computedScore = Math.round(attitudeScore + meta.baseScore + realmGap * meta.realmGapWeight);
  const score = serverRow?.score !== undefined ? Math.round(serverRow.score) : computedScore;
  const alwaysAccept = serverRow?.always_accept ?? meta.alwaysAccept;
  const willAccept = serverRow?.will_accept ?? (alwaysAccept || score >= 0);

  let threatChance: number | null = null;
  if (verb.id === "threaten") {
    if (serverRow?.threat_chance !== undefined && serverRow.threat_chance >= 0) {
      threatChance = serverRow.threat_chance;
    } else {
      const playerPower = player?.combat_rating ?? (player?.realm_index ?? 0) * 100 + 50;
      const npcPower = npc.combat_rating ?? npc.realm_index * 100 + 50;
      const rawP = 0.5 + (playerPower - npcPower) * 0.002;
      threatChance = Math.max(0.05, Math.min(0.95, rawP));
    }
  }

  let statusLabel: string;
  if (locked) {
    statusLabel = lockReason || trChar(lang, "Locked", "Bị khóa", "不可用");
  } else if (threatChance !== null) {
    statusLabel = trChar(
      lang,
      `${Math.round(threatChance * 100)}% intimidate`,
      `${Math.round(threatChance * 100)}% uy hiếp`,
      `${Math.round(threatChance * 100)}% 震慑`,
    );
  } else if (alwaysAccept) {
    statusLabel = trChar(lang, "Always accepts", "Luôn chấp nhận", "必定接受");
  } else if (willAccept) {
    statusLabel = trChar(lang, `Accepts (${score >= 0 ? "+" : ""}${score})`, `Đồng ý (${score >= 0 ? "+" : ""}${score})`, `接受 (${score >= 0 ? "+" : ""}${score})`);
  } else {
    statusLabel = trChar(lang, `Refuses (${score})`, `Từ chối (${score})`, `拒绝 (${score})`);
  }

  const scoreParts: string[] = [];
  if (serverRow?.score_parts && serverRow.score_parts.length > 0) {
    for (const pt of serverRow.score_parts) {
      if (typeof pt === "string") scoreParts.push(pt);
      else if (pt.label) {
        const val = pt.value ?? 0;
        scoreParts.push(`${pt.label}: ${val >= 0 ? "+" : ""}${Math.round(val)}`);
      }
    }
  } else if (!alwaysAccept) {
    scoreParts.push(`${trChar(lang, "Attitude", "Thái độ", "态度")}: ${attitudeScore >= 0 ? "+" : ""}${Math.round(attitudeScore)}`);
    if (meta.baseScore !== 0) {
      scoreParts.push(`${trChar(lang, "Verb difficulty", "Độ khó hành động", "互动基础")}: ${meta.baseScore}`);
    }
    if (realmGap > 0 && meta.realmGapWeight !== 0) {
      scoreParts.push(`${trChar(lang, "Realm gap", "Chênh lệch cảnh giới", "境界差距")}: ${realmGap * meta.realmGapWeight}`);
    }
  }

  return {
    timeCost,
    timeLabel,
    traitHook,
    sourceTraitName,
    traitSide,
    locked,
    lockReason,
    willAccept,
    alwaysAccept,
    score,
    threatChance,
    statusLabel,
    f7Warning: serverRow?.f7_warning ?? meta.f7Warning ?? "",
    scoreParts,
  };
}
