/**
 * Pure presentation helpers extracted from `EventDialogueModal.tsx`.
 */

import type { PendingChoiceDto, PendingModalPayload } from "@ttd/bridge-types";
import { humanizeSlug, uiText, type UiLang } from "../components/panel_styles.js";

type EventPayload = Extract<PendingModalPayload, { readonly kind: "event" }>;

export interface EventTalismanAidState {
  /** True when the server explicitly reported `check_talisman_available`. */
  readonly serverAuthoritative: boolean;
  /** True when an eligible check talisman can be armed for this event. */
  readonly available: boolean;
  /** Localized display name of the eligible owned check talisman, when present. */
  readonly name: string | null;
  /** Positive numeric difficulty bonus granted when armed, if provided. */
  readonly bonus: number | null;
}

const LETHAL_CHOICE_ID_RE =
  /(?:^|_)(?:kill|execute|slay|finish_off|murder|behead|assassinate)(?:$|_)/i;
const LETHAL_CHOICE_LABEL_RE =
  /\b(?:execute|slay|kill them|finish them off|end their life|behead)\b|trảm sát|kết liễu|giết chết|chém đầu|格杀|处决|斩杀|绝杀/i;
const LETHAL_CHOICE_HINT_RE =
  /\b(?:deadly|lethal|fatal|permadeath|irreversible)\b|chí mạng|tử vong|trảm sát|vĩnh viễn|致命|必死|处决|格杀|不可逆/i;

/** Returns true when a Mercy option is permanently lethal and requires inline Cancel-first confirmation (`T-109`). */
export function isLethalMercyAction(action: string): boolean {
  return action.trim().toLowerCase() === "execute";
}

/** Returns true when a narrative event choice carries lethal/execute/irreversible risk (`T-109`). */
export function isLethalEventChoice(
  choice: Pick<PendingChoiceDto, "choice_id" | "label" | "hint">,
): boolean {
  if (LETHAL_CHOICE_ID_RE.test(choice.choice_id.trim())) return true;
  if (LETHAL_CHOICE_LABEL_RE.test(choice.label)) return true;
  if (choice.hint !== null && LETHAL_CHOICE_HINT_RE.test(choice.hint)) return true;
  return false;
}

/** Resolves server-supplied Talisman Aid eligibility, name, and bonus from `PendingModalPayload::Event` (`T-109`). */
export function resolveEventTalismanAid(payload: EventPayload): EventTalismanAidState {
  const hasServerFlag = typeof payload.check_talisman_available === "boolean";
  const available = hasServerFlag ? payload.check_talisman_available === true : true;
  const rawName = typeof payload.check_talisman_name === "string" ? payload.check_talisman_name.trim() : "";
  const rawBonus =
    typeof payload.check_talisman_bonus === "number" &&
    Number.isFinite(payload.check_talisman_bonus) &&
    payload.check_talisman_bonus > 0
      ? payload.check_talisman_bonus
      : null;
  return {
    serverAuthoritative: hasServerFlag,
    available,
    name: available && rawName.length > 0 ? rawName : null,
    bonus: available ? rawBonus : null,
  };
}

/** Resolves the best display name for an event speaker, preferring server `speaker_name` (`T-109`). */
export function resolveEventSpeakerName(
  payload: EventPayload,
  detailName: string | null | undefined,
): string | null {
  const fromPayload = typeof payload.speaker_name === "string" ? payload.speaker_name.trim() : "";
  if (fromPayload.length > 0) return fromPayload;
  const fromDetail = typeof detailName === "string" ? detailName.trim() : "";
  return fromDetail.length > 0 ? fromDetail : null;
}

export interface SeasonSummaryPayload {
  readonly kind: "season_summary";
  readonly seasonLabel: string;
  readonly title?: string;
  readonly summaryLines: readonly string[];
}

export function isSeasonSummaryPayload(raw: unknown): raw is SeasonSummaryPayload {
  if (typeof raw !== "object" || raw === null || !("kind" in raw)) return false;
  return (raw as { readonly kind: unknown }).kind === "season_summary";
}

export function isPendingModalPayload(raw: unknown): raw is PendingModalPayload {
  if (typeof raw !== "object" || raw === null || !("kind" in raw)) return false;
  const kind = (raw as { readonly kind: unknown }).kind;
  return (
    kind === "none" ||
    kind === "event" ||
    kind === "mercy" ||
    kind === "perk_picker" ||
    kind === "life_over" ||
    kind === "way_glimpse" ||
    kind === "tribulation_reward"
  );
}

export function inferEventBannerId(p: PendingModalPayload): string {
  if (p.kind === "mercy") return "event_ambush";
  if (p.kind === "perk_picker" || p.kind === "way_glimpse") return "thien_dao_header";
  if (p.kind === "tribulation_reward") return "tribulation_storm";
  if (p.kind === "life_over") return "observer_chronicle_header";
  if (p.kind === "event") {
    const text = `${p.event_id} ${p.title}`.toLowerCase();
    if (text.includes("alchemy") || text.includes("pill") || text.includes("đan")) return "event_alchemy";
    if (text.includes("ambush") || text.includes("duel") || text.includes("bandit") || text.includes("đấu")) return "event_ambush";
    if (text.includes("hermit") || text.includes("cave") || text.includes("động")) return "event_hermitage";
    if (text.includes("market") || text.includes("auction") || text.includes("thị")) return "event_market";
    if (text.includes("ruin") || text.includes("tomb") || text.includes("di tích")) return "event_ruin";
    if (text.includes("sect") || text.includes("elder") || text.includes("tông")) return "event_sect";
    if (text.includes("vein") || text.includes("qi") || text.includes("linh mạch")) return "event_spirit_vein";
    if (text.includes("tribul") || text.includes("storm") || text.includes("kiếp")) return "tribulation_storm";
    return "event_road";
  }
  return "event_road";
}

