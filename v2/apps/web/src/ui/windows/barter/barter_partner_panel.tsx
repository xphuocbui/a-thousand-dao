/**
 * Bottom `BarterFooter` (`BarterPartnerPanel`) implementing v1 `barter_window.gd:1864-2085`
 * (`V12` `BRT-01`, `BRT-04`, `BRT-06`, `BRT-08`, `BRT-09`, `BRT-12`, `BRT-15`):
 * - Always-visible `You Add` / `They Add` Spirit-Stone Top-Up toggles + recessed parchment
 *   input (zero white browser `<input>`) + `Match Balance` wood button.
 * - `240x24px` dark recessed `FairnessMeterTrough` (`--ttd-meter-trough`, `--ttd-meter-good/warn/bad`)
 *   paired side-by-side with Verdict seal icon & `Offer X vs Ask Y`.
 * - Antique Gold `.ttd-btn-gold` `Commit Barter` button — ZERO Cinnabar!
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import type { BarterDetailView } from "@ttd/bridge-types";
import {
  NOTICE_STYLE,
  SpiritStoneAmount,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import type { BarterBootDirection } from "./barter_helpers.js";

/** Builds deduplicated counterparty IDs guaranteeing `data.partner_id` is included (`RC16-8C-P1-02`). */
export function buildOptionPartnerIds(data: Pick<BarterDetailView, "partner_id" | "partner_ids">): readonly string[] {
  const optionPartnerIds =
    data.partner_id !== null && data.partner_id.length > 0 && !data.partner_ids.includes(data.partner_id)
      ? [data.partner_id, ...data.partner_ids]
      : data.partner_ids;
  return optionPartnerIds;
}

export interface BarterPartnerPanelProps {
  readonly data: BarterDetailView;
  readonly activePartnerId: string;
  readonly activePartnerLabel: string;
  readonly isHostActivePartner: boolean;
  readonly loading: boolean;
  readonly giveSum: number;
  readonly takeSum: number;
  readonly giveCount: number;
  readonly takeCount: number;
  readonly effectiveBootDir: BarterBootDirection;
  readonly activeBootDraft: string;
  readonly maxBootForDir: number;
  readonly maxPlayerBoot: number;
  readonly maxNpcBoot: number;
  readonly clampedPlayerBoot: number;
  readonly clampedNpcBoot: number;
  readonly playerBoot: number;
  readonly npcBoot: number;
  readonly effectiveGive: number;
  readonly effectiveTake: number;
  readonly totalVolume: number;
  readonly balancePct: number;
  readonly isAcceptable: boolean;
  readonly commitBlockedReason: string | null;
  readonly advisoryUnderOffer: boolean;
  readonly disabledAll: boolean;
  readonly lang: UiLang;
  readonly onSelectBootDir: (dir: BarterBootDirection) => void;
  readonly onChangeBootDraft: (raw: string) => void;
  readonly onBlurBootDraft: () => void;
  readonly onMatchBalance: () => void;
  readonly onCommitBarter: () => void;
  readonly onAutoBalance: () => void;
  readonly onResetOffer: () => void;
}

