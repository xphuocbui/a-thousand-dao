/**
 * Cancel-first Phù Bảo `ConfirmSealModal` (`talismans/`, CRITICAL audit #7).
 *
 * Mirrors v1 `talisman_screen.gd:2904-3059`: displays treasure tier/art/element,
 * before -> after age / lifespan / spirit stones / materials / structural value table,
 * expected success/outcome (charges, `C_pb` art coefficient, `M_pb`, XP), worst-risk exhaustion warning,
 * all 7 stop triggers, and Cancel-first focus with `Escape` dismiss.
 */

import { useRef } from "react";
import {
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  SpiritStoneAmount,
  formatNum,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { RosewoodModalFrame } from "../../components/RosewoodModalFrame.js";
import { TALISMAN_SEAL_ICON } from "./talisman_helpers.js";
import type { SealConfirmPreview } from "./talisman_preview_logic.js";

export interface TalismanConfirmSealModalProps {
  readonly preview: SealConfirmPreview;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onCancel: () => void;
  readonly onConfirm: () => void;
}

/** Dedicated Cancel-first confirmation dialog before beginning `seal_phu_bao`. */
export function TalismanConfirmSealModal({
  preview,
  busy,
  lang,
  onCancel,
  onConfirm,
}: TalismanConfirmSealModalProps) {
  const cancelBtnRef = useRef<HTMLButtonElement | null>(null);

  const stoneShort = preview.stonesAfter < 0;
  const cPbText = preview.cPbMax !== undefined && preview.cPbMax > preview.cPb
    ? `${preview.cPb.toFixed(1)}–${preview.cPbMax.toFixed(1)}`
    : preview.cPb.toFixed(2);
  const outcomeRows: ReadonlyArray<{ readonly id: string; readonly label: string; readonly value: string }> = [
    { id: "odds", label: uiText(lang, "Base success chance", "Tỷ lệ thành công gốc", "基础成功率"), value: `${formatNum(preview.successPct, 1)}%` },
    ...(preview.maxCharges !== undefined
      ? [{
          id: "charges",
          label: uiText(lang, "Charges", "Số lần dùng", "可用次数"),
          value: preview.usesPerFight !== undefined
            ? uiText(lang, `${preview.maxCharges} (${preview.usesPerFight} per fight)`, `${preview.maxCharges} (${preview.usesPerFight} mỗi trận)`, `${preview.maxCharges}（每战 ${preview.usesPerFight} 次）`)
            : String(preview.maxCharges),
        }]
      : []),
    { id: "cpb", label: uiText(lang, "Art coefficient (C_pb)", "Hệ số pháp thuật (C_pb)", "法术系数（C_pb）"), value: `×${cPbText}` },
    { id: "mpb", label: uiText(lang, "Base power (M_pb)", "Uy lực gốc (M_pb)", "基础威能（M_pb）"), value: preview.mPb.toFixed(1) },
    { id: "xp", label: uiText(lang, "Phù Đạo XP (success / failure)", "Kinh nghiệm Phù Đạo (thành / bại)", "符道经验（成 / 败）"), value: `+${formatNum(preview.xpSuccess, 1)} / +${formatNum(preview.xpFail, 1)}` },
  ];

  return (
    <RosewoodModalFrame
      portal
      initialFocusRef={cancelBtnRef}
      width={660}
      locale={lang}
      title={uiText(lang, "Confirm Phù Bảo Sealing Ritual", "Xác Nhận Nghi Thức Phong Ấn Phù Bảo", "确认符宝封印仪式")}
      emblemUrl={TALISMAN_SEAL_ICON}
      badges={
        <span style={PILL_BADGE_STYLE}>T{preview.tier} · {preview.seasons} {uiText(lang, "seasons", "quý", "季")}</span>
      }
      scrimClose
      onClose={onCancel}
      closeDisabled={busy}
      testId="talisman-confirm-seal-modal"
      backdropTestId="talisman-confirm-seal-modal-backdrop"
      footer={
        <div style={{ display: "flex", justifyContent: "flex-end", gap: 10, width: "100%" }}>
          <button
            ref={cancelBtnRef}
            type="button"
            className="ttd-wood-btn"
            disabled={busy}
            data-testid="btn-talisman-confirm-seal-cancel"
            onClick={onCancel}
          >
            {uiText(lang, "Cancel (Esc)", "Hủy (Esc)", "取消 (Esc)")}
          </button>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={busy || stoneShort}
            data-testid="btn-talisman-confirm-seal-commit"
            onClick={onConfirm}
          >
            {uiText(lang, "Begin Phù Bảo Sealing", "Bắt Đầu Phong Ấn Phù Bảo", "开始封印符宝")}
          </button>
        </div>
      }
    >
      <div data-testid="talisman-confirm-seal-card" style={{ display: "flex", flexDirection: "column", gap: 10 }}>
        {/* Treasure identity */}
        <div
          style={{
            display: "flex",
            flexWrap: "wrap",
            gap: 10,
            padding: "8px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-base)",
            fontSize: "var(--ttd-text-compact)",
          }}
        >
          <span><span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Treasure Tier", "Bậc Phù Bảo", "符宝品阶")}: </span><strong>T{preview.tier}</strong></span>
          <span><span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Sealed Art", "Pháp Thuật", "封印法术")}: </span><strong>{preview.artName}</strong></span>
          <span><span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Element", "Nguyên Tố", "五行属性")}: </span><strong>{preview.elementName}</strong></span>
        </div>

        {/* Before -> After Table */}
        <div
          data-testid="talisman-seal-before-after"
          style={{
            display: "grid",
            gridTemplateColumns: "repeat(2, minmax(0, 1fr))",
            gap: 6,
            padding: "8px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-base)",
            fontSize: "var(--ttd-text-xs)",
          }}
        >
          <div>
            <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Age (Before -> After)", "Tuổi (Trước -> Sau)", "寿龄（前 -> 后）")}</div>
            <strong>{preview.ageBefore.toFixed(2)}y {"->"} {preview.ageAfter.toFixed(2)}y</strong>
          </div>
          <div>
            <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Lifespan Left After", "Thọ Nguyên Còn Lại", "剩余寿元")}</div>
            <strong>{preview.lifespanAfter.toFixed(1)}y</strong>
          </div>
          <div>
            <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Spirit Stones (Ink)", "Linh Thạch (Chu Sa)", "灵石（朱砂）")}</div>
            <strong style={{ color: stoneShort ? "var(--ttd-delta-neg)" : "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 4 }}>
              <span>{formatNum(preview.stonesBefore, 0)} {"->"} {formatNum(preview.stonesAfter, 0)} LT</span>
              <SpiritStoneAmount amount={preview.inkLt} mode="icon_unit" size={13} />
            </strong>
            {stoneShort && (
              <div data-testid="talisman-seal-stone-short" style={{ color: "var(--ttd-delta-neg)" }}>
                {uiText(lang, "Not enough Spirit Stones.", "Không đủ Linh Thạch.", "灵石不足。")}
              </div>
            )}
            {preview.inkFailRefundLt !== undefined && preview.inkFailRefundLt > 0 && (
              <div style={{ color: "var(--ttd-delta-pos)" }}>
                {uiText(lang, `Refunds ${formatNum(preview.inkFailRefundLt, 0)} LT on failure`, `Hoàn ${formatNum(preview.inkFailRefundLt, 0)} LT nếu thất bại`, `失败返还 ${formatNum(preview.inkFailRefundLt, 0)} 灵石`)}
              </div>
            )}
          </div>
          <div>
            <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Materials / Structural Value", "Nguyên Liệu / Giá Trị Cấu Trúc", "材料 / 结构估值")}</div>
            <strong>
              {preview.materialStacks > 0
                ? `${preview.materialStacks} ${uiText(lang, "stack(s)", "chồng", "叠")} · ${formatNum(preview.vStruct, 0)} / ${formatNum(preview.vReq, 0)} LT`
                : uiText(lang, `Picked automatically · ${formatNum(preview.vReq, 0)} LT needed`, `Tự động chọn · cần ${formatNum(preview.vReq, 0)} LT`, `自动选取 · 需 ${formatNum(preview.vReq, 0)} 灵石`)}
            </strong>
          </div>
        </div>

        {/* Expected outcome */}
        <div
          data-testid="talisman-seal-expected-outcome"
          style={{
            padding: "8px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-jade)",
            backgroundColor: "var(--ttd-delta-pos-bg)",
            color: "var(--ttd-delta-pos)",
            fontSize: "var(--ttd-text-xs)",
            display: "grid",
            gridTemplateColumns: "repeat(2, minmax(0, 1fr))",
            gap: "4px 14px",
          }}
        >
          {outcomeRows.map((row) => (
            <div key={row.id} data-testid={`talisman-seal-outcome-${row.id}`} style={{ display: "flex", justifyContent: "space-between", gap: 8 }}>
              <span>{row.label}</span>
              <strong style={{ whiteSpace: "nowrap" }}>{row.value}</strong>
            </div>
          ))}
          <div style={{ gridColumn: "1 / -1", color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "A root that matches the art's element raises the final chance.", "Linh căn hợp hệ pháp thuật sẽ tăng tỷ lệ cuối cùng.", "灵根与法术五行相合时，最终成功率更高。")}
          </div>
        </div>

        {/* Worst Risk Banner */}
        <div
          style={{
            padding: "8px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-delta-warn)",
            backgroundColor: "var(--ttd-parchment-recess)",
            color: "var(--ttd-amber-paper)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 600,
          }}
        >
          {uiText(
            lang,
            `Exhaustion Risk: ${preview.exhaustionPenaltyPct}% cultivation speed for ${preview.exhaustionSuccessSeasons} seasons on success (${preview.exhaustionFailSeasons} on failure).`,
            `Rủi Ro Hao Tổn: ${preview.exhaustionPenaltyPct}% tốc độ tu luyện trong ${preview.exhaustionSuccessSeasons} quý khi thành công (${preview.exhaustionFailSeasons} quý nếu thất bại).`,
            `疲惫风险：成功后修炼速度 ${preview.exhaustionPenaltyPct}% 持续 ${preview.exhaustionSuccessSeasons} 季（失败持续 ${preview.exhaustionFailSeasons} 季）。`,
          )}
        </div>

        {/* 7 Stop Triggers */}
        <div style={{ display: "flex", flexDirection: "column", gap: 3, fontSize: "var(--ttd-text-xs)" }}>
          <strong style={{ color: "var(--ttd-ink-dark)" }}>
            {uiText(lang, "Automatic Stop Triggers (7):", "Điều Kiện Tự Động Dừng (7):", "自动中断条件（7项）：")}
          </strong>
          <ol style={{ margin: 0, paddingLeft: 18, color: "var(--ttd-ink-muted)", display: "flex", flexDirection: "column", gap: 2 }}>
            {preview.stopTriggers.map((trig, idx) => (
              <li key={idx}>{trig}</li>
            ))}
          </ol>
        </div>
      </div>
    </RosewoodModalFrame>
  );
}
