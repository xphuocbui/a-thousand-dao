/**
 * Cancel-first Phù Bảo `ConfirmSealModal` (`talismans/`, CRITICAL audit #7).
 *
 * Mirrors v1 `talisman_screen.gd:2904-3059`: displays treasure tier/art/element,
 * before -> after age / lifespan / spirit stones / materials / structural value table,
 * expected success/outcome (`C_pb`, `M_pb`, XP), worst-risk exhaustion warning,
 * all 7 stop triggers, and Cancel-first focus with `Escape` dismiss.
 */

import { useEffect, useRef } from "react";
import {
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  SpiritStoneAmount,
  formatNum,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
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

  useEffect(() => {
    cancelBtnRef.current?.focus();
    const onKeyDown = (ev: KeyboardEvent): void => {
      if (ev.key === "Escape") {
        ev.preventDefault();
        onCancel();
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [onCancel]);

  const stoneShort = preview.stonesAfter < 0;

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label={uiText(lang, "Confirm Phù Bảo Sealing", "Xác Nhận Phong Ấn Phù Bảo", "确认封印符宝")}
      data-testid="talisman-confirm-seal-modal"
      style={{
        position: "fixed",
        inset: 0,
        zIndex: 78,
        backgroundColor: "var(--ttd-backdrop)",
        display: "flex",
        alignItems: "center",
        justifyContent: "center",
        padding: 16,
      }}
      onClick={onCancel}
    >
      <div
        data-testid="talisman-confirm-seal-card"
        style={{
          width: "min(660px, 100%)",
          maxHeight: "90vh",
          overflowY: "auto",
          backgroundColor: "var(--ttd-parchment-card)",
          border: "3px solid var(--ttd-ink-gilt)",
          borderRadius: 6,
          padding: 16,
          boxShadow: "0 14px 40px var(--ttd-shadow)",
          color: "var(--ttd-ink-dark)",
          display: "flex",
          flexDirection: "column",
          gap: 10,
        }}
        onClick={(ev) => ev.stopPropagation()}
      >
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 8 }}>
            <img src={TALISMAN_SEAL_ICON} alt="" aria-hidden="true" width={20} height={20} decoding="sync" />
            <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)" }}>
              {uiText(lang, "Confirm Phù Bảo Sealing Ritual", "Xác Nhận Nghi Thức Phong Ấn Phù Bảo", "确认符宝封印仪式")}
            </strong>
          </span>
          <span style={PILL_BADGE_STYLE}>T{preview.tier} · {preview.seasons} {uiText(lang, "seasons", "quý", "季")}</span>
        </div>
        <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />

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
              <span>{preview.stonesBefore} {"->"} {preview.stonesAfter} LT</span>
              <SpiritStoneAmount amount={preview.inkLt} mode="icon_unit" size={13} />
            </strong>
          </div>
          <div>
            <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Materials / Structural Value", "Nguyên Liệu / Giá Trị Cấu Trúc", "材料 / 结构估值")}</div>
            <strong>
              {preview.materialStacks} {uiText(lang, "stack(s)", "chồng", "叠")} · {preview.vStruct} / {preview.vReq} LT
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
            fontWeight: 600,
          }}
        >
          {uiText(
            lang,
            `Expected Success: ~${formatNum(preview.successPct, 1)}% · Charges: ${preview.cPb.toFixed(2)} · Power M_pb: ${preview.mPb.toFixed(1)} · XP: +${preview.xpSuccess} / +${preview.xpFail}`,
            `Tỷ Lệ Dự Kiến: ~${formatNum(preview.successPct, 1)}% · Số Lần: ${preview.cPb.toFixed(2)} · Uy Lực: ${preview.mPb.toFixed(1)} · XP: +${preview.xpSuccess} / +${preview.xpFail}`,
            `预估成功率：~${formatNum(preview.successPct, 1)}% · 威能次数：${preview.cPb.toFixed(2)} · 威能系数：${preview.mPb.toFixed(1)} · 经验：+${preview.xpSuccess} / +${preview.xpFail}`,
          )}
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

        {/* Cancel-first Footer */}
        <div style={{ display: "flex", justifyContent: "flex-end", gap: 10, paddingTop: 4 }}>
          <button
            ref={cancelBtnRef}
            type="button"
            className="ttd-wood-btn"
            data-testid="btn-talisman-confirm-seal-cancel"
            onClick={onCancel}
          >
            {uiText(lang, "Cancel (Esc)", "Hủy (Esc)", "取消 (Esc)")}
          </button>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={busy}
            data-testid="btn-talisman-confirm-seal-commit"
            onClick={onConfirm}
          >
            {uiText(lang, "Begin Phù Bảo Sealing", "Bắt Đầu Phong Ấn Phù Bảo", "开始封印符宝")}
          </button>
        </div>
      </div>
    </div>
  );
}
