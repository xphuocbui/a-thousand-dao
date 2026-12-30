/**
 * Full inline Breakthrough & Bottleneck panel for `CharacterOverviewTab` mirroring
 * v1 `character_window.gd:3309-3840`:
 * - Condition checklist with painted verdict icons (`badge_verdict_yes.png`/`badge_verdict_no.png`).
 * - Breakthrough pill selector, Breakthrough Talisman (`Phá Cảnh Phù`) toggle w/ held/used count.
 * - Odds, soft-knee extras, failure penalties, death risk, burn-life cost, pavilion and protector, all
 *   read from the server `breakthrough_quote` (`T-024`): this panel computes no breakthrough figure.
 * - `Tĩnh Thất Pavilion` bonus/fee row, `Hộ Pháp Protector` shield row, post-fail Heart Demon risk.
 * - `LETHAL THRESHOLD` warning, `Thiêu Thọ Phá Cảnh` burn-life retry toggle, `bare_attempts / bare_cap`,
 *   and Heavenly Tribulation bottleneck warning (`realm_index >= 2`).
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`, zero raw `checkmarks`.
 */

import { useEffect, useState } from "react";
import type {
  CharacterView,
  InventoryView,
  TalismanDetailView,
  TribulationDetailView,
} from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  dispatchWindowCommand,
  formatLt,
  formatNum,
  formatUserCommandError,
  navigateToWindow,
  useWindowQuery,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { BreakthroughSoftKneeBadge } from "../../components/BuildPreflightStrip.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { filterBreakthroughPills } from "../tribulation/tribulation_logic.js";
import {
  formatBreakthroughCondition,
  formatBreakthroughOutcome,
  formatBurnLifeLine,
  formatQuoteFailLine,
  formatLastRadianceLine,
  formatQuoteLethalLine,
  formatQuoteOddsLine,
  multToCutPct,
  quoteSoftKnee,
  readBreakthroughQuote,
} from "./breakthrough_quote.js";
import { trChar } from "./character_helpers.js";
import { CHAR_TILE_STYLE } from "./character_styles.js";

export interface CharacterBreakthroughPanelProps {
  readonly data: CharacterView;
  readonly layerReq: number | null;
  readonly isFull: boolean;
  readonly lang: UiLang;
  readonly locked?: boolean;
}