export function resolveWireChoiceId(rawId: string, idx: number): string {
  const clean = rawId.trim();
  return clean.length > 0 ? clean : `choice_${idx}`;
}

/** Maps numeric keys `"1"`..`"9"` sequentially onto the rendered Mercy options array (`LP-01`). */
export function resolveMercyOptionForKey(
  options: readonly string[],
  key: string,
): string | null {
  if (!/^[1-9]$/.test(key)) return null;
  const idx = Number.parseInt(key, 10) - 1;
  return options[idx] ?? null;
}

export function mercyOptionLabel(opt: string, lang: UiLang): string {
  if (opt === "spare") return uiText(lang, "Spare", "Tha Mạng", "饶其一命");
  if (opt === "rob") return uiText(lang, "Rob & Refuse", "Cướp Đoạt", "搜刮战利");
  if (opt === "execute") return uiText(lang, "Execute", "Trảm Sát", "当场格杀");
  return humanizeSlug(opt);
}

export function mercyOptionHint(opt: string, lang: UiLang): string {
  if (opt === "spare") return uiText(lang, "Grant mercy to the defeated foe.", "Tha mạng cho đối thủ thất bại.", "饶恕战败对手的性命。");
  if (opt === "rob") return uiText(lang, "Seize spoils and refuse mercy.", "Tước đoạt chiến lợi phẩm và từ chối tha mạng.", "夺取战利品并拒绝宽恕。");
  if (opt === "execute") return uiText(lang, "Strike them down and refuse mercy.", "Kết liễu đối thủ và từ chối tha mạng.", "当场格杀对手并拒绝宽恕。");
  return humanizeSlug(opt);
}

export function parseHintChips(hint: string | null): readonly string[] {
  if (hint === null || hint.trim().length === 0) return [];
  return hint
    .split(/[|·;]+/)
    .map((s) => s.trim())
    .filter((s) => s.length > 0)
    .slice(0, 4);
}

const RAW_BRACKET_TOKENS_RE = /\[[^\]\n]*(?:_|:\s*[+-]?\d|:i\d+|,\s*[a-z]+_)[^\]\n]*\]/gi;
const RAW_ENTITY_ID_RE = /(?:^|[\s:(,=])(?:[piq]\d+|q_qt_[a-z0-9_]+|item:[a-z0-9_:]+)(?=$|[\s),.;\]])/i;
const RAW_DEBUG_CLAUSE_RE = /\(\s*paid\s*=\s*-?\d+\s*\)|->\s*active\s*\(stage\s+\d+\)/i;
const RAW_SNAKE_SLUG_RE = /^[a-z][a-z0-9]*(?:_[a-z0-9]+)+$/;

/**
 * Sanitizes backend `ActionAck.message` strings for player-facing toasts (`RC19-8A-04`, `IC-W19-MERCY-TOAST`).
 * Strips raw bracketed token lists and falls back to localized prose whenever bare entity IDs or internal slugs leak.
 */
export function formatCleanAckToast(
  message: string | null | undefined,
  lang: UiLang,
  fallback?: string,
): string {
  const raw = (message ?? "").trim();
  if (raw.length === 0 || raw === "Updated") return "";
  const defaultFallback =
    fallback !== undefined && fallback.trim().length > 0
      ? fallback.trim()
      : uiText(lang, "Action completed.", "Đã hoàn tất thao tác.", "操作已完成。");
  const stripped = raw.replace(RAW_BRACKET_TOKENS_RE, "").replace(/[:;\-–—]\s*$/, "").trim();
  if (stripped.length === 0) return defaultFallback;
  if (
    RAW_ENTITY_ID_RE.test(stripped) ||
    RAW_DEBUG_CLAUSE_RE.test(stripped) ||
    RAW_SNAKE_SLUG_RE.test(stripped)
  ) {
    return defaultFallback;
  }
  return stripped;
}

/** Localized player-facing fallback for Mercy decisions (`RC19-8A-04`). */
export function mercyActionFallback(opt: string, opponentName: string, lang: UiLang): string {
  const name = opponentName.trim() || uiText(lang, "the opponent", "đối thủ", "对手");
  if (opt === "spare") return uiText(lang, `Spared ${name}.`, `Đã tha mạng ${name}.`, `已饶恕${name}。`);
  if (opt === "rob") return uiText(lang, `Seized spoils from ${name}.`, `Đã đoạt chiến lợi phẩm của ${name}.`, `已搜刮${name}的战利品。`);
  if (opt === "execute") return uiText(lang, `Executed ${name}.`, `Đã trảm sát ${name}.`, `已格杀${name}。`);
  return uiText(lang, "Judgment carried out.", "Đã thi hành phán quyết.", "已执行裁决。");
}
