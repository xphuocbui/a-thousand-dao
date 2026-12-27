/**
 * Victor's Judgment Mercy modal section (`V20` M-MC-01..03) extracted from
 * `EventDialogueModal.tsx`. Mirrors v1 `centre_window.gd:462-575` with
 * `CheckBanner`, cinnabar-framed `MercyPrompt`, wood/cinnabar action plaques,
 * and jade/cinnabar consequence chips (`--ttd-mercy-spare-bg` / `--ttd-mercy-kill-bg`).
 * Named exports only so `overlay_registry.ts` skips this helper file.
 */

import type { CSSProperties } from "react";
import type { PendingModalPayload } from "@ttd/bridge-types";
import { uiText, type UiLang } from "../components/index.js";
import { mercyOptionHint, mercyOptionLabel } from "./event_modal_helpers.js";

type MercyPayload = Extract<PendingModalPayload, { readonly kind: "mercy" }>;

export interface EventMercySectionProps {
  readonly payload: MercyPayload;
  readonly opponentPortraitUrl: string;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onChoose: (opt: string) => void;
}

const CHECK_BANNER_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  gap: 10,
  padding: "8px 11px",
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-header)",
  color: "var(--ttd-gold-text)",
  fontSize: "var(--ttd-text-compact)",
};

const MERCY_PROMPT_CARD_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 10,
  padding: "10px 12px",
  borderRadius: 2,
  border: "2px solid var(--ttd-crimson-lacquer)",
  backgroundColor: "var(--ttd-parchment-base)",
};

const SPARE_CHIP_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 5,
  padding: "3px 9px",
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-mercy-spare-bg)",
  color: "var(--ttd-gold-text)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
};

const KILL_CHIP_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 5,
  padding: "3px 9px",
  borderRadius: 2,
  border: "1px solid var(--ttd-crimson-edge)",
  backgroundColor: "var(--ttd-mercy-kill-bg)",
  color: "var(--ttd-gold-text)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
};

const ROB_CHIP_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 5,
  padding: "3px 9px",
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-elevated)",
  color: "var(--ttd-gold-text)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
};

const KEYCAP_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  width: 18,
  height: 18,
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  color: "var(--ttd-gold-tab)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 700,
  flexShrink: 0,
};

/** Victor's Judgment Mercy decision view with CheckBanner, cinnabar prompt frame & consequence chips. */
export function EventMercySection({
  payload,
  opponentPortraitUrl,
  lang,
  busy,
  onChoose,
}: EventMercySectionProps) {
  return (
    <section
      style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 10 }}
      data-testid="event-payload-mercy"
    >
      {/* CheckBanner with opponent portrait medallion */}
      <div style={CHECK_BANNER_STYLE} data-testid="mercy-check-banner">
        <span className="ttd-kit-crest-socket" style={{ width: 46, height: 46, flexShrink: 0 }}>
          <img
            src={opponentPortraitUrl}
            alt={payload.opponent_name}
            style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", borderRadius: "50%", display: "block" }}
          />
        </span>
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-brass-bright)", textTransform: "uppercase", letterSpacing: "0.06em", fontWeight: 700 }}>
            {uiText(lang, "Victor's Judgment", "Phán Quyết Thắng Trận", "胜者裁决")}
          </div>
          <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-gold-tab)", fontWeight: 600 }}>
            {uiText(
              lang,
              `You defeated ${payload.opponent_name}. Their fate lies in your hands.`,
              `Ngươi đã đánh bại ${payload.opponent_name}. Sinh tử của kẻ bại trận nằm trong tay ngươi.`,
              `你已击败 ${payload.opponent_name}，其生死尽在你一念之间。`,
            )}
          </div>
        </div>
      </div>

      {/* Cinnabar-framed MercyPrompt card */}
      <div style={MERCY_PROMPT_CARD_STYLE} data-testid="mercy-prompt-card">
        <div style={{ display: "flex", flexWrap: "wrap", gap: 8 }}>
          {payload.options.map((opt, idx) => {
            const isExecute = opt === "execute";
            const keyHint = idx < 9 ? String(idx + 1) : null;
            const iconSrc = isExecute
              ? "/assets/icons/ui/badge_combat_jian.png"
              : opt === "rob"
                ? "/assets/icons/hud/res_linh_thach.png"
                : "/assets/icons/symbols/sym_karma.png";
            return (
              <button
                key={opt}
                type="button"
                className={`ttd-btn ${isExecute ? "ttd-btn-commit" : ""}`}
                disabled={busy}
                data-testid={`btn-mercy-${opt}`}
                aria-label={`${mercyOptionLabel(opt, lang)} — ${mercyOptionHint(opt, lang)}`}
                style={{
                  minHeight: 38,
                  display: "inline-flex",
                  alignItems: "center",
                  justifyContent: "center",
                  gap: 7,
                  padding: "5px 12px",
                  fontWeight: 700,
                }}
                onClick={() => onChoose(opt)}
              >
                {keyHint !== null && (
                  <span style={KEYCAP_STYLE} data-testid={`mercy-keycap-${opt}`}>
                    {keyHint}
                  </span>
                )}
                <img src={iconSrc} alt="" width={15} height={15} style={{ objectFit: "contain" }} />
                <span>{mercyOptionLabel(opt, lang)}</span>
              </button>
            );
          })}
        </div>

        {/* Consequence chips row */}
        {(() => {
          const spareIdx = payload.options.indexOf("spare");
          const robIdx = payload.options.indexOf("rob");
          const executeIdx = payload.options.indexOf("execute");
          const spareTag = spareIdx >= 0 ? ` [${spareIdx + 1}]` : "";
          const robTag = robIdx >= 0 ? ` [${robIdx + 1}]` : "";
          const executeTag = executeIdx >= 0 ? ` [${executeIdx + 1}]` : "";
          return (
            <div style={{ display: "flex", flexWrap: "wrap", gap: 6, alignItems: "center" }}>
              <span style={SPARE_CHIP_STYLE} data-testid="mercy-spare-chip">
                <img src="/assets/icons/symbols/sym_karma.png" alt="" width={13} height={13} />
                <span>
                  {uiText(
                    lang,
                    `Spare${spareTag}: Preserves karma & restrains sect vendettas`,
                    `Tha Mạng${spareTag}: Giữ nhân quả & tránh kết oán tông môn`,
                    `饶命${spareTag}：积攒善缘，避免结下宗门血仇`,
                  )}
                </span>
              </span>
              {robIdx >= 0 && (
                <span style={ROB_CHIP_STYLE} data-testid="mercy-rob-chip">
                  <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={13} height={13} />
                  <span>
                    {uiText(
                      lang,
                      `Rob & Refuse${robTag}: Seizes spoils & breeds enmity`,
                      `Cướp Đoạt${robTag}: Đoạt chiến lợi phẩm & kết oán`,
                      `搜刮${robTag}：夺取战利品并结下怨仇`,
                    )}
                  </span>
                </span>
              )}
              <span style={KILL_CHIP_STYLE} data-testid="mercy-kill-chip">
                <img src="/assets/icons/ui/badge_combat_jian.png" alt="" width={13} height={13} />
                <span>
                  {uiText(
                    lang,
                    `Execute${executeTag}: Ends the rival permanently · Blood-feud risk`,
                    `Trảm Sát${executeTag}: Diệt trừ hậu họa · Nguy cơ huyết thù`,
                    `格杀${executeTag}：永绝后患 · 恐招致同门血仇`,
                  )}
                </span>
              </span>
            </div>
          );
        })()}
      </div>
    </section>
  );
}