/** Renders the inline v1 Breakthrough & Bottleneck panel inside Overview -> Cultivation. */
export function CharacterBreakthroughPanel({
  data,
  layerReq,
  isFull,
  lang,
  locked = false,
}: CharacterBreakthroughPanelProps) {
  const [selectedPillId, setSelectedPillId] = useState<string>("");
  const [useTalisman, setUseTalisman] = useState(false);
  const [burnLife, setBurnLife] = useState(false);
  const [armed, setArmed] = useState(false);
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);

  useEffect(() => {
    setSelectedPillId("");
    setUseTalisman(false);
    setBurnLife(false);
    setArmed(false);
    setStatus(null);
  }, [data.person_id]);

  const queryEnabled = data.is_player;
  const pillQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    `bt_pills:${data.person_id}`,
    { kind: "inventory", filter: null, category: "pill", offset: 0, limit: 100 },
    queryEnabled,
  );
  const talismanQuery = useWindowQuery<TalismanDetailView & { readonly kind: "talisman_detail" }>(
    `bt_talisman:${data.person_id}`,
    { kind: "talisman_detail" },
    queryEnabled,
  );
  const tribQuery = useWindowQuery<TribulationDetailView & { readonly kind: "tribulation_detail" }>(
    `bt_trib:${data.person_id}`,
    { kind: "tribulation_detail" },
    queryEnabled && data.realm_index >= 2,
  );

  const quote = data.breakthrough_quote ?? null;
  const btPills = filterBreakthroughPills(
    (pillQuery.data?.items ?? []).filter((it) => it.is_bt && !it.planted),
    data.realm_index + 1,
  );
  const chosenPill = btPills.find((p) => p.id === selectedPillId) ?? null;
  // Left on automatic, the simulation burns the pill it quoted. With the realm condition unmet it burns none.
  const usesPill = quote?.is_pill === true;
  const burnedPill = !usesPill ? null : (chosenPill ?? btPills.find((p) => p.id === quote.pill_id) ?? null);

  const heldPhaCanh = (() => {
    const fromTal = (talismanQuery.data?.talismans ?? [])
      .filter((t) => (t.use_kind === "breakthrough" || (t.template_id ?? "").includes("pha_canh")) && !t.reserved && !t.consigned)
      .reduce((acc, t) => acc + Math.max(0, t.qty > 0 ? t.qty : t.charges), 0);
    return Math.max(fromTal, tribQuery.data?.pha_canh_count ?? 0);
  })();

  const talismanUsed = data.bt_talisman_used === true;
  const effectiveUseTalisman = usesPill && heldPhaCanh > 0 && !talismanUsed && useTalisman;
  const view = quote === null ? null : readBreakthroughQuote(quote, { useTalisman: effectiveUseTalisman, burnLife });
  const yearsLeft = data.lifespan_max - data.age;
  const talismanGain = formatNum(quote?.talisman_effective_pp ?? 0, 1, lang);
  const ready = quote?.at_bottleneck ?? isFull;
  const bareAttempts = data.bare_attempts ?? 0;
  const bareCap = data.bare_cap ?? null;
  const bareTally = bareCap === null ? `${bareAttempts}` : `${bareAttempts} / ${bareCap}`;
  const isTribulationStep = data.realm_index >= 2;
  const tribWaves = tribQuery.data?.strike_waves ?? 0;
  const tribFacts = tribWaves > 0
    ? ` (${[trChar(lang, `${tribWaves} waves`, `${tribWaves} đợt`, `${tribWaves} 波`), tribQuery.data?.boss_name ?? ""].filter((t) => t.length > 0).join(" · ")})`
    : "";
  // `layerReq` is the ordinary level cost; the bottleneck bar can be smaller, so a full bar never shows it as unmet.
  const reqText = layerReq === null ? "—" : formatNum(layerReq, 1, lang);
  const tuViTally = ready && layerReq !== null && data.tu_vi < layerReq ? formatNum(data.tu_vi, 1, lang) : `${formatNum(data.tu_vi, 1, lang)} / ${reqText}`;
  const conditions: { readonly id: string; readonly met: boolean; readonly label: string }[] = [
    {
      id: "bar-full",
      met: ready,
      label: trChar(lang, `Cultivation bar full (${tuViTally})`, `Tu vi đầy bình (${tuViTally})`, `修为圆满（${tuViTally}）`),
    },
  ];
  if (quote !== null) {
    if (quote.condition_kind.length > 0) {
      conditions.push({ id: "realm", met: quote.condition_met, label: formatBreakthroughCondition(quote, lang) });
    }
    const demonTally = `${formatNum(data.tam_ma, 0, lang)} / ${formatNum(quote.lethal_threshold, 0, lang)}`;
    conditions.push({
      id: "heart-demon",
      met: data.tam_ma < quote.lethal_threshold,
      label: trChar(lang, `Heart Demon below lethal limit (${demonTally})`, `Tâm ma dưới ngưỡng tử vong (${demonTally})`, `心魔低于致命线（${demonTally}）`),
    });
    conditions.push({
      id: "pill-or-bare",
      met: usesPill || bareCap === null || bareAttempts < bareCap,
      label: usesPill
        ? trChar(lang, `Breakthrough pill ready${burnedPill === null ? "" : ` (${burnedPill.name})`}`, `Đan đột phá sẵn sàng${burnedPill === null ? "" : ` (${burnedPill.name})`}`, `破境丹就绪${burnedPill === null ? "" : `（${burnedPill.name}）`}`)
        : trChar(lang, `Bare attempts used (${bareTally}); no pill is burned`, `Đã đột phá chay (${bareTally}); không tốn đan`, `无丹强冲次数（${bareTally}），不耗丹药`),
    });
  }

  const handleConfirm = async (): Promise<void> => {
    if (busy || locked || !data.is_player) return;
    if (isTribulationStep) {
      navigateToWindow("tribulation");
      return;
    }
    setArmed(false);
    setBusy(true);
    setStatus(null);
    const res = await dispatchWindowCommand({
      kind: "attempt_breakthrough",
      pill_item_id: usesPill ? (chosenPill?.id ?? null) : null,
      use_talisman: effectiveUseTalisman,
      burn_life: quote?.burn_life_available === true ? burnLife : null,
      confirm_bare: !usesPill,
    });
    setBusy(false);
    setStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
  };

  return (
    <div
      data-testid="overview-bottleneck-panel"
      style={{
        ...CHAR_TILE_STYLE,
        flexDirection: "column",
        gap: 6,
        padding: "7px 9px",
        marginTop: 4,
        borderColor: "var(--ttd-brass-bright)",
      }}
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, width: "100%" }}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 700, fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
          <img src="/assets/icons/symbols/sym_bottleneck.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
          {trChar(lang, "Bottleneck · Great Perfection", "Bình Cảnh · Viên Mãn", "大圆满瓶颈")}
        </span>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }} data-testid="bt-bare-attempts">
          {trChar(lang, "Bare attempts", "Đột phá chay", "无丹尝试")}: <strong>{bareTally}</strong>
        </span>
      </div>

      {/* Condition checklist with painted verdict icons */}
      <div style={{ display: "flex", flexDirection: "column", gap: 3, width: "100%" }} data-testid="bt-condition-checklist">
        {conditions.map((cond) => (
          <div
            key={cond.id}
            data-testid={`bt-cond-${cond.id}`}
            data-met={cond.met ? "true" : "false"}
            style={{ display: "flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)" }}
          >
            <img
              src={cond.met ? "/assets/icons/ui/badge_verdict_yes.png" : "/assets/icons/ui/badge_verdict_no.png"}
              alt={cond.met ? trChar(lang, "Met", "Đạt", "已满足") : trChar(lang, "Unmet", "Chưa đạt", "未满足")}
              width={13}
              height={13}
              style={{ objectFit: "contain", flexShrink: 0 }}
            />
            <span style={{ color: cond.met ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)", fontWeight: 600 }}>
              {cond.label}
            </span>
          </div>
        ))}
      </div>

      {/* Pill selector & Breakthrough Talisman row */}
      <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) minmax(0, 1fr)", gap: 6, width: "100%" }}>
        <label style={{ display: "flex", flexDirection: "column", gap: 2, fontSize: "var(--ttd-text-xs)" }}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontWeight: 700 }}>
            <img src="/assets/icons/symbols/sym_pill.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
            {trChar(lang, "Breakthrough Pill", "Đan Đột Phá", "破境丹药")}
          </span>
          <select
            className="ttd-input"
            value={chosenPill?.id ?? ""}
            disabled={locked || busy || btPills.length === 0 || (quote !== null && !usesPill)}
            data-testid="select-bt-pill"
            onChange={(ev) => setSelectedPillId(ev.currentTarget.value)}
            style={{ fontSize: "var(--ttd-text-xs)", padding: "3px 5px" }}
          >
            <option value="">
              {btPills.length > 0 && quote !== null && !usesPill
                ? trChar(lang, "Condition unmet (bare attempt, no pill burned)", "Chưa đạt điều kiện (đột phá chay, không tốn đan)", "条件未满足（无丹强冲，不耗丹药）")
                : btPills.length > 0
                ? trChar(lang, "Best pill (automatic)", "Đan tốt nhất (tự chọn)", "最佳丹药（自动）")
                : trChar(lang, "None held (bare attempt)", "Không có (đột phá chay)", "暂无（无丹强冲）")}
            </option>
            {btPills.map((p) => (
              <option key={p.id} value={p.id}>
                {p.name} (G{p.grade} · ×{Math.max(1, Math.round(p.qty))})
              </option>
            ))}
          </select>
        </label>

        <div style={{ display: "flex", flexDirection: "column", gap: 2, fontSize: "var(--ttd-text-xs)" }}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontWeight: 700 }}>
            <img src="/assets/icons/symbols/sym_talisman.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
            {trChar(lang, "Phá Cảnh Talisman", "Phá Cảnh Phù", "破境符")} ({talismanUsed ? trChar(lang, "used", "đã dùng", "已用") : `${heldPhaCanh} ${trChar(lang, "held", "có", "持有")}`})
          </span>
          <span
            style={{ display: "inline-flex" }}
            {...createTooltipTriggerProps<HTMLSpanElement>({
              entityKey: "ui:char:bt:talisman",
              inlineFallback: buildInlineTooltip(
                "ui:char:bt:talisman",
                trChar(lang, "Breakthrough Talisman (Phá Cảnh Phù)", "Phá Cảnh Phù", "破境符"),
                talismanUsed
                  ? trChar(lang, "Already consumed on this realm step.", "Đã tiêu hao ở bước cảnh giới này.", "本境界步骤已消耗过破境符。")
                  : !usesPill
                    ? trChar(lang, "Works only alongside a breakthrough pill; a bare attempt burns no talisman.", "Chỉ dùng kèm đan đột phá; đột phá chay không đốt phù.", "须配合破境丹使用，无丹强冲不可焚符。")
                    : trChar(lang, `Burned with the pill: +${talismanGain} points of success chance.`, `Đốt kèm đan: tỷ lệ thành công +${talismanGain} điểm.`, `与丹药同焚：成功率 +${talismanGain} 个百分点。`),
              ),
            })}
          >
            <button
              type="button"
              className={`ttd-btn ttd-btn-compact ${effectiveUseTalisman ? "ttd-btn-active" : ""}`}
              disabled={locked || busy || talismanUsed || !usesPill || heldPhaCanh <= 0}
              data-testid="bt-talisman-toggle"
              onClick={() => setUseTalisman((prev) => !prev)}
              style={{ width: "100%", fontSize: "var(--ttd-text-xs)" }}
            >
              {talismanUsed
                ? trChar(lang, "Locked (Used this step)", "Đã dùng bước này", "本阶已用")
                : effectiveUseTalisman
                  ? trChar(lang, "Talisman Armed (ON)", "Đã bật Phù (BẬT)", "已启用破境符（开）")
                  : trChar(lang, "Use Breakthrough Talisman (OFF)", "Dùng Phá Cảnh Phù (TẮT)", "使用破境符（关）")}
            </button>
          </span>
        </div>
      </div>

      {/* Live odds + Post-fail Heart Demon risk */}
      <div style={{ display: "flex", flexWrap: "wrap", gap: "4px 12px", width: "100%", fontSize: "var(--ttd-text-compact)", fontVariantNumeric: "tabular-nums" }}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 4, color: view !== null ? "var(--ttd-delta-pos)" : "var(--ttd-ink-muted)", fontWeight: 700 }} data-testid="bt-live-odds">
          <img src="/assets/icons/symbols/sym_breakthrough.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
          {view !== null
            ? formatQuoteOddsLine(view, lang)
            : trChar(lang, "No mortal realm lies above this one.", "Trên cảnh giới này không còn phàm cảnh nào.", "此境之上，再无凡境。")}
        </span>
        {view !== null && !effectiveUseTalisman && usesPill && heldPhaCanh > 0 && !talismanUsed && (
          <span style={{ color: "var(--ttd-ink-gilt)", fontWeight: 600 }} data-testid="bt-talisman-preview">
            {trChar(lang, `With talisman: +${talismanGain} pp`, `Dùng phù: +${talismanGain} điểm %`, `用符：+${talismanGain} 个百分点`)}
          </span>
        )}
        {view !== null && (
          <span
            style={{ display: "inline-flex", alignItems: "center", gap: 4, color: view.backlashPct > 0 ? "var(--ttd-delta-neg)" : "var(--ttd-ink-muted)", fontWeight: 600 }}
            data-testid="bt-post-fail-risk"
          >
            <img src="/assets/icons/symbols/sym_heart_demon.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
            {formatQuoteFailLine(view, lang)}
          </span>
        )}
      </div>
      {quote !== null && quote.cap22_active && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontWeight: 600 }} data-testid="bt-last-radiance">
          {formatLastRadianceLine(quote, lang)}
        </div>
      )}
      {burnedPill !== null && burnedPill.id !== quote?.pill_id && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }} data-testid="bt-quote-other-pill">
          {trChar(lang, "These odds are for your best pill; the chosen one may differ.", "Tỷ lệ này tính cho đan tốt nhất; đan đã chọn có thể khác.", "此几率按最佳丹药计算，所选丹药或有出入。")}
        </div>
      )}

      {/* Breakthrough Extras C¹ Soft-Knee badge */}
      {quote !== null && usesPill && <BreakthroughSoftKneeBadge extras={quoteSoftKnee(quote)} lang={lang} compact />}

      {/* Tĩnh Thất Pavilion & Hộ Pháp Protector rows */}
      {quote !== null && typeof quote.pavilion_fee_lt === "number" && (
        <div
          data-testid="bt-pavilion-row"
          style={{ display: "flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", color: quote.pavilion_affordable ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)" }}
        >
          <img src="/assets/icons/ui/win_abode.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
          <strong>{trChar(lang, "Quiet Room (Tĩnh Thất):", "Tĩnh Thất:", "静室：")}</strong>
          <span>
            {quote.pavilion_label ?? "Tĩnh Thất"} · {formatLt(quote.pavilion_fee_lt, lang)}
            {quote.pavilion_affordable
              ? ` · −${multToCutPct(quote.pavilion_backlash_mult)}% ${trChar(lang, "Heart Demon on failure", "Tâm ma khi thất bại", "失败心魔")}`
              : ` (${trChar(lang, "cannot afford: no bonus", "không đủ linh thạch: không có trợ lực", "灵石不足，无加成")})`}
          </span>
        </div>
      )}

      {quote !== null && typeof quote.protector_name === "string" && (
        <div
          data-testid="bt-protector-row"
          style={{ display: "flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-pos)" }}
        >
          <img src="/assets/icons/ui/win_relationships.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
          <strong>{trChar(lang, "Protector (Hộ Pháp):", "Hộ Pháp:", "护法：")}</strong>
          <span>
            {quote.protector_name} ({trChar(
              lang,
              `on failure −${multToCutPct(quote.protector_tu_vi_loss_mult)}% Tu Vi loss, −${multToCutPct(quote.protector_tam_ma_gain_mult)}% Heart Demon`,
              `khi thất bại −${multToCutPct(quote.protector_tu_vi_loss_mult)}% tổn thất tu vi, −${multToCutPct(quote.protector_tam_ma_gain_mult)}% tâm ma`,
              `失败时修为损失 −${multToCutPct(quote.protector_tu_vi_loss_mult)}%，心魔 −${multToCutPct(quote.protector_tam_ma_gain_mult)}%`,
            )})
          </span>
        </div>
      )}

      {view !== null && view.lethal && (
        <div
          data-testid="bt-lethal-warning"
          role="alert"
          style={{ display: "flex", alignItems: "center", gap: 6, width: "100%", padding: "5px 7px", borderRadius: 3, border: "1.5px solid var(--ttd-delta-neg)", backgroundColor: "var(--ttd-crimson-lacquer)", color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 700 }}
        >
          <img src="/assets/icons/ui/badge_warn_brass.png" alt="" width={15} height={15} style={{ objectFit: "contain", flexShrink: 0 }} />
          <span>{formatQuoteLethalLine(view, lang)}</span>
        </div>
      )}

      {quote !== null && view !== null && quote.burn_life_available && (
        <div
          data-testid="bt-burn-life-box"
          style={{ display: "flex", flexDirection: "column", gap: 2, width: "100%", padding: "5px 7px", borderRadius: 3, border: `1px solid ${burnLife ? "var(--ttd-brass-bright)" : "var(--ttd-sepia-line)"}`, backgroundColor: "var(--ttd-lacquer-bg)", color: "var(--ttd-gold-text)", fontSize: "var(--ttd-text-xs)" }}
        >
          <label style={{ display: "flex", alignItems: "center", gap: 6, cursor: locked ? "not-allowed" : "pointer", fontWeight: 700 }}>
            <input type="checkbox" checked={burnLife} disabled={locked || busy} data-testid="checkbox-bt-burn-life" onChange={(ev) => setBurnLife(ev.currentTarget.checked)} />
            <span>{trChar(lang, "Thiêu Thọ Phá Cảnh: on failure, burn lifespan and try again at once", "Thiêu Thọ Phá Cảnh: khi thất bại, thiêu đốt thọ nguyên để thử lại ngay", "燃寿破境：失败时燃烧寿元，立即重试")}</span>
          </label>
          <span style={{ opacity: 0.88, paddingLeft: 20 }}>{formatBurnLifeLine(quote, view, yearsLeft, lang)}</span>
        </div>
      )}

      {isTribulationStep && (
        <div
          data-testid="bt-tribulation-warning"
          style={{ display: "flex", alignItems: "center", gap: 6, width: "100%", padding: "5px 7px", borderRadius: 3, border: "1px solid var(--ttd-delta-neg)", backgroundColor: "var(--ttd-danger-high-bg)", color: "var(--ttd-delta-neg)", fontSize: "var(--ttd-text-xs)", fontWeight: 600 }}
        >
          <img src="/assets/icons/symbols/sym_tribulation.png" alt="" width={15} height={15} style={{ objectFit: "contain", flexShrink: 0 }} />
          <span>{trChar(lang, `Heavenly Tribulation${tribFacts}: escape arts cannot flee it, and losing any wave is death.`, `Thiên Kiếp${tribFacts}: thuật độn không thoát được, thua bất kỳ đợt nào là bỏ mạng.`, `天劫${tribFacts}：遁术无从逃脱，任一波落败即陨落。`)}</span>
        </div>
      )}

      {/* Action row */}
      <div style={{ display: "flex", alignItems: "center", gap: 6, width: "100%", paddingTop: 2 }}>
        {!ready ? (
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
            {trChar(lang, "Fill the cultivation bar to attempt breakthrough.", "Hãy tu luyện đầy thanh tu vi để đột phá.", "请蓄满修为后再行突破。")}
          </span>
        ) : armed && !isTribulationStep ? (
          <>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={locked || busy}
              data-testid="btn-overview-breakthrough"
              onClick={() => void handleConfirm()}
            >
              {busy ? "..." : trChar(lang, "Confirm Breakthrough?", "Xác nhận đột phá?", "确认突破？")}
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              onClick={() => setArmed(false)}
            >
              {trChar(lang, "Cancel", "Hủy", "取消")}
            </button>
          </>
        ) : (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={locked || busy}
            data-testid="btn-overview-breakthrough"
            onClick={() => {
              if (isTribulationStep) {
                navigateToWindow("tribulation");
                return;
              }
              setArmed(true);
            }}
          >
            {busy
              ? "..."
              : isTribulationStep
                ? trChar(lang, "Prepare Tribulation ›", "Chuẩn bị Độ Kiếp ›", "准备天劫 ›")
                : trChar(lang, "Attempt Breakthrough", "Đột Phá", "尝试突破")}
          </button>
        )}
      </div>

      {status !== null && (
        <div style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={status.ok ? "status" : "alert"} data-testid="overview-breakthrough-status">
          {status.ok ? formatBreakthroughOutcome(status.message, lang) : formatUserCommandError(status, lang)}
        </div>
      )}
    </div>
  );
}
