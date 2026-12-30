/**
 * Extracted Event choice cards & inline perk offers for `EventDialogueModal.tsx`
 * (`V20` M-EV-02). Adds semantic odds polarity pills (`--ttd-odds-{high,mid,low}-*`),
 * gold `SpecialBranch` frames, lock/deadly/cost/trait badges, and zero raw `#hex`.
 * Named exports only so `overlay_registry.ts` skips this helper file.
 */

import type { CSSProperties } from "react";
import type { PendingModalPayload } from "@ttd/bridge-types";
import {
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  RARITY_RIBBON_URL,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../components/index.js";
import { isLethalEventChoice, parseHintChips, resolveWireChoiceId } from "./event_modal_helpers.js";
import { EventLethalConfirmBar } from "./event_talisman_bar.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";

type EventPayload = Extract<PendingModalPayload, { readonly kind: "event" }>;
type PerkPayload = Extract<PendingModalPayload, { readonly kind: "perk_picker" }>;

type ChipKind = "odds_high" | "odds_mid" | "odds_low" | "special" | "cost" | "lock" | "neutral";

function classifyHintChip(chip: string): ChipKind {
  const pctMatch = /(\d{1,3})\s*%/.exec(chip);
  if (pctMatch !== null) {
    const pct = Number.parseInt(pctMatch[1] ?? "0", 10);
    if (pct >= 70) return "odds_high";
    if (pct >= 40) return "odds_mid";
    return "odds_low";
  }
  const lower = chip.toLowerCase();
  if (/deadly|lethal|fatal|death|danger|nguy|chết|致命|危险/.test(lower)) return "odds_low";
  if (/lock|require|hidden|need|cần|khóa|需|锁定/.test(lower)) return "lock";
  if (/way|dao|trait|root|special|đạo|thiên phú|linh căn|大道|特质|灵根/.test(lower)) return "special";
  if (/-\d|cost|spend|pay|lt|stone|tốn|linh thạch|消耗|灵石/.test(lower)) return "cost";
  return "neutral";
}

function chipStyle(kind: ChipKind): CSSProperties {
  const base: CSSProperties = {
    display: "inline-flex",
    alignItems: "center",
    gap: 4,
    padding: "1px 7px",
    borderRadius: 2,
    border: "1px solid var(--ttd-sepia-line)",
    fontSize: "var(--ttd-text-xs)",
    fontWeight: 700,
    lineHeight: 1.35,
  };
  if (kind === "odds_high") {
    return { ...base, backgroundColor: "var(--ttd-odds-high-bg)", color: "var(--ttd-odds-high-fg)", borderColor: "var(--ttd-odds-high-fg)" };
  }
  if (kind === "odds_mid" || kind === "cost") {
    return { ...base, backgroundColor: "var(--ttd-odds-mid-bg)", color: "var(--ttd-odds-mid-fg)", borderColor: "var(--ttd-brass-line)" };
  }
  if (kind === "odds_low") {
    return { ...base, backgroundColor: "var(--ttd-odds-low-bg)", color: "var(--ttd-odds-low-fg)", borderColor: "var(--ttd-odds-low-fg)" };
  }
  if (kind === "special") {
    return { ...base, backgroundColor: "var(--ttd-lacquer-bg)", color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-brass-bright)" };
  }
  if (kind === "lock") {
    return { ...base, backgroundColor: "var(--ttd-parchment-well)", color: "var(--ttd-ink-muted)", borderColor: "var(--ttd-parchment-border)" };
  }
  return { ...base, backgroundColor: "var(--ttd-parchment-base)", color: "var(--ttd-ink-gilt)" };
}

function chipIcon(kind: ChipKind): string | null {
  if (kind === "odds_low") return "/assets/icons/ui/status_warn.png";
  if (kind === "lock") return "/assets/icons/ui/status_lock.png";
  if (kind === "special") return "/assets/icons/ui/badge_star_dao.png";
  return null;
}

function perkRarityBorder(rarity: string): string {
  switch (rarity.toLowerCase()) {
    case "legendary":
    case "heaven":
      return "var(--ttd-rarity-4)";
    case "rare":
    case "earth":
      return "var(--ttd-rarity-2)";
    case "uncommon":
    case "spirit":
      return "var(--ttd-rarity-1)";
    default:
      return "var(--ttd-sepia-line)";
  }
}

/** v1-calibrated Event choices stack with semantic odds pills & SpecialBranch highlights. */
export function EventChoicesList({
  payload,
  lang,
  busy,
  armedChoiceId = null,
  talismanArmedBonus = null,
  onCancelConfirm,
  onConfirmChoice,
  onPickChoice,
  onClose,
}: {
  readonly payload: EventPayload;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly armedChoiceId?: string | null;
  readonly talismanArmedBonus?: number | null;
  readonly onCancelConfirm?: () => void;
  readonly onConfirmChoice?: (eventId: string, choiceId: string) => void;
  readonly onPickChoice: (eventId: string, choiceId: string) => void;
  readonly onClose: () => void;
}) {
  return (
    <div style={LIST_STACK_STYLE}>
      {payload.choices.length === 0 && (
        <div style={{ ...NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
          <span>{uiText(lang, "No choices available for this event.", "Sự kiện này không có lựa chọn khả dụng.", "此事件暂无可选分支。")}</span>
          <button type="button" className="ttd-btn ttd-btn-compact" onClick={onClose}>
            {uiText(lang, "Close", "Đóng", "关闭")}
          </button>
        </div>
      )}
      {payload.choices.map((ch, idx) => {
        const chips = parseHintChips(ch.hint);
        const classified = chips.map((chip) => ({ chip, kind: classifyHintChip(chip) }));
        const isSpecialBranch = classified.some((c) => c.kind === "special");
        const isLethal = isLethalEventChoice(ch);
        const wireChoiceId = resolveWireChoiceId(ch.choice_id, idx);
        const isArmed = armedChoiceId === wireChoiceId;
        const hasCheckOdds = classified.some((c) => c.kind === "odds_high" || c.kind === "odds_mid" || c.kind === "odds_low");
        const showTalismanBonus = !ch.disabled && talismanArmedBonus !== null && talismanArmedBonus > 0 && hasCheckOdds;
        const hintText = ch.hint ?? "";
        const breakdownLines = [
          hintText.trim().length > 0 ? `${uiText(lang, "Check breakdown", "Chi tiết kiểm tra", "检定明细")}: ${hintText}` : null,
          showTalismanBonus ? uiText(lang, `Talisman Aid armed: +${Math.round(talismanArmedBonus)} check bonus.`, `Đã trang bị phù trợ: +${Math.round(talismanArmedBonus)} điểm kiểm tra.`, `已启用辅助符：+${Math.round(talismanArmedBonus)} 检定加成。`) : null,
          isSpecialBranch ? uiText(lang, "Dao Way / Special affinity branch unlocked.", "Nhánh Đại Đạo / Đặc biệt được mở khóa.", "已解锁大道/特质专属分支。") : null,
          isLethal && !ch.disabled ? uiText(lang, "Lethal / irreversible choice — requires confirmation.", "Lựa chọn chí mạng / không thể hoàn tác — cần xác nhận.", "致命/不可逆抉择——需二次确认。") : null,
          ch.disabled ? uiText(lang, "Unavailable — requirements not met.", "Không khả dụng — chưa đủ điều kiện.", "当前不可选——未满足前置条件。") : uiText(lang, `Hotkey [${idx + 1}] · Click to resolve.`, `Phím tắt [${idx + 1}] · Nhấp để quyết định.`, `快捷键 [${idx + 1}] · 点击执行。`),
        ].filter((s): s is string => s !== null);
        const choiceTip = createTooltipTriggerProps<HTMLSpanElement>({
          entityKey: `ui:event_choice:${payload.event_id}:${wireChoiceId}`,
          inlineFallback: buildInlineTooltip(
            `ui:event_choice:${payload.event_id}:${wireChoiceId}`,
            ch.label,
            breakdownLines.join("\n"),
          ),
          placement: "right",
        });

        return (
          <div key={`${wireChoiceId}-${idx}`} style={{ display: "flex", flexDirection: "column", gap: 6 }}>
            <span style={{ display: "block", width: "100%" }} {...choiceTip}>
              <button
                type="button"
                className={ch.disabled ? "ttd-parchment-disabled" : "ttd-v1-inset"}
                disabled={busy || ch.disabled}
                style={{
                  width: "100%",
                  textAlign: "left",
                  display: "flex",
                  alignItems: "flex-start",
                  gap: 10,
                  padding: "9px 11px",
                  borderRadius: 2,
                  border: ch.disabled
                    ? "1px solid var(--ttd-sepia-line)"
                    : isArmed
                      ? "2px solid var(--ttd-crimson-lacquer)"
                      : isSpecialBranch
                        ? "2px solid var(--ttd-brass-bright)"
                        : "1.5px solid var(--ttd-sepia-line)",
                  backgroundColor: ch.disabled
                    ? undefined
                    : isSpecialBranch
                      ? "var(--ttd-row-paper-sel)"
                      : "var(--ttd-row-paper)",
                  cursor: busy || ch.disabled ? "not-allowed" : "pointer",
                }}
                data-testid={`btn-event-choice-${wireChoiceId}`}
                data-lethal={isLethal ? "true" : "false"}
                onClick={() => onPickChoice(payload.event_id, wireChoiceId)}
              >
                <span
                  data-testid={`event-choice-keycap-${idx + 1}`}
                  style={{
                    width: "var(--ttd-control-h-compact)",
                    height: "var(--ttd-control-h-compact)",
                    borderRadius: 2,
                    flexShrink: 0,
                    display: "inline-flex",
                    alignItems: "center",
                    justifyContent: "center",
                    border: "1px solid var(--ttd-brass-line)",
                    backgroundColor: ch.disabled ? "var(--ttd-parchment-well)" : "var(--ttd-lacquer-bg)",
                    color: ch.disabled ? "var(--ttd-ink-muted)" : "var(--ttd-gold-tab)",
                    fontSize: "var(--ttd-text-caption)",
                    fontWeight: 700,
                  }}
                >
                  {idx + 1}
                </span>
                {isSpecialBranch && (
                  <span
                    className="ttd-kit-crest-socket"
                    style={{ width: 26, height: 26, flexShrink: 0 }}
                    data-testid={`event-choice-way-medallion-${wireChoiceId}`}
                  >
                    <img src="/assets/icons/ui/seal_way_mastered.png" alt="" width={16} height={16} style={{ objectFit: "contain" }} />
                  </span>
                )}
                <span style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
                  <span
                    style={{
                      display: "inline-flex",
                      alignItems: "center",
                      gap: 6,
                      fontWeight: 700,
                      fontSize: "var(--ttd-text-small)",
                      color: "var(--ttd-ink-dark)",
                    }}
                  >
                    {ch.disabled && <img src="/assets/icons/ui/status_lock.png" alt="" width={12} height={12} style={{ flexShrink: 0 }} />}
                    {isSpecialBranch && !ch.disabled && (
                      <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={13} height={13} style={{ flexShrink: 0 }} />
                    )}
                    <span>{ch.label}</span>
                  </span>
                  {(classified.length > 0 || showTalismanBonus) && (
                    <span style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
                      {classified.map(({ chip, kind }, cIdx) => {
                        const iconSrc = chipIcon(kind);
                        return (
                          <span key={`${ch.choice_id}-chip-${cIdx}`} style={chipStyle(kind)} data-chip-kind={kind}>
                            {iconSrc !== null && <img src={iconSrc} alt="" width={11} height={11} style={{ objectFit: "contain" }} />}
                            <span>{chip}</span>
                          </span>
                        );
                      })}
                      {showTalismanBonus && (
                        <span
                          style={chipStyle("odds_high")}
                          data-testid={`event-choice-talisman-bonus-${wireChoiceId}`}
                        >
                          <img src="/assets/icons/symbols/sym_talisman.png" alt="" width={11} height={11} style={{ objectFit: "contain" }} />
                          <span>{`+${Math.round(talismanArmedBonus)}`}</span>
                        </span>
                      )}
                    </span>
                  )}
                </span>
              </button>
            </span>

            {isArmed && onCancelConfirm !== undefined && onConfirmChoice !== undefined && (
              <EventLethalConfirmBar
                heading={uiText(lang, "Confirm Irreversible / Lethal Choice?", "Xác Nhận Lựa Chọn Chí Mạng?", "确认执行不可逆/致命抉择？")}
                detail={uiText(
                  lang,
                  `Proceed with "${ch.label}"? This decision carries irreversible or lethal consequences.`,
                  `Tiếp tục với "${ch.label}"? Quyết định này có hậu quả chí mạng hoặc không thể hoàn tác.`,
                  `确定执行“${ch.label}”？此抉择可能带来不可逆或致命后果。`,
                )}
                commitLabel={uiText(lang, "Confirm Choice", "Xác Nhận Chọn", "确认执行")}
                busy={busy}
                lang={lang}
                testId="event-choice-confirm-bar"
                cancelTestId="btn-event-confirm-cancel"
                commitTestId="btn-event-confirm-commit"
                onCancel={onCancelConfirm}
                onConfirm={() => onConfirmChoice(payload.event_id, wireChoiceId)}
              />
            )}
          </div>
        );
      })}
    </div>
  );
}

/** Inline `perk_picker` renderer aligned with `PerkPickerOverlay` (rarity ribbon, hint, testids). */
export function InlinePerkOffers({
  payload,
  lang,
  busy,
  onClaim,
}: {
  readonly payload: PerkPayload;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onClaim: (perkId: string) => void;
}) {
  return (
    <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 8 }} data-testid="event-payload-perk">
      <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>{payload.prompt}</div>
      <div style={LIST_STACK_STYLE}>
        {payload.offers.map((offer) => {
          const border = perkRarityBorder(offer.rarity);
          const isStubPerkId = /^perk_\d+$/.test(offer.perk_id);
          return (
            <article
              key={offer.perk_id}
              data-testid={`perk-offer-${offer.perk_id}`}
              style={{
                padding: "8px 10px",
                border: `1.5px solid ${border}`,
                borderRadius: 2,
                backgroundColor: "var(--ttd-row-paper)",
                display: "flex",
                justifyContent: "space-between",
                alignItems: "center",
                gap: 10,
              }}
            >
              <span className="ttd-kit-crest-socket" style={{ width: 38, height: 38, flexShrink: 0 }}>
                <img src="/assets/icons/ui/medallion_breakthrough.png" alt="" width={24} height={24} style={{ objectFit: "contain" }} />
              </span>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
                  <strong style={{ color: "var(--ttd-ink-gilt)" }}>{offer.title}</strong>
                  <span
                    className="ttd-rarity-ribbon"
                    style={{
                      fontSize: "var(--ttd-text-xs)",
                      borderColor: border,
                      borderLeftWidth: 3,
                      backgroundColor: border,
                      backgroundImage: `linear-gradient(90deg, var(--ttd-ribbon-scrim-start), var(--ttd-ribbon-scrim-end)), url("${RARITY_RIBBON_URL}")`,
                    }}
                  >
                    {humanizeSlug(offer.rarity)}
                  </span>
                </div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)", marginTop: 2 }}>{offer.summary}</div>
                {isStubPerkId && (
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)", marginTop: 2 }}>
                    {uiText(lang, "Waiting for canonical perk ID from host.", "Chưa nhận được mã thiên phú chuẩn từ máy chủ.", "等待服务端返回标准特质编号。")}
                  </div>
                )}
              </div>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                data-testid={`btn-perk-claim-${offer.perk_id}`}
                disabled={busy || isStubPerkId}
                aria-label={
                  isStubPerkId
                    ? uiText(lang, "Host did not supply a canonical perk ID.", "Máy chủ chưa trả về mã thiên phú hợp lệ.", "服务端未返回有效特质编号。")
                    : `${uiText(lang, "Claim", "Chọn", "领取")} ${offer.title}`
                }
                onClick={() => onClaim(offer.perk_id)}
              >
                {uiText(lang, "Claim", "Chọn", "领取")}
              </button>
            </article>
          );
        })}
      </div>
    </section>
  );
}