/** Bottom Barter Footer with `240x24` FairnessMeterTrough, Verdict seal & Antique-Gold Commit CTA. */
export function BarterPartnerPanel({
  data,
  activePartnerId,
  activePartnerLabel,
  isHostActivePartner,
  loading,
  giveSum,
  takeSum,
  giveCount,
  takeCount,
  effectiveBootDir,
  activeBootDraft,
  maxBootForDir,
  maxPlayerBoot,
  maxNpcBoot,
  clampedPlayerBoot,
  clampedNpcBoot,
  playerBoot,
  npcBoot,
  effectiveGive,
  effectiveTake,
  totalVolume,
  balancePct,
  isAcceptable,
  commitBlockedReason,
  advisoryUnderOffer,
  disabledAll,
  lang,
  onSelectBootDir,
  onChangeBootDraft,
  onBlurBootDraft,
  onMatchBalance,
  onCommitBarter,
  onAutoBalance,
  onResetOffer,
}: BarterPartnerPanelProps) {
  const basketsEmpty = giveCount === 0 && takeCount === 0;
  const isOneSidedGift = giveCount > 0 && takeCount === 0 && clampedNpcBoot === 0;
  const canRequestNpc = giveSum > takeSum && maxNpcBoot > 0;
  const ratio = effectiveTake > 0 ? effectiveGive / effectiveTake : 1;
  const meterColor =
    totalVolume === 0
      ? "var(--ttd-brass-bright)"
      : isAcceptable || isOneSidedGift
        ? "var(--ttd-meter-good)"
        : ratio >= 0.75
          ? "var(--ttd-meter-warn)"
          : "var(--ttd-meter-bad)";
  const verdictIcon =
    totalVolume === 0
      ? "/assets/icons/ui/badge_star_dao.png"
      : isAcceptable || isOneSidedGift
        ? "/assets/ui/ornaments/seal_jade.png"
        : "/assets/ui/ornaments/seal_vermilion.png";
  const commitDisabled = disabledAll || activePartnerId.length === 0 || commitBlockedReason !== null;
  const resetDisabled =
    giveCount === 0 && takeCount === 0 && playerBoot === 0 && npcBoot === 0 && clampedPlayerBoot === 0 && clampedNpcBoot === 0;
  const bootInputDisabled = basketsEmpty || maxBootForDir === 0;
  const theyAddTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:barter:boot_they_add",
    disabled: canRequestNpc,
    placement: "top-left",
    inlineFallback: buildInlineTooltip(
      "ui:barter:boot_they_add",
      uiText(lang, "They Add", "Họ bù", "对方补"),
      uiText(lang, "Requires your offered value to exceed counterparty's and peer to hold spare stones.", "Cần giá bạn đưa ra cao hơn và đối phương có linh thạch.", "需我方出价高于对方且对方持有灵石。"),
    ),
  });
  const commitTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:barter:commit",
    disabled: commitBlockedReason === null,
    placement: "top-left",
    inlineFallback:
      commitBlockedReason !== null
        ? buildInlineTooltip("ui:barter:commit", uiText(lang, "Commit Barter", "Chốt Trao Đổi", "确认交换"), commitBlockedReason)
        : undefined,
  });

  return (
    <>
      <section
        className="ttd-v1-inset"
        data-testid="barter-footer-bar"
        style={{ display: "flex", flexDirection: "column", gap: 8, padding: "10px 12px" }}
      >
        {/* Row 1: Always-visible Spirit-Stone Top-Up controls + Match Balance */}
        <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap", fontSize: "var(--ttd-text-small)" }}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 4, color: "var(--ttd-ink-gilt)", fontWeight: 700 }}>
            <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
            {uiText(lang, "Spirit-Stone Top-Up:", "Bù linh thạch:", "灵石差价：")}
          </span>

          <div
            role="group"
            aria-label={uiText(lang, "Top-up direction", "Chiều bù linh thạch", "补差方向")}
            data-testid="barter-boot-segmented"
            style={{
              display: "inline-flex",
              borderRadius: 2,
              border: "1px solid var(--ttd-brass-dim)",
              backgroundColor: "var(--ttd-parchment-well)",
              overflow: "hidden",
            }}
          >
            <button
              type="button"
              aria-pressed={effectiveBootDir === "player"}
              data-testid="btn-barter-boot-dir-player"
              style={{
                minHeight: 30,
                padding: "4px 10px",
                border: "none",
                backgroundColor: effectiveBootDir === "player" ? "var(--ttd-lacquer-bg)" : "transparent",
                color: effectiveBootDir === "player" ? "var(--ttd-gold-tab)" : "var(--ttd-ink-dark)",
                fontFamily: "var(--ttd-font-body)",
                fontSize: "var(--ttd-text-small)",
                fontWeight: effectiveBootDir === "player" ? 700 : 600,
                cursor: "pointer",
              }}
              onClick={() => onSelectBootDir("player")}
            >
              {uiText(lang, "You Add", "Bạn bù", "我方补")}
            </button>
            <span {...theyAddTip} style={{ display: "inline-flex" }}>
              <button
                type="button"
                aria-pressed={effectiveBootDir === "npc"}
                disabled={!canRequestNpc}
                data-testid="btn-barter-boot-dir-npc"
                style={{
                  minHeight: 30,
                  padding: "4px 10px",
                  border: "none",
                  borderLeft: "1px solid var(--ttd-brass-dim)",
                  backgroundColor: effectiveBootDir === "npc" ? "var(--ttd-lacquer-bg)" : "transparent",
                  color: !canRequestNpc
                    ? "var(--ttd-ink-muted)"
                    : effectiveBootDir === "npc"
                      ? "var(--ttd-gold-tab)"
                      : "var(--ttd-ink-dark)",
                  opacity: !canRequestNpc ? 0.55 : 1,
                  fontFamily: "var(--ttd-font-body)",
                  fontSize: "var(--ttd-text-small)",
                  fontWeight: effectiveBootDir === "npc" ? 700 : 600,
                  cursor: !canRequestNpc ? "not-allowed" : "pointer",
                }}
                onClick={() => onSelectBootDir("npc")}
              >
                {uiText(lang, "They Add", "Họ bù", "对方补")}
              </button>
            </span>
          </div>

          <input
            id="barter-boot-input"
            type="number"
            min={0}
            max={maxBootForDir}
            value={activeBootDraft}
            placeholder="0"
            disabled={bootInputDisabled}
            data-testid={effectiveBootDir === "player" ? "barter-boot-input" : "barter-npc-boot-input"}
            onChange={(ev) => onChangeBootDraft(ev.target.value)}
            onBlur={onBlurBootDraft}
            style={{
              width: 116,
              height: 32,
              padding: "4px 8px",
              borderRadius: 2,
              border: `1px solid ${bootInputDisabled ? "var(--ttd-parchment-border)" : "var(--ttd-sepia-line)"}`,
              backgroundColor: bootInputDisabled ? "var(--ttd-parchment-well)" : "var(--ttd-parchment-base)",
              color: bootInputDisabled ? "var(--ttd-ink-muted)" : "var(--ttd-ink-dark)",
              opacity: bootInputDisabled ? 0.6 : 1,
              cursor: bootInputDisabled ? "not-allowed" : "text",
              fontFamily: "var(--ttd-font-body)",
              fontSize: "var(--ttd-text-body)",
              fontWeight: 700,
              fontVariantNumeric: "tabular-nums",
            }}
          />

          <span style={{ display: "inline-flex", alignItems: "center", gap: 4, color: "var(--ttd-ink-muted)", fontSize: "var(--ttd-text-xs)" }}>
            <span>/</span>
            <SpiritStoneAmount amount={maxBootForDir} size={14} mode="icon" />
            <span>({effectiveBootDir === "player"
              ? uiText(lang, "offer", "bù thêm", "我方补差")
              : uiText(lang, "30% & peer cap", "30% & túi NPC", "限30%及对方灵石")})</span>
          </span>

          <button
            type="button"
            className="ttd-wood-btn"
            disabled={basketsEmpty || (takeSum <= giveSum && !canRequestNpc) || (takeSum > giveSum && maxPlayerBoot <= 0)}
            data-testid="btn-barter-match-balance"
            style={{ minHeight: 32, marginLeft: "auto" }}
            onClick={onMatchBalance}
          >
            <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
            {uiText(lang, "Match Balance", "Bù Cân Giá", "补平差价")}
          </button>
        </div>

        {/* Row 2: 240x24 recessed FairnessMeterTrough paired side-by-side with Verdict & Offer vs Ask */}
        <div style={{ display: "flex", alignItems: "center", gap: 12, flexWrap: "wrap" }}>
          <div
            className="ttd-kit-bar-trough"
            data-testid="barter-balance-meter"
            style={{
              width: 240,
              height: 24,
              flexShrink: 0,
              backgroundColor: "var(--ttd-meter-trough)",
              border: "1px solid var(--ttd-brass-bright)",
              borderRadius: 2,
              overflow: "hidden",
            }}
          >
            <div style={{ height: "100%", width: `${balancePct}%`, backgroundColor: meterColor }} />
          </div>

          <div style={{ display: "flex", alignItems: "center", gap: 6, flex: 1, minWidth: 200, flexWrap: "wrap" }}>
            <img src={verdictIcon} alt="" width={18} height={18} style={{ objectFit: "contain" }} />
            <strong
              data-testid="barter-appraisal-status"
              style={{
                fontSize: "var(--ttd-text-small)",
                color: totalVolume === 0 ? "var(--ttd-ink-gilt)" : isAcceptable || isOneSidedGift ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)",
              }}
            >
              {totalVolume === 0
                ? uiText(lang, "Awaiting selection", "Chờ chọn vật phẩm", "等待选品")
                : isOneSidedGift
                  ? uiText(lang, "Gift / Generous Offer", "Tặng lễ / Hào phóng", "赠礼 / 慷慨相赠")
                  : isAcceptable
                    ? uiText(lang, "Fair / Favorable", "Đạt giá trị", "等价/合算")
                    : uiText(lang, "Below base appraisal (peer upgrade WTP may still accept)", "Dưới giá gốc (NPC cần nâng cấp vẫn có thể chấp nhận)", "低于基础估价（对方急需升级仍可能接受）")}
            </strong>
          </div>

          <div style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-small)", fontWeight: 700, fontVariantNumeric: "tabular-nums" }}>
            <span style={{ color: "var(--ttd-ink-gilt)" }}>{uiText(lang, "Offer", "Đưa", "出价")}:</span>
            <SpiritStoneAmount amount={Math.round(effectiveGive)} size={14} testId="barter-give-total" />
            <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "vs Ask", "so Đòi", "对比")}</span>
            <SpiritStoneAmount amount={Math.round(effectiveTake)} size={14} testId="barter-take-total" />
          </div>
        </div>

        {commitBlockedReason !== null && (
          <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-delta-warn)", fontWeight: 600 }} data-testid="barter-commit-guard">
            {commitBlockedReason}
          </div>
        )}
        {commitBlockedReason === null && advisoryUnderOffer && (
          <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-delta-warn)", fontStyle: "italic" }} data-testid="barter-under-offer-advisory">
            {uiText(
              lang,
              "Offer is below raw base value — allowed to submit if peer values an upgrade (up to 1.15× WTP).",
              "Giá đưa ra thấp hơn giá gốc — vẫn có thể gửi nếu đối phương định giá nâng cấp (tối đa 1.15×).",
              "出价低于基础估价——若对方有升级需求（最高1.15×溢价）仍可提交尝试。",
            )}
          </div>
        )}

        {/* Row 3: Action Strip with Antique Gold Commit Barter (ZERO Cinnabar!) */}
        <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap", paddingTop: 2 }}>
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={takeSum <= 0 || data.player_items.length === 0}
            style={{ minHeight: 34 }}
            onClick={onAutoBalance}
          >
            {uiText(lang, "Auto-Balance", "Tự cân giá", "自动配平")}
          </button>
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={resetDisabled}
            style={{ minHeight: 34 }}
            onClick={onResetOffer}
          >
            {uiText(lang, "Reset Tray", "Đặt lại khay", "重置托盘")}
          </button>
          <span {...commitTip} style={{ display: "inline-flex", marginLeft: "auto" }}>
            <button
              type="button"
              className="ttd-btn-gold"
              disabled={commitDisabled}
              data-testid="btn-barter-commit"
              style={{ minHeight: 36, padding: "6px 18px", fontSize: "var(--ttd-text-body)" }}
              onClick={onCommitBarter}
            >
              {uiText(lang, "Commit Barter", "Chốt Trao Đổi", "确认交换")}
            </button>
          </span>
        </div>
      </section>

      {!loading && !isHostActivePartner && (
        <div style={NOTICE_STYLE} role="status" data-testid="barter-partner-mismatch">
          {uiText(
            lang,
            `${activePartnerLabel} is not colocated for barter. Switch to ${data.partner_name || "a local peer"} to trade.`,
            `${activePartnerLabel} không ở cùng địa điểm để trao đổi. Hãy chuyển sang ${data.partner_name || "tu sĩ tại chỗ"}.`,
            `${activePartnerLabel} 未与你同处一地，无法易物。请切换至${data.partner_name || "同地修士"}。`,
          )}
        </div>
      )}
    </>
  );
}
