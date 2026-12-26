/**
 * Extracted inline `perk_picker` and choice list sections for `EventDialogueModal.tsx`
 * so `EventDialogueModal.tsx` stays well under 600 LOC (RC508-P0-01).
 * Named exports only so `overlay_registry.ts` skips this helper file.
 */

import type { PendingModalPayload } from "@ttd/bridge-types";
import {
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  RARITY_RIBBON_URL,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../components/index.js";
import { parseHintChips, resolveWireChoiceId } from "./event_modal_helpers.js";

type EventPayload = Extract<PendingModalPayload, { readonly kind: "event" }>;
type PerkPayload = Extract<PendingModalPayload, { readonly kind: "perk_picker" }>;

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

export function EventChoicesList({
  payload,
  lang,
  busy,
  onPickChoice,
  onClose,
}: {
  readonly payload: EventPayload;
  readonly lang: UiLang;
  readonly busy: boolean;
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
        const wireChoiceId = resolveWireChoiceId(ch.choice_id, idx);
        return (
          <button
            key={`${wireChoiceId}-${idx}`}
            type="button"
            className="ttd-btn"
            disabled={busy || ch.disabled}
            style={{
              textAlign: "left",
              display: "flex",
              alignItems: "flex-start",
              gap: 10,
              padding: "9px 11px",
              borderRadius: 4,
              border: ch.disabled ? "1px solid var(--ttd-parchment-border)" : "1.5px solid var(--ttd-sepia-line)",
              backgroundColor: ch.disabled ? "var(--ttd-parchment-recess)" : "var(--ttd-parchment-light)",
            }}
            data-testid={`btn-event-choice-${wireChoiceId}`}
            onClick={() => onPickChoice(payload.event_id, wireChoiceId)}
          >
            <span
              style={{
                width: 22,
                height: 22,
                borderRadius: 3,
                flexShrink: 0,
                display: "inline-flex",
                alignItems: "center",
                justifyContent: "center",
                backgroundColor: ch.disabled ? "var(--ttd-parchment-tab)" : "var(--ttd-tab-active-bg)",
                color: ch.disabled ? "var(--ttd-ink-muted)" : "var(--ttd-gold-tab)",
                fontSize: "var(--ttd-text-caption)",
                fontWeight: 700,
              }}
            >
              {ch.disabled ? <img src="/assets/icons/ui/status_lock.png" alt="" width={12} height={12} /> : idx + 1}
            </span>
            <span style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
              <span style={{ fontWeight: 700, fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
                {ch.label}
              </span>
              {chips.length > 0 && (
                <span style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
                  {chips.map((chip, cIdx) => (
                    <span
                      key={`${ch.choice_id}-chip-${cIdx}`}
                      style={{
                        ...PILL_BADGE_STYLE,
                        borderColor: "var(--ttd-sepia-line)",
                        backgroundColor: "var(--ttd-parchment-card)",
                        color: "var(--ttd-ink-gilt)",
                      }}
                    >
                      {chip}
                    </span>
                  ))}
                </span>
              )}
            </span>
          </button>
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
                borderRadius: 4,
                backgroundColor: "var(--ttd-parchment-light)",
                display: "flex",
                justifyContent: "space-between",
                alignItems: "center",
                gap: 10,
              }}
            >
              <img src="/assets/icons/ui/medallion_breakthrough.png" alt="" width={28} height={28} style={{ objectFit: "contain", flexShrink: 0 }} />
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
