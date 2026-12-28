/**
 * Full inline Breakthrough & Bottleneck panel for `CharacterOverviewTab` mirroring
 * v1 `character_window.gd:3309-3840`:
 * - Condition checklist with painted verdict icons (`badge_verdict_yes.png`/`badge_verdict_no.png`).
 * - Breakthrough pill selector, Breakthrough Talisman (`Phá Cảnh Phù`) toggle w/ held/used count.
 * - Live odds readout + `BreakthroughSoftKneeBadge` (C¹ soft-knee & uncapped `>10 pp` backlash cut).
 * - `Tĩnh Thất Pavilion` bonus/fee row, `Hộ Pháp Protector` shield row, post-fail Heart Demon risk.
 * - `LETHAL THRESHOLD` warning, `Thiêu Thọ Phá Cảnh` burn-life retry toggle, `bare_attempts / bare_cap`,
 *   and Heavenly Tribulation bottleneck warning (`realm_index >= 2`).
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`, zero raw `checkmarks`.
 */

import { useEffect, useState } from "react";
import type {
  CharacterView,
  DaoDoView,
  InventoryView,
  TalismanDetailView,
  TribulationDetailView,
} from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  dispatchWindowCommand,
  formatNum,
  formatUserCommandError,
  navigateToWindow,
  useWindowQuery,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { BreakthroughSoftKneeBadge } from "../../components/BuildPreflightStrip.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { computeBreakthroughSoftKnee } from "./build_preflight_mapper.js";
import { findStatTotal, trChar } from "./character_helpers.js";
import { computeBacklashPreviewPct } from "./character_logic.js";
import { CHAR_TILE_STYLE } from "./character_styles.js";

export interface CharacterBreakthroughPanelProps {
  readonly data: CharacterView;
  readonly layerReq: number | null;
  readonly isFull: boolean;
  readonly lang: UiLang;
  readonly locked?: boolean;
  readonly onRefetch?: () => void;
}

interface BreakthroughQuoteExt {
  readonly chance_pct?: number;
  readonly retry_chance_pct?: number;
  readonly combined_chance_pct?: number;
  readonly fail_tam_ma_gain?: number;
  readonly lethal_threshold?: number;
  readonly extras_pp?: number;
}

interface BreakthroughOptionalExt {
  readonly bare_attempts?: number;
  readonly bare_cap?: number;
  readonly bt_talisman_used?: boolean;
  readonly bt_pavilion_label?: string | null;
  readonly bt_pavilion_fee?: number | null;
  readonly bt_pavilion_backlash_mult?: number | null;
  readonly breakthrough_quote?: BreakthroughQuoteExt | null;
}

