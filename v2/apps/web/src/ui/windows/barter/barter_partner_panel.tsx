/**
 * Bottom `BarterFooter` (`BarterPartnerPanel`) implementing v1 `barter_window.gd:1994-2355`:
 * - Requires `Propose & Appraise Barter` before `Commit Barter` unlocks (`idle` / `appraising` / `fresh` / `stale`).
 * - Shows `v_npc_received` vs `v_npc_ask_total`, `Will Accept` seal vs `Short by X LT`, `cargo_ok` check + Inventory link.
 * - Arms Cancel-first `BarterConfirmPanel` before committing (never blind unconfirmed commit!).
 * - `240x24px` recessed `FairnessMeterTrough`, Antique Gold CTA (ZERO Cinnabar!), `Ctrl+C` copyable appraisal.
 *
 * Strictly zero raw `#hex` literals and zero unwrapped disabled button tooltips.
 */

import { useEffect, useState } from "react";
import type { BarterDetailView } from "@ttd/bridge-types";
import {
  NOTICE_STYLE,
  SpiritStoneAmount,
  navigateToWindow,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  evaluateAppraisedBarterFairness,
  resolveBarterCommitGuard,
  type BarterAppraisalPhase,
  type BarterAppraisalResult,
  type ExtendedBarterItemDto,
} from "./barter_appraisal.js";
import { BarterConfirmPanel } from "./BarterConfirmPanel.js";
import type { BarterBootDirection } from "./barter_helpers.js";

/** Builds deduplicated counterparty IDs guaranteeing `data.partner_id` is included (`RC16-8C-P1-02`). */
export function buildOptionPartnerIds(data: Pick<BarterDetailView, "partner_id" | "partner_ids">): readonly string[] {
  return data.partner_id !== null && data.partner_id.length > 0 && !data.partner_ids.includes(data.partner_id)
    ? [data.partner_id, ...data.partner_ids]
    : data.partner_ids;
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
  readonly giveItems?: readonly ExtendedBarterItemDto[];
  readonly takeItems?: readonly ExtendedBarterItemDto[];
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
  readonly appraisalPhase?: BarterAppraisalPhase;
  readonly appraisalResult?: BarterAppraisalResult | null;
  readonly disabledAll: boolean;
  readonly lang: UiLang;
  readonly onSelectBootDir: (dir: BarterBootDirection) => void;
  readonly onChangeBootDraft: (raw: string) => void;
  readonly onBlurBootDraft: () => void;
  readonly onMatchBalance: () => void;
  readonly onProposeAppraise?: () => void;
  readonly onCommitBarter: () => void;
  readonly onAutoBalance: () => void;
  readonly onResetOffer: () => void;
}

