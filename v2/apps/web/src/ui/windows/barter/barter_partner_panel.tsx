/**
 * Extracted Barter counterparty selector, regard gauge, Spirit-Stone Boot controls,
 * balance meter, and action strip (`RC15-8C-P1-03`, keeps `barter/route.tsx` <= 450 LOC).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import type { BarterDetailView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import {
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatLt,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { PANEL_KPI_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import {
  WARM_MIN_ATTITUDE,
  type BarterBootDirection,
  type PeerSummaryLike,
} from "./barter_helpers.js";

export interface BarterPartnerPanelProps {
  readonly data: BarterDetailView;
  readonly peerMeta: ReadonlyMap<string, PeerSummaryLike>;
  readonly activePartnerId: string;
  readonly activePartnerLabel: string;
  readonly isHostActivePartner: boolean;
  readonly warmEnough: boolean;
  readonly loading: boolean;
  readonly giveSum: number;
  readonly takeSum: number;
  readonly giveCount: number;
  readonly takeCount: number;
  readonly effectiveBootDir: BarterBootDirection;
  readonly activeBootDraft: string;
  readonly maxBootForDir: number;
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
  readonly tier1Qty: number;
  readonly disabledAll: boolean;
  readonly lang: UiLang;
  readonly onSelectPartner: (partnerId: string) => void;
  readonly onSwitchToHostPartner: () => void;
  readonly onSelectBootDir: (dir: BarterBootDirection) => void;
  readonly onChangeBootDraft: (raw: string) => void;
  readonly onBlurBootDraft: () => void;
  readonly onChangeTier1Qty: (qty: number) => void;
  readonly onCommitBarter: () => void;
  readonly onCommitTier1: () => void;
  readonly onAutoBalance: () => void;
  readonly onResetOffer: () => void;
}

/** Counterparty selector, regard gauge, boot controls, and commit actions for Barter. */
export function BarterPartnerPanel({
  data,
  peerMeta,
  activePartnerId,
  activePartnerLabel,
  isHostActivePartner,
  warmEnough,
  loading,
  giveSum,
  takeSum,
  giveCount,
  takeCount,
  effectiveBootDir,
  activeBootDraft,
  maxBootForDir,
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
  tier1Qty,
  disabledAll,
  lang,
  onSelectPartner,
  onSwitchToHostPartner,
  onSelectBootDir,
  onChangeBootDraft,
  onBlurBootDraft,
  onChangeTier1Qty,
  onCommitBarter,
  onCommitTier1,
  onAutoBalance,
  onResetOffer,
}: BarterPartnerPanelProps) {
  const basketsEmpty = giveCount === 0 && takeCount === 0;
  const attitudePct = Math.max(0, Math.min(100, (data.partner_attitude + 100) / 2));
  const selectValue = data.partner_ids.includes(activePartnerId)
    ? activePartnerId
    : (data.partner_id ?? data.partner_ids[0] ?? "");

  return (
    <>
      <section style={PANEL_SECTION_STYLE}>
        <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
          {data.partner_ids.length > 0 && (
            <select
              className="ttd-input"
              value={selectValue}
              disabled={data.partner_ids.length <= 1 && isHostActivePartner}
              aria-label={uiText(lang, "Counterparty", "Đối phương", "交易对象")}
              data-testid="barter-partner-select"
              onChange={(ev) => {
                onSelectPartner(ev.target.value);
                playUiCue("tab_switch");
              }}
            >
              {data.partner_ids.map((pid) => (
                <option key={pid} value={pid}>
                  {peerMeta.get(pid)?.name ?? (pid === data.partner_id ? data.partner_name : pid)}
                </option>
              ))}
            </select>
          )}
          {!isHostActivePartner && data.partner_id !== null && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-active"
              data-testid="btn-barter-switch-host-partner"
              onClick={onSwitchToHostPartner}
            >
              {uiText(
                lang,
                `Switch to ${data.partner_name}`,
                `Chuyển sang ${data.partner_name}`,
                `切换至 ${data.partner_name}`,
              )}
            </button>
          )}
          {isHostActivePartner && (
            <div style={{ flex: 1, minWidth: 120 }}>
              <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)" }}>
                <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Regard", "Thái độ", "好感")}</span>
                <strong style={{ color: warmEnough ? "var(--ttd-ink-gilt)" : "var(--ttd-cinnabar-light)", fontVariantNumeric: "tabular-nums" }}>
                  {data.partner_attitude} / {WARM_MIN_ATTITUDE}+
                </strong>
              </div>
              <div className="ttd-kit-bar-trough" style={{ height: 7, marginTop: 2 }}>
                <div style={{ width: `${attitudePct}%`, height: "100%", backgroundColor: warmEnough ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)" }} />
              </div>
            </div>
          )}
        </div>

        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }}>
          <div style={PANEL_KPI_STYLE}>
            <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Your Offer", "Đưa ra", "你的出价")}</span>
            <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }} data-testid="barter-give-total">
              {formatLt(effectiveGive)}
            </strong>
          </div>
          <div style={PANEL_KPI_STYLE}>
            <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Counterparty", "Yêu cầu", "对方物品")}</span>
            <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }} data-testid="barter-take-total">
              {formatLt(effectiveTake)}
            </strong>
          </div>
        </div>

        <div style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-xs)", flexWrap: "wrap" }}>
          <span style={{ color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "Spirit-Stone Boot:", "Bù Linh Thạch:", "补差灵石：")}
          </span>
          {giveSum > takeSum && (
            <div role="group" aria-label={uiText(lang, "Boot direction", "Chiều bù linh thạch", "补差方向")} style={{ display: "inline-flex", gap: 3 }}>
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${effectiveBootDir === "player" ? "ttd-btn-active" : ""}`}
                data-testid="btn-barter-boot-dir-player"
                onClick={() => onSelectBootDir("player")}
              >
                {uiText(lang, "I Add", "Tôi bù", "我方补")}
              </button>
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${effectiveBootDir === "npc" ? "ttd-btn-active" : ""}`}
                data-testid="btn-barter-boot-dir-npc"
                onClick={() => onSelectBootDir("npc")}
              >
                {uiText(lang, "Request LT", "Yêu cầu bù", "向对方索")}
              </button>
            </div>
          )}
          <input
            id="barter-boot-input"
            type="number"
            min={0}
            max={maxBootForDir}
            value={activeBootDraft}
            placeholder="0"
            disabled={basketsEmpty || maxBootForDir === 0}
            className="ttd-input"
            style={{ flex: "none", width: 72 }}
            data-testid={effectiveBootDir === "player" ? "barter-boot-input" : "barter-npc-boot-input"}
            onChange={(ev) => onChangeBootDraft(ev.target.value)}
            onBlur={onBlurBootDraft}
          />
          <span style={{ color: "var(--ttd-ink-muted)" }}>
            / {maxBootForDir} LT ({effectiveBootDir === "player"
              ? uiText(lang, "offer", "bù thêm", "我方补差")
              : uiText(lang, "ask · 30% & peer purse cap", "yêu cầu · tối đa 30% & túi NPC", "索取 · 限30%及对方灵石")})
          </span>
        </div>

        <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
          <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)" }}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 4, color: "var(--ttd-ink-muted)" }}>
              <img src="/assets/icons/ui/medallion_trade_flow.png" alt="" aria-hidden="true" width={13} height={13} style={{ objectFit: "contain" }} />
              {uiText(lang, "Appraisal Balance Meter", "Cân Bằng Định Giá", "估价天平")}
            </span>
            <strong style={{ color: totalVolume === 0 ? "var(--ttd-ink-muted)" : isAcceptable ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)" }}>
              {totalVolume === 0
                ? uiText(lang, "Neutral", "Cân bằng", "持平")
                : isAcceptable
                  ? uiText(lang, "Fair / Favorable", "Đạt giá trị", "等价/合算")
                  : uiText(lang, "Below base appraisal (peer upgrade WTP may still accept)", "Dưới giá gốc (NPC cần nâng cấp vẫn có thể chấp nhận)", "低于基础估价（对方急需升级仍可能接受）")}
            </strong>
          </div>
          <div className="ttd-kit-bar-trough" style={{ height: 10 }} data-testid="barter-balance-meter">
            <div
              style={{
                height: "100%",
                width: `${balancePct}%`,
                backgroundColor: totalVolume === 0 ? "var(--ttd-brass)" : isAcceptable ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
              }}
            />
          </div>
        </div>

        {commitBlockedReason !== null && (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }} data-testid="barter-commit-guard">
            {commitBlockedReason}
          </div>
        )}
        {commitBlockedReason === null && advisoryUnderOffer && (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-warn)", fontStyle: "italic" }} data-testid="barter-under-offer-advisory">
            {uiText(
              lang,
              "Offer is below raw base value — allowed to submit if peer values an upgrade (up to 1.15× WTP).",
              "Giá đưa ra thấp hơn giá gốc — vẫn có thể gửi nếu đối phương định giá nâng cấp (tối đa 1.15×).",
              "出价低于基础估价——若对方有升级需求（最高1.15×溢价）仍可提交尝试。",
            )}
          </div>
        )}

        <div style={FILTER_ROW_STYLE}>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={disabledAll || activePartnerId.length === 0 || commitBlockedReason !== null}
            title={commitBlockedReason ?? undefined}
            data-testid="btn-barter-commit"
            onClick={onCommitBarter}
          >
            {uiText(lang, "Commit Barter", "Chốt Trao Đổi", "确认交换")}
          </button>
          <label style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)" }}>
            <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "T1 Qty:", "SL B1:", "一阶数量：")}</span>
            <input
              type="number"
              min={1}
              max={99}
              value={tier1Qty}
              className="ttd-input"
              style={{ flex: "none", width: 54 }}
              data-testid="barter-tier1-qty"
              onChange={(ev) => onChangeTier1Qty(Math.max(1, Math.min(99, Math.round(Number(ev.target.value) || 1))))}
            />
          </label>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={disabledAll || activePartnerId.length === 0 || !isHostActivePartner}
            data-testid="btn-barter-tier1"
            title={
              !isHostActivePartner
                ? uiText(lang, "Switch to a colocated counterparty first.", "Hãy chuyển sang đối phương cùng địa điểm trước.", "请先切换至同地点的交易对象。")
                : uiText(
                    lang,
                    `Buys ${tier1Qty} tier-1 item(s) at the peer's appraised unit value.`,
                    `Mua ${tier1Qty} vật phẩm bậc 1 theo đúng giá định lượng của đối phương.`,
                    `按对方估价购入 ${tier1Qty} 件一阶物品。`,
                  )
            }
            onClick={onCommitTier1}
          >
            {uiText(lang, `Tier-1 Offer (×${tier1Qty})`, `Đổi Bậc 1 (×${tier1Qty})`, `一阶交易 (×${tier1Qty})`)}
          </button>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={takeSum <= 0 || data.player_items.length === 0}
            onClick={onAutoBalance}
          >
            {uiText(lang, "Auto-Balance", "Tự cân giá", "自动配平")}
          </button>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={giveCount === 0 && takeCount === 0 && playerBoot === 0 && npcBoot === 0 && clampedPlayerBoot === 0 && clampedNpcBoot === 0}
            onClick={onResetOffer}
          >
            {uiText(lang, "Clear", "Xóa chọn", "清空")}
          </button>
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