/** Renders the inline v1 Breakthrough & Bottleneck panel inside Overview -> Cultivation. */
export function CharacterBreakthroughPanel({
  data,
  layerReq,
  isFull,
  lang,
  locked = false,
  onRefetch,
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
  const daoQuery = useWindowQuery<DaoDoView & { readonly kind: "dao_do_state" }>(
    `bt_daodo:${data.person_id}`,
    { kind: "dao_do_state", person_id: data.person_id },
    queryEnabled,
  );
  const tribQuery = useWindowQuery<TribulationDetailView & { readonly kind: "tribulation_detail" }>(
    `bt_trib:${data.person_id}`,
    { kind: "tribulation_detail" },
    queryEnabled && data.realm_index >= 2,
  );

  const btPills = (pillQuery.data?.items ?? []).filter(
    (it) => it.is_bt && it.qty > 0 && !it.reserved && !it.consigned && !it.lost && !it.planted,
  );
  const effectivePillId =
    selectedPillId.length > 0 && btPills.some((p) => p.id === selectedPillId)
      ? selectedPillId
      : (btPills[0]?.id ?? "");
  const chosenPill = btPills.find((p) => p.id === effectivePillId) ?? null;
  const hasPill = chosenPill !== null;

  const heldPhaCanh = (() => {
    const fromTal = (talismanQuery.data?.talismans ?? [])
      .filter((t) => (t.use_kind === "breakthrough" || (t.template_id ?? "").includes("pha_canh")) && !t.reserved && !t.consigned)
      .reduce((acc, t) => acc + Math.max(0, t.qty > 0 ? t.qty : t.charges), 0);
    return Math.max(fromTal, tribQuery.data?.pha_canh_count ?? 0);
  })();

  const ext = data as CharacterView & BreakthroughOptionalExt;
  const talismanUsed = ext.bt_talisman_used === true;
  const effectiveUseTalisman = hasPill && heldPhaCanh > 0 && !talismanUsed && useTalisman;

  const daoTam = findStatTotal(data, "dao_tam") ?? 0;
  const qiDevPct = findStatTotal(data, "qi_deviation_pct") ?? 0;
  const btBonusPp = findStatTotal(data, "breakthrough_chance") ?? findStatTotal(data, "breakthrough_pct") ?? 0;
  const quote = ext.breakthrough_quote ?? null;
  const hasServerQuote = quote !== null && typeof quote.chance_pct === "number" && Number.isFinite(quote.chance_pct);

  // Authoritative C¹ soft-knee extras from server quote or reported breakthrough bonus stat (zero invented pill/talisman pp).
  const rawExtrasPp =
    quote !== null && typeof quote.extras_pp === "number" && Number.isFinite(quote.extras_pp)
      ? quote.extras_pp
      : Math.max(0, btBonusPp);
  const softKnee = computeBreakthroughSoftKnee(rawExtrasPp);
  const chancePct = hasServerQuote ? Math.max(0, Math.min(100, quote.chance_pct!)) : null;

  const burnLifeAvailable =
    tribQuery.data?.burn_life_available === true ||
    (daoQuery.data?.capabilities ?? []).includes(23) ||
    (findStatTotal(data, "burn_life_available") ?? 0) > 0;
  const burnAgeCost = Math.max(5, Math.round(data.lifespan_max * 0.08));
  const lifeLeftBefore = Math.max(0, Math.round(data.lifespan_max - data.age));
  const lifeLeftAfter = Math.max(0, lifeLeftBefore - burnAgeCost);
  const retryChancePct =
    quote !== null && typeof quote.retry_chance_pct === "number" && Number.isFinite(quote.retry_chance_pct)
      ? quote.retry_chance_pct
      : null;
  const combinedChancePct =
    quote !== null && typeof quote.combined_chance_pct === "number" && Number.isFinite(quote.combined_chance_pct)
      ? quote.combined_chance_pct
      : null;

  // Hộ Pháp protector detection from co-located Master / Dao Companion ties.
  const protectorTie = data.ties.find((t) => {
    const rel = t.relation.toLowerCase();
    return (t.alive ?? true) && (rel.includes("master") || rel.includes("dao_lu") || rel.includes("spouse"));
  });

  // Tĩnh Thất Pavilion check (from optional DTO or stat).
  const pavilionBonus = findStatTotal(data, "pavilion_bt_bonus") ?? 0;
  const hasPavilion = Boolean(ext.bt_pavilion_label) || pavilionBonus > 0;
  const pavilionFee = ext.bt_pavilion_fee ?? (hasPavilion ? 120 : 0);
  const pavilionAffordable = data.balance_lt >= pavilionFee;
  const pavilionBacklashCutPct =
    typeof ext.bt_pavilion_backlash_mult === "number"
      ? Math.round((1 - ext.bt_pavilion_backlash_mult) * 100)
      : 0;
  const failGainBase =
    quote !== null && typeof quote.fail_tam_ma_gain === "number" && Number.isFinite(quote.fail_tam_ma_gain)
      ? Math.round(quote.fail_tam_ma_gain)
      : null;
  const projectedFailTamMa = failGainBase !== null ? Math.round(data.tam_ma + failGainBase) : null;
  const postFailBacklashPct =
    projectedFailTamMa !== null ? computeBacklashPreviewPct(projectedFailTamMa, daoTam, qiDevPct) : null;
  const lethalThreshold =
    quote !== null && typeof quote.lethal_threshold === "number" && Number.isFinite(quote.lethal_threshold)
      ? quote.lethal_threshold
      : 90;
  const failureIsLethal = projectedFailTamMa !== null && projectedFailTamMa >= lethalThreshold;
  const bareAttempts = ext.bare_attempts ?? Math.max(0, Math.round(findStatTotal(data, "bare_bt_attempts") ?? 0));
  const bareCap = ext.bare_cap ?? 3;
  const isTribulationStep = data.realm_index >= 2;
  const conditions = [
    {
      id: "bar-full",
      met: isFull,
      label: trChar(lang, `Cultivation bar full (${formatNum(data.tu_vi, 1)} / ${layerReq !== null ? formatNum(layerReq, 1) : "—"})`, `Tu vi đầy bình (${formatNum(data.tu_vi, 1)} / ${layerReq !== null ? formatNum(layerReq, 1) : "—"})`, `修为圆满（${formatNum(data.tu_vi, 1)} / ${layerReq !== null ? formatNum(layerReq, 1) : "—"}）`),
    },
    {
      id: "heart-demon",
      met: data.tam_ma < lethalThreshold,
      label: trChar(lang, `Heart Demon below lethal cap (${formatNum(data.tam_ma, 0)} / ${lethalThreshold})`, `Tâm ma dưới ngưỡng tử vong (${formatNum(data.tam_ma, 0)} / ${lethalThreshold})`, `心魔低于致命线（${formatNum(data.tam_ma, 0)} / ${lethalThreshold}）`),
    },
    {
      id: "pill-or-bare",
      met: hasPill || bareAttempts < bareCap,
      label: hasPill
        ? trChar(lang, `Breakthrough pill ready (${chosenPill.name})`, `Đan đột phá sẵn sàng (${chosenPill.name})`, `破境丹就绪（${chosenPill.name}）`)
        : trChar(lang, `Bare attempt quota (${bareAttempts} / ${bareCap})`, `Lượt đột phá chay (${bareAttempts} / ${bareCap})`, `无丹强冲次数（${bareAttempts} / ${bareCap}）`),
    },
  ] as const;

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
      pill_item_id: hasPill ? chosenPill.id : null,
      use_talisman: effectiveUseTalisman,
      burn_life: burnLifeAvailable ? burnLife : null,
      confirm_bare: !hasPill,
    });
    setBusy(false);
    setStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) onRefetch?.();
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
          {trChar(lang, "Bare attempts", "Đột phá chay", "无丹尝试")}: <strong>{bareAttempts} / {bareCap}</strong>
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
              alt={cond.met ? "Met" : "Unmet"}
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
            value={effectivePillId}
            disabled={locked || busy}
            data-testid="select-bt-pill"
            onChange={(ev) => setSelectedPillId(ev.currentTarget.value)}
            style={{ fontSize: "var(--ttd-text-xs)", padding: "3px 5px" }}
          >
            <option value="">{trChar(lang, "None held (bare attempt)", "Không dùng (đột phá chay)", "不使用（无丹强冲）")}</option>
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
                  : !hasPill
                    ? trChar(lang, "Requires a breakthrough pill — bare attempts cannot burn a talisman.", "Cần đan đột phá — đột phá chay không dùng được phù.", "需配合破境丹使用，无丹强冲不可焚符。")
                    : trChar(lang, "Burns on a pill breakthrough attempt to add +6.0 pp extras.", "Tiêu hao cùng đan đột phá để cộng thêm +6.0 pp phụ trợ.", "配合破境丹焚毁，增加 +6.0 pp 额外加成。"),
              ),
            })}
          >
            <button
              type="button"
              className={`ttd-btn ttd-btn-compact ${effectiveUseTalisman ? "ttd-btn-active" : ""}`}
              disabled={locked || busy || talismanUsed || !hasPill || heldPhaCanh <= 0}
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
        <span style={{ display: "inline-flex", alignItems: "center", gap: 4, color: chancePct !== null ? "var(--ttd-delta-pos)" : "var(--ttd-ink-muted)", fontWeight: 700 }} data-testid="bt-live-odds">
          <img src="/assets/icons/symbols/sym_breakthrough.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
          {chancePct !== null ? (
            <>
              {trChar(lang, "This attempt:", "Lần đột phá này:", "本次突破：")}{" "}
              {formatNum(chancePct, 1)}% {trChar(lang, "success", "thành công", "成功")}
              {burnLifeAvailable && burnLife && combinedChancePct !== null && (
                <span> ({`→ ${formatNum(combinedChancePct, 1)}%`} {trChar(lang, "w/ burn-life retry", "kèm Thiêu Thọ", "含燃寿重试")})</span>
              )}
            </>
          ) : (
            trChar(
              lang,
              "Odds computed by server on attempt (quote wire unavailable).",
              "Tỷ lệ do máy chủ tính khi đột phá (chưa có dữ liệu báo giá).",
              "突破几率由服务端结算（暂未下发实时报价）。",
            )
          )}
        </span>
        <span
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 4,
            color: (postFailBacklashPct ?? 0) > 0 ? "var(--ttd-delta-neg)" : "var(--ttd-ink-muted)",
            fontWeight: 600,
          }}
          data-testid="bt-post-fail-risk"
        >
          <img src="/assets/icons/symbols/sym_heart_demon.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
          {postFailBacklashPct !== null && failGainBase !== null && projectedFailTamMa !== null
            ? trChar(
                lang,
                `Qi deviation: ${postFailBacklashPct}% after failure (Heart Demon +${failGainBase} → ${projectedFailTamMa})`,
                `Tẩu hỏa: ${postFailBacklashPct}% nếu thất bại (Tâm ma +${failGainBase} → ${projectedFailTamMa})`,
                `走火入魔：失败后 ${postFailBacklashPct}%（心魔 +${failGainBase} → ${projectedFailTamMa}）`,
              )
            : trChar(
                lang,
                `Current Heart Demon: ${formatNum(data.tam_ma, 0)} (failure penalty computed on attempt).`,
                `Tâm ma hiện tại: ${formatNum(data.tam_ma, 0)} (tổn thất thất bại tính khi đột phá).`,
                `当前心魔：${formatNum(data.tam_ma, 0)}（失败反噬由服务端结算）。`,
              )}
        </span>
      </div>

      {/* Breakthrough Extras C¹ Soft-Knee badge */}
      <BreakthroughSoftKneeBadge extras={softKnee} lang={lang} compact />

      {/* Tĩnh Thất Pavilion & Hộ Pháp Protector rows */}
      {hasPavilion && (
        <div
          data-testid="bt-pavilion-row"
          style={{ display: "flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", color: pavilionAffordable ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)" }}
        >
          <img src="/assets/icons/ui/win_abode.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
          <strong>{trChar(lang, "Tĩnh Thất Pavilion:", "Tĩnh Thất:", "静室亭阁：")}</strong>
          <span>
            {ext.bt_pavilion_label ?? "Tĩnh Thất"} · {formatNum(pavilionFee, 0)} LT
            {pavilionAffordable
              ? ` · −${pavilionBacklashCutPct}% ${trChar(lang, "Heart Demon", "Tâm ma", "心魔")}`
              : ` (${trChar(lang, "unaffordable", "không đủ linh thạch", "灵石不足")})`}
          </span>
        </div>
      )}

      {protectorTie !== undefined && (
        <div
          data-testid="bt-protector-row"
          style={{ display: "flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-pos)" }}
        >
          <img src="/assets/icons/ui/win_relationships.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
          <strong>{trChar(lang, "Hộ Pháp Protector:", "Hộ Pháp:", "护法庇护：")}</strong>
          <span>
            {protectorTie.target_name} ({trChar(lang, "−25% Tu Vi loss · −25% Heart Demon · 0% odds Δ", "−25% tổn thất Tu vi · −25% Tâm ma · 0% đổi tỷ lệ", "−25% 修为损 · −25% 心魔 · 0% 几率变化")})
          </span>
        </div>
      )}

      {failureIsLethal && (
        <div
          data-testid="bt-lethal-warning"
          role="alert"
          style={{ display: "flex", alignItems: "center", gap: 6, width: "100%", padding: "5px 7px", borderRadius: 3, border: "1.5px solid var(--ttd-delta-neg)", backgroundColor: "var(--ttd-crimson-lacquer)", color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 700 }}
        >
          <img src="/assets/icons/ui/badge_warn_brass.png" alt="" width={15} height={15} style={{ objectFit: "contain", flexShrink: 0 }} />
          <span>{trChar(lang, `LETHAL THRESHOLD: Projected failure reaches ${projectedFailTamMa} Heart Demon (>= ${lethalThreshold}) — fatal Qi deviation risk!`, `NGƯỠNG TỬ VONG: Thất bại sẽ đẩy Tâm ma lên ${projectedFailTamMa} (>= ${lethalThreshold}) — nguy cơ tẩu hỏa bỏ mạng!`, `致命阈值：突破失败将使心魔达 ${projectedFailTamMa}（>= ${lethalThreshold}），有走火陨落之危！`)}</span>
        </div>
      )}

      {burnLifeAvailable && (
        <div
          data-testid="bt-burn-life-box"
          style={{ display: "flex", flexDirection: "column", gap: 2, width: "100%", padding: "5px 7px", borderRadius: 3, border: `1px solid ${burnLife ? "var(--ttd-brass-bright)" : "var(--ttd-sepia-line)"}`, backgroundColor: "var(--ttd-lacquer-bg)", color: "var(--ttd-gold-text)", fontSize: "var(--ttd-text-xs)" }}
        >
          <label style={{ display: "flex", alignItems: "center", gap: 6, cursor: locked ? "not-allowed" : "pointer", fontWeight: 700 }}>
            <input type="checkbox" checked={burnLife} disabled={locked || busy} data-testid="checkbox-bt-burn-life" onChange={(ev) => setBurnLife(ev.currentTarget.checked)} />
            <span>{trChar(lang, `Thiêu Thọ Phá Cảnh (Burn ${burnAgeCost}y lifespan on failure for immediate retry)`, `Thiêu Thọ Phá Cảnh (Thiêu đốt ${burnAgeCost} năm thọ nguyên khi thất bại để thử lại ngay)`, `燃寿破境（失败时燃烧 ${burnAgeCost} 年寿元立即重试）`)}</span>
          </label>
          <span style={{ opacity: 0.88, paddingLeft: 20 }}>
            {retryChancePct !== null && combinedChancePct !== null
              ? trChar(lang, `Age cost: −${burnAgeCost}y · Lifespan left: ${lifeLeftBefore}y → ${lifeLeftAfter}y · Retry: ${formatNum(retryChancePct, 1)}% · Combined: ${formatNum(combinedChancePct, 1)}%`, `Tổn thọ: −${burnAgeCost} năm · Thọ còn: ${lifeLeftBefore} → ${lifeLeftAfter} năm · Thử lại: ${formatNum(retryChancePct, 1)}% · Tổng: ${formatNum(combinedChancePct, 1)}%`, `耗寿：−${burnAgeCost}年 · 余寿：${lifeLeftBefore}→${lifeLeftAfter}年 · 重试：${formatNum(retryChancePct, 1)}% · 综合：${formatNum(combinedChancePct, 1)}%`)
              : trChar(lang, `Age cost: −${burnAgeCost}y · Lifespan left: ${lifeLeftBefore}y → ${lifeLeftAfter}y`, `Tổn thọ: −${burnAgeCost} năm · Thọ còn: ${lifeLeftBefore} → ${lifeLeftAfter} năm`, `耗寿：−${burnAgeCost}年 · 余寿：${lifeLeftBefore}→${lifeLeftAfter}年`)}
          </span>
        </div>
      )}

      {isTribulationStep && (
        <div
          data-testid="bt-tribulation-warning"
          style={{ display: "flex", alignItems: "center", gap: 6, width: "100%", padding: "5px 7px", borderRadius: 3, border: "1px solid var(--ttd-delta-neg)", backgroundColor: "var(--ttd-danger-high-bg)", color: "var(--ttd-delta-neg)", fontSize: "var(--ttd-text-xs)", fontWeight: 600 }}
        >
          <img src="/assets/icons/symbols/sym_tribulation.png" alt="" width={15} height={15} style={{ objectFit: "contain", flexShrink: 0 }} />
          <span>{trChar(lang, `Heavenly Tribulation (${tribQuery.data?.strike_waves ?? 3} waves${tribQuery.data?.boss_name ? ` · ${tribQuery.data.boss_name}` : ""}): Escape arts cannot flee a Heavenly Tribulation.`, `Thiên Kiếp (${tribQuery.data?.strike_waves ?? 3} đợt${tribQuery.data?.boss_name ? ` · ${tribQuery.data.boss_name}` : ""}): Thuật độn đào không thể chạy khỏi Thiên Kiếp.`, `天劫预警（${tribQuery.data?.strike_waves ?? 3} 波${tribQuery.data?.boss_name ? ` · ${tribQuery.data.boss_name}` : ""}）：遁术无法逃离天劫。`)}</span>
        </div>
      )}

      {/* Action row */}
      <div style={{ display: "flex", alignItems: "center", gap: 6, width: "100%", paddingTop: 2 }}>
        {!isFull ? (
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
          {status.ok ? status.message : formatUserCommandError(status, lang)}
        </div>
      )}
    </div>
  );
}