/** Bottom Barter Footer with Propose & Appraise gate, Cancel-first confirm & FairnessMeterTrough. */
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
  giveItems = [],
  takeItems = [],
  effectiveBootDir,
  activeBootDraft,
  maxBootForDir,
  maxPlayerBoot,
  maxNpcBoot,
  clampedPlayerBoot,
  clampedNpcBoot,
  playerBoot,
  npcBoot,
  commitBlockedReason,
  appraisalPhase = "idle",
  appraisalResult = null,
  disabledAll,
  lang,
  onSelectBootDir,
  onChangeBootDraft,
  onBlurBootDraft,
  onMatchBalance,
  onProposeAppraise,
  onCommitBarter,
  onAutoBalance,
  onResetOffer,
}: BarterPartnerPanelProps) {
  const [confirmArmed, setConfirmArmed] = useState(false);
  const [copiedAppraisal, setCopiedAppraisal] = useState(false);

  useEffect(() => {
    setConfirmArmed(false);
    setCopiedAppraisal(false);
  }, [activePartnerId, appraisalPhase, giveCount, takeCount, clampedPlayerBoot, clampedNpcBoot]);

  const basketsEmpty = giveCount === 0 && takeCount === 0;
  const effGiveForBoot =
    appraisalPhase === "fresh" && appraisalResult !== null && appraisalResult.valid
      ? appraisalResult.v_npc_received
      : giveSum;
  const effTakeForBoot =
    appraisalPhase === "fresh" && appraisalResult !== null && appraisalResult.valid
      ? appraisalResult.v_npc_ask_total
      : takeSum;
  const canRequestNpc = effGiveForBoot > effTakeForBoot && maxNpcBoot > 0;
  const fairness = evaluateAppraisedBarterFairness(
    appraisalResult,
    appraisalPhase,
    clampedPlayerBoot,
    clampedNpcBoot,
  );
  const fullCommitGuard = resolveBarterCommitGuard({
    baseBlockedReason: commitBlockedReason,
    phase: appraisalPhase,
    appraisal: appraisalResult,
    fairness,
    lang,
  });

  const proposeBlockedReason =
    commitBlockedReason !== null
      ? commitBlockedReason
      : appraisalPhase === "appraising"
        ? uiText(lang, "Appraisal running...", "Đang thẩm định...", "正在估价中...")
        : null;
  const proposeDisabled = disabledAll || activePartnerId.length === 0 || proposeBlockedReason !== null;
  const commitDisabled = disabledAll || activePartnerId.length === 0 || fullCommitGuard !== null;
  const resetDisabled =
    appraisalPhase === "appraising" ||
    (basketsEmpty && playerBoot === 0 && npcBoot === 0 && clampedPlayerBoot === 0 && clampedNpcBoot === 0 && appraisalResult === null);
  const bootInputDisabled = basketsEmpty || maxBootForDir === 0;

  const meterWidthPct = fairness.hasEval ? Math.round(fairness.ratio * 100) : 0;
  const meterColor = !fairness.hasEval
    ? "var(--ttd-brass-bright)"
    : fairness.willAccept
      ? "var(--ttd-meter-good)"
      : fairness.ratio >= 0.75
        ? "var(--ttd-meter-warn)"
        : "var(--ttd-meter-bad)";
  const verdictIcon = !fairness.hasEval
    ? "/assets/icons/ui/badge_star_dao.png"
    : fairness.willAccept
      ? "/assets/ui/ornaments/seal_jade.png"
      : "/assets/ui/ornaments/seal_vermilion.png";

  const copyAppraisal = (): void => {
    if (!fairness.hasEval) return;
    const text = `${activePartnerLabel}: Offer ${fairness.offerTotal} LT vs Ask ${fairness.askTotal} LT (${fairness.willAccept ? "Will Accept" : `Short by ${fairness.shortBy} LT`})`;
    if (typeof navigator !== "undefined" && navigator.clipboard?.writeText) {
      void navigator.clipboard.writeText(text).then(() => setCopiedAppraisal(true)).catch(() => {});
    } else {
      setCopiedAppraisal(true);
    }
  };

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
  const proposeTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:barter:propose",
    disabled: proposeBlockedReason === null,
    placement: "top-left",
    inlineFallback:
      proposeBlockedReason !== null
        ? buildInlineTooltip("ui:barter:propose", uiText(lang, "Propose & Appraise Barter", "Đề Xuất & Thẩm Định", "提议并估价"), proposeBlockedReason)
        : undefined,
  });
  const commitTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:barter:commit",
    disabled: fullCommitGuard === null,
    placement: "top-left",
    inlineFallback:
      fullCommitGuard !== null
        ? buildInlineTooltip("ui:barter:commit", uiText(lang, "Commit Barter", "Chốt Trao Đổi", "确认交换"), fullCommitGuard)
        : undefined,
  });

  const receivingManual = takeItems.some((it) => {
    const c = it.category.toLowerCase();
    return c.includes("cong_phap") || c.includes("manual");
  });

  return (
    <>
      <section
        className="ttd-v1-inset"
        data-testid="barter-footer-bar"
        style={{ display: "flex", flexDirection: "column", gap: 8, padding: "10px 12px" }}
      >
        {/* Row 1: Spirit-Stone Top-Up controls + Match Balance */}
        <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap", fontSize: "var(--ttd-text-small)" }}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 4, color: "var(--ttd-ink-gilt)", fontWeight: 700 }}>
            <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
            {uiText(lang, "Spirit-Stone Top-Up:", "Bù linh thạch:", "灵石差价：")}
          </span>

          <div
            role="group"
            aria-label={uiText(lang, "Top-up direction", "Chiều bù linh thạch", "补差方向")}
            data-testid="barter-boot-segmented"
            style={{ display: "inline-flex", borderRadius: 2, border: "1px solid var(--ttd-brass-dim)", backgroundColor: "var(--ttd-parchment-well)", overflow: "hidden" }}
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
                  color: !canRequestNpc ? "var(--ttd-ink-muted)" : effectiveBootDir === "npc" ? "var(--ttd-gold-tab)" : "var(--ttd-ink-dark)",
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
            <span>({effectiveBootDir === "player" ? uiText(lang, "offer", "bù thêm", "我方补差") : uiText(lang, "30% & peer cap", "30% & túi NPC", "限30%及对方灵石")})</span>
          </span>

          <button
            type="button"
            className="ttd-wood-btn"
            disabled={basketsEmpty || (effTakeForBoot <= effGiveForBoot && !canRequestNpc) || (effTakeForBoot > effGiveForBoot && maxPlayerBoot <= 0)}
            data-testid="btn-barter-match-balance"
            style={{ minHeight: 32, marginLeft: "auto" }}
            onClick={onMatchBalance}
          >
            <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
            {uiText(lang, "Match Balance", "Bù Cân Giá", "补平差价")}
          </button>
        </div>

        {/* Row 2: 240x24 recessed FairnessMeterTrough + Appraisal Verdict (`Will Accept` / `Short by X`) */}
        <div
          tabIndex={0}
          onKeyDown={(ev) => {
            if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === "c") {
              ev.preventDefault();
              copyAppraisal();
            }
          }}
          style={{ display: "flex", alignItems: "center", gap: 12, flexWrap: "wrap" }}
        >
          <div
            className="ttd-kit-bar-trough"
            data-testid="barter-balance-meter"
            style={{ width: 240, height: 24, flexShrink: 0, backgroundColor: "var(--ttd-meter-trough)", border: "1px solid var(--ttd-brass-bright)", borderRadius: 2, overflow: "hidden" }}
          >
            <div style={{ height: "100%", width: `${meterWidthPct}%`, backgroundColor: meterColor }} />
          </div>

          <div style={{ display: "flex", alignItems: "center", gap: 6, flex: 1, minWidth: 180, flexWrap: "wrap" }}>
            <img src={verdictIcon} alt="" width={18} height={18} style={{ objectFit: "contain" }} />
            <strong
              data-testid="barter-appraisal-status"
              style={{
                fontSize: "var(--ttd-text-small)",
                color: !fairness.hasEval ? "var(--ttd-ink-gilt)" : fairness.willAccept ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)",
              }}
            >
              {!fairness.hasEval
                ? uiText(lang, "Awaiting Appraisal", "Chờ thẩm định", "等待估价")
                : fairness.npcBootOverCap
                  ? uiText(lang, `Top-up over limit (${Math.floor(fairness.npcBootMax ?? 0)} LT)`, `Vượt giới hạn bù (${Math.floor(fairness.npcBootMax ?? 0)} LT)`, `补差超限（${Math.floor(fairness.npcBootMax ?? 0)} 灵石）`)
                  : fairness.willAccept
                    ? uiText(lang, "Will Accept", "Chấp nhận trao đổi", "对方愿意成交")
                    : uiText(lang, `Short by ${fairness.shortBy} LT`, `Còn thiếu ${fairness.shortBy} LT`, `尚差 ${fairness.shortBy} 灵石`)}
            </strong>
          </div>

          <div style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-small)", fontWeight: 700, fontVariantNumeric: "tabular-nums" }}>
            <span style={{ color: "var(--ttd-ink-gilt)" }}>{uiText(lang, "Offer", "Đưa", "出价")}:</span>
            <SpiritStoneAmount amount={fairness.hasEval ? fairness.offerTotal : 0} size={14} testId="barter-give-total" />
            <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "vs Ask", "so Đòi", "对比")}</span>
            <SpiritStoneAmount amount={fairness.hasEval ? fairness.askTotal : 0} size={14} testId="barter-take-total" />
            {fairness.hasEval && (
              <button
                type="button"
                className="ttd-tooltip-link"
                data-testid="btn-barter-copy-appraisal"
                style={{ fontSize: "var(--ttd-text-xs)", padding: 0 }}
                onClick={copyAppraisal}
              >
                {copiedAppraisal ? uiText(lang, "Copied!", "Đã chép!", "已复制！") : "Ctrl+C"}
              </button>
            )}
          </div>
        </div>

        {/* Appraisal Phase Badge (`Appraising…` / `Fresh` / `Stale` / `Idle`) */}
        <div
          data-testid="barter-appraisal-phase"
          data-phase={appraisalPhase}
          style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)", fontWeight: 600 }}
        >
          {appraisalPhase === "appraising" ? (
            <span style={{ color: "var(--ttd-delta-warn)" }}>
              {uiText(lang, "Appraising… evaluating NPC valuation.", "Đang thẩm định giá trị NPC...", "正在评估对方估价…")}
            </span>
          ) : appraisalPhase === "stale" ? (
            <span style={{ color: "var(--ttd-delta-warn)" }}>
              {uiText(lang, "Appraisal out of date — re-appraise after tray change.", "Thẩm định đã cũ — hãy thẩm định lại sau khi thay đổi khay.", "估价已过期——变更托盘后请重新估价。")}
            </span>
          ) : appraisalPhase === "fresh" && appraisalResult !== null && appraisalResult.valid ? (
            <span style={{ color: "var(--ttd-delta-pos)" }}>
              {uiText(
                lang,
                `Appraisal fresh${appraisalResult.mirror_fights_run > 0 ? ` (${appraisalResult.mirror_fights_run} mirror duels)` : ""}${appraisalResult.from_cache ? " · cached" : ""}${appraisalResult.source === "fallback" ? " · offline estimate" : ""}.`,
                `Thẩm định mới nhất${appraisalResult.mirror_fights_run > 0 ? ` (${appraisalResult.mirror_fights_run} trận mô phỏng)` : ""}${appraisalResult.from_cache ? " · lưu đệm" : ""}${appraisalResult.source === "fallback" ? " · ước tính cục bộ" : ""}.`,
                `估价最新${appraisalResult.mirror_fights_run > 0 ? `（${appraisalResult.mirror_fights_run} 场镜像演武）` : ""}${appraisalResult.from_cache ? " · 缓存" : ""}${appraisalResult.source === "fallback" ? " · 离线估算" : ""}。`,
              )}
            </span>
          ) : (
            <span style={{ color: "var(--ttd-ink-gilt)" }}>
              {uiText(lang, "Select items on either side, then click Propose & Appraise Barter.", "Chọn vật phẩm ở hai bên rồi nhấn Đề Xuất & Thẩm Định.", "请先勾选物品，再点击「提议并估价」。")}
            </span>
          )}
        </div>

        {appraisalPhase === "fresh" && appraisalResult !== null && appraisalResult.valid && (appraisalResult.player_items?.length ?? 0) > 0 && (
          <div
            data-testid="barter-appraisal-mirror-items"
            style={{ display: "flex", flexDirection: "column", gap: 3, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}
          >
            {appraisalResult.player_items!.map((it, idx) => (
              <div key={`${it.item_id}-${idx}`} style={{ display: "flex", flexWrap: "wrap", gap: 6, alignItems: "center" }}>
                <strong>{it.item_name}</strong>
                <span>{it.wins_b}W/{it.wins_a}L{it.draws > 0 ? `/${it.draws}D` : ""}</span>
                <span>g={it.g_eval.toFixed(2)}</span>
                <span>×{it.multiplier.toFixed(2)}</span>
                {it.provenance_cap ? (
                  <span style={{ color: "var(--ttd-delta-warn)" }}>{it.provenance_cap}</span>
                ) : null}
              </div>
            ))}
          </div>
        )}

        {appraisalPhase === "fresh" &&
          appraisalResult !== null &&
          appraisalResult.valid &&
          ([...(appraisalResult.player_items ?? []), ...(appraisalResult.npc_items ?? [])].some((it) => it.used_proxy)) && (
            <div data-testid="barter-appraisal-proxy-note" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
              {uiText(
                lang,
                "Proxy heuristic used for one or more items where mirror duels were skipped.",
                "Một số vật phẩm dùng ước lượng thay thế khi bỏ qua mô phỏng.",
                "部分物品跳过镜像演武，已采用代理估值。",
              )}
            </div>
          )}

        {!fairness.cargoOk && fairness.hasEval && (
          <div data-testid="barter-cargo-full-notice" style={{ display: "flex", alignItems: "center", gap: 8, fontSize: "var(--ttd-text-small)", color: "var(--ttd-delta-neg)", fontWeight: 700 }}>
            <span>
              {uiText(lang, `Cargo full after barter — free ${fairness.cargoOverWt} wt first.`, `Hành lý đầy sau khi đổi — hãy dọn trống ${fairness.cargoOverWt} wt trước.`, `交易后负重超限——请先腾出 ${fairness.cargoOverWt} 负重。`)}
            </span>
            <button type="button" className="ttd-tooltip-link" data-testid="btn-barter-cargo-open-inventory" style={{ fontSize: "var(--ttd-text-small)", fontWeight: 700, padding: 0 }} onClick={() => navigateToWindow("inventory")}>
              {uiText(lang, "Open Inventory ›", "Mở Túi Đồ ›", "打开背包 ›")}
            </button>
          </div>
        )}

        {fullCommitGuard !== null && (
          <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-delta-warn)", fontWeight: 600 }} data-testid="barter-commit-guard">
            {fullCommitGuard}
          </div>
        )}

        {/* Cancel-first Confirmation OR Action Row */}
        {confirmArmed ? (
          <BarterConfirmPanel
            giveNames={giveItems.map((it) => it.name)}
            takeNames={takeItems.map((it) => it.name)}
            receivingManual={receivingManual}
            bootDirection={effectiveBootDir}
            bootAmountLt={effectiveBootDir === "player" ? clampedPlayerBoot : clampedNpcBoot}
            offerTotalLt={fairness.offerTotal}
            askTotalLt={fairness.askTotal}
            warnings={appraisalResult?.warnings ?? []}
            busy={disabledAll}
            lang={lang}
            onCancel={() => setConfirmArmed(false)}
            onConfirm={() => {
              setConfirmArmed(false);
              onCommitBarter();
            }}
          />
        ) : (
          <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap", paddingTop: 2 }}>
            <button type="button" className="ttd-wood-btn" disabled={takeSum <= 0 || data.player_items.length === 0} style={{ minHeight: 34 }} onClick={onAutoBalance}>
              {uiText(lang, "Auto-Balance", "Tự cân giá", "自动配平")}
            </button>
            <button type="button" className="ttd-wood-btn" disabled={resetDisabled} style={{ minHeight: 34 }} onClick={onResetOffer}>
              {uiText(lang, "Reset Tray", "Đặt lại khay", "重置托盘")}
            </button>
            <span {...proposeTip} style={{ display: "inline-flex" }}>
              <button
                type="button"
                className="ttd-wood-btn"
                disabled={proposeDisabled}
                data-testid="btn-barter-propose-appraise"
                style={{ minHeight: 34 }}
                onClick={onProposeAppraise}
              >
                {appraisalPhase === "appraising"
                  ? uiText(lang, "Appraising…", "Đang thẩm định…", "估价中…")
                  : uiText(lang, "Propose & Appraise Barter", "Đề Xuất & Thẩm Định", "提议并估价")}
              </button>
            </span>
            <span {...commitTip} style={{ display: "inline-flex", marginLeft: "auto" }}>
              <button
                type="button"
                className="ttd-btn-gold"
                disabled={commitDisabled}
                data-testid="btn-barter-commit"
                style={{ minHeight: 36, padding: "6px 18px", fontSize: "var(--ttd-text-body)" }}
                onClick={() => setConfirmArmed(true)}
              >
                {uiText(lang, "Commit Barter", "Chốt Trao Đổi", "确认交换")}
              </button>
            </span>
          </div>
        )}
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
