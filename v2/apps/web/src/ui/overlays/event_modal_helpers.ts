/**
 * Pure presentation helpers extracted from `EventDialogueModal.tsx`.
 */

import type { PendingModalPayload } from "@ttd/bridge-types";
import { humanizeSlug, uiText, type UiLang } from "../components/panel_styles.js";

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
