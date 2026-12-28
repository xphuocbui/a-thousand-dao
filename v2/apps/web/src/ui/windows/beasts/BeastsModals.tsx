/**
 * V1-faithful companion modals (`beasts_window.gd:3271-3365`, `companion_material_picker.gd`):
 * 1. `NatalDecisionModal`: compares `Peaceful Unbind` vs `Sever & Release` (or `Bind Natal`).
 * 2. `CompanionAdvanceModal`: multi-item contribution modal for `advance_beast` / `evolve_swarm`
 *    with per-item checkbox + qty stepper, credit gauge, fuel banner, odds breakdown, `p_sovereign`,
 *    and ineligible reasons.
 */

import { useEffect, type CSSProperties } from "react";
import type { ItemCardDto } from "@ttd/bridge-types";
import { formatLt, uiText, type UiLang } from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { computeAdvanceModalPreview } from "./beasts_logic.js";

export type NatalModalSpec = {
  readonly kind: "bind_natal" | "natal_unbind_release";
  readonly beastId: string;
  readonly beastName: string;
  readonly focusLow?: boolean;
};

export interface NatalDecisionModalProps {
  readonly spec: NatalModalSpec;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onCancel: () => void;
  readonly onBind: (beastId: string) => void;
  readonly onPeacefulUnbind: (beastId: string) => void;
  readonly onSeverRelease: (beastId: string) => void;
}

const BACKDROP_STYLE: CSSProperties = {
  position: "fixed", inset: 0, zIndex: "var(--ttd-z-companion-picker)",
  backgroundColor: "var(--ttd-kit-inset-dark)", display: "flex",
  alignItems: "center", justifyContent: "center", padding: 16,
};

const MODAL_CARD_STYLE: CSSProperties = {
  width: "min(560px, 100%)", maxHeight: "90vh", overflowY: "auto",
  display: "flex", flexDirection: "column", gap: 10, padding: "14px 16px",
  borderRadius: 3, border: "2px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-parchment-card)", color: "var(--ttd-ink-dark)",
};

const COMPARE_BOX_STYLE: CSSProperties = {
  display: "flex", flexDirection: "column", gap: 4, padding: "8px 10px",
  borderRadius: 2, border: "1px solid var(--ttd-parchment-border)",
  backgroundColor: "var(--ttd-parchment-base)", fontSize: "var(--ttd-text-xs)",
};

/** V1-faithful Natal Decision comparison modal (`Peaceful Unbind` vs `Sever & Release`). */
export function NatalDecisionModal({
  spec, lang, busy, onCancel, onBind, onPeacefulUnbind, onSeverRelease,
}: NatalDecisionModalProps) {
  useEffect(() => {
    const onKey = (ev: KeyboardEvent): void => {
      if (ev.key === "Escape") onCancel();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onCancel]);

  const isBind = spec.kind === "bind_natal";
  return (
    <div style={BACKDROP_STYLE} role="dialog" aria-modal="true" data-testid="natal-decision-modal" onClick={onCancel}>
      <div style={MODAL_CARD_STYLE} onClick={(ev) => ev.stopPropagation()}>
        <h3 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", color: "var(--ttd-ink-dark)" }}>
          {isBind
            ? uiText(lang, `Bind Natal Spirit Beast · ${spec.beastName}`, `Lập Bản Mệnh · ${spec.beastName}`, `缔结本命 · ${spec.beastName}`)
            : uiText(lang, `Natal Beast Release · ${spec.beastName}`, `Giải / Phóng Sinh Bản Mệnh · ${spec.beastName}`, `本命灵兽解契 · ${spec.beastName}`)}
        </h3>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />

        {isBind ? (
          <div style={COMPARE_BOX_STYLE}>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
              {uiText(lang, "Spends 1 season · Lifelong 1-slot Blood-Soul Contract", "Tốn 1 mùa · Khế ước Huyết Hồn duy nhất", "消耗 1 季 · 终身唯一血魂契约")}
            </strong>
            <span>{uiText(lang, "Links your life-force with this companion for combat scaling and loyalty floor 50.", "Liên kết sinh mệnh với linh thú để cộng hưởng chiến lực, sàn trung thành 50.", "与灵兽性命相连，获得战力共鸣且忠诚下限为 50。")}</span>
          </div>
        ) : (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 8 }}>
            <div style={{ ...COMPARE_BOX_STYLE, borderColor: "var(--ttd-jade)" }} data-testid="natal-compare-peaceful">
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-jade)" }}>
                {uiText(lang, "Peaceful Unbind", "Giải Bản Mệnh Ôn Hòa", "和平解契")}
              </strong>
              <span>{uiText(lang, "Time: 1 season", "Thời gian: 1 mùa", "耗时：1 季")}</span>
              <span>{uiText(lang, "Heart Demon: +5 Tâm Ma", "Tâm Ma: +5", "心魔：+5")}</span>
              <span>{uiText(lang, "Cultivation loss: 0%", "Mất Tu Vi: 0%", "修为损失：0%")}</span>
              <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Gently dissolves the bond while keeping the beast in your roster.", "Nhẹ nhàng giải trừ khế ước, vẫn giữ lại linh thú.", "温和解除契约，灵兽仍保留在名录中。")}</span>
            </div>
            <div style={{ ...COMPARE_BOX_STYLE, borderColor: "var(--ttd-cinnabar)" }} data-testid="natal-compare-sever">
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-cinnabar)" }}>
                {uiText(lang, "Sever & Release", "Đoạn Tuyệt & Phóng Sinh", "强断并放生")}
              </strong>
              <span>{uiText(lang, "Time: 0 seasons", "Thời gian: 0 mùa", "耗时：0 季")}</span>
              <span>{uiText(lang, "Heart Demon: +15 Tâm Ma", "Tâm Ma: +15", "心魔：+15")}</span>
              <span>{uiText(lang, "Cultivation loss: -10% bar", "Mất Tu Vi: -10%", "修为损失：-10%")}</span>
              <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Violently severs the contract and releases the beast forever.", "Cưỡng ép chặt đứt khế ước và phóng sinh vĩnh viễn.", "强行斩断契约并将灵兽永久放生。")}</span>
            </div>
          </div>
        )}

        <div style={{ display: "flex", justifyContent: "flex-end", gap: 8, flexWrap: "wrap", paddingTop: 4 }}>
          <button type="button" className="ttd-btn" disabled={busy} autoFocus data-testid="btn-natal-modal-cancel" onClick={onCancel}>
            {uiText(lang, "Cancel", "Hủy", "取消")}
          </button>
          {isBind ? (
            <button type="button" className="ttd-btn ttd-btn-commit" disabled={busy || spec.focusLow} data-testid="btn-natal-modal-bind" onClick={() => onBind(spec.beastId)}>
              {uiText(lang, "Bind Natal Beast", "Lập Bản Mệnh", "缔结本命")}
            </button>
          ) : (
            <>
              <button type="button" className="ttd-btn ttd-btn-commit" disabled={busy || spec.focusLow} data-testid="btn-natal-modal-peaceful" onClick={() => onPeacefulUnbind(spec.beastId)}>
                {uiText(lang, "Peaceful Unbind", "Giải Ôn Hòa", "和平解契")}
              </button>
              <button type="button" className="ttd-btn ttd-btn-commit" disabled={busy} data-testid="btn-natal-modal-sever" onClick={() => onSeverRelease(spec.beastId)}>
                {uiText(lang, "Sever & Release", "Đoạn Tuyệt & Thả", "强断并放生")}
              </button>
            </>
          )}
        </div>
      </div>
    </div>
  );
}

export interface CompanionAdvanceModalProps {
  readonly kind: "beast" | "colony";
  readonly targetName: string;
  readonly materials: readonly ItemCardDto[];
  readonly selectedCounts: Readonly<Record<string, number>>;
  readonly targetReqLt?: number;
  readonly fuelLt?: number;
  readonly dtoSovereignPct?: number | null;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onAdjust: (itemId: string, maxQty: number, nextCount: number) => void;
  readonly onClose: () => void;
  readonly onConfirm: () => void;
}

/** Multi-item contribution modal for `advance_beast` / `evolve_swarm` with odds & ineligible reasons. */
export function CompanionAdvanceModal({
  kind, targetName, materials, selectedCounts, targetReqLt = 80, fuelLt = 20,
  dtoSovereignPct = null, lang, busy, onAdjust, onClose, onConfirm,
}: CompanionAdvanceModalProps) {
  useEffect(() => {
    const onKey = (ev: KeyboardEvent): void => {
      if (ev.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onClose]);

  const preview = computeAdvanceModalPreview(kind, selectedCounts, materials, targetReqLt, fuelLt, dtoSovereignPct);
  const progressPct = Math.min(100, (preview.creditLt / preview.reqLt) * 100);
  const canCommit = !busy && preview.totalQty > 0 && preview.creditLt >= preview.reqLt;

  return (
    <div style={BACKDROP_STYLE} role="dialog" aria-modal="true" data-testid="companion-advance-modal" onClick={onClose}>
      <div style={{ ...MODAL_CARD_STYLE, width: "min(640px, 100%)" }} onClick={(ev) => ev.stopPropagation()}>
        <h3 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", color: "var(--ttd-ink-dark)" }}>
          {kind === "beast"
            ? uiText(lang, `Advance Realm · ${targetName}`, `Tiến Giai · ${targetName}`, `灵兽进阶 · ${targetName}`)
            : uiText(lang, `Devouring Evolution · ${targetName}`, `Thôn Phệ Tiến Hóa · ${targetName}`, `吞噬进化 · ${targetName}`)}
        </h3>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />

        <div style={{ ...COMPARE_BOX_STYLE, flexDirection: "row", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap" }}>
          <strong style={{ color: "var(--ttd-ink-gilt)" }}>
            {uiText(lang, `Spends 1 season · Fuel: ${formatLt(preview.fuelLt)}`, `Tốn 1 mùa · Nhiên liệu: ${formatLt(preview.fuelLt)}`, `消耗 1 季 · 燃料：${formatLt(preview.fuelLt)}`)}
          </strong>
          <span data-testid="advance-modal-odds" style={{ fontWeight: 700, color: preview.oddsPct > 0 ? "var(--ttd-jade)" : "var(--ttd-ink-muted)" }}>
            {uiText(lang, `Success Odds: ${preview.oddsPct}%`, `Tỷ lệ thành công: ${preview.oddsPct}%`, `成功率：${preview.oddsPct}%`)}
            {preview.pSovereignPct > 0 && ` · ${uiText(lang, `Sovereign: ${preview.pSovereignPct}%`, `Trùng Vương: ${preview.pSovereignPct}%`, `虫王：${preview.pSovereignPct}%`)}`}
          </span>
        </div>

        <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
          <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            <span>{uiText(lang, "Material Credit Gauge", "Giá trị nguyên liệu đóng góp", "投入材料估值进度")}</span>
            <span>{formatLt(preview.creditLt)} / {formatLt(preview.reqLt)}</span>
          </div>
          <div className="ttd-kit-bar-trough" style={{ height: 10 }}>
            <div style={{ width: `${progressPct}%`, height: "100%", backgroundColor: progressPct >= 100 ? "var(--ttd-meter-good)" : "var(--ttd-brass-bright)" }} />
          </div>
        </div>

        <div style={{ ...COMPARE_BOX_STYLE, maxHeight: 210, overflowY: "auto", gap: 6 }}>
          {materials.length === 0 ? (
            <span style={{ color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
              {uiText(lang, "No eligible materials or herbs in satchel.", "Chưa có nguyên liệu hoặc linh thảo phù hợp.", "行囊中暂无可用材料。")}
            </span>
          ) : (
            materials.map((mat) => {
              const maxQty = Math.max(1, Math.floor(mat.qty));
              const picked = selectedCounts[mat.id] ?? 0;
              return (
                <div key={mat.id} style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, padding: "4px 6px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: picked > 0 ? "var(--ttd-row-paper-sel)" : "var(--ttd-row-paper)" }}>
                  <label style={{ display: "inline-flex", alignItems: "center", gap: 6, flex: 1, minWidth: 0, cursor: "pointer" }}>
                    <input type="checkbox" checked={picked > 0} disabled={busy} onChange={(ev) => onAdjust(mat.id, maxQty, ev.currentTarget.checked ? Math.max(1, picked) : 0)} />
                    <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap", fontWeight: picked > 0 ? 700 : 400 }}>
                      {mat.name} (R{mat.rarity} · {formatLt(mat.value_lt)})
                    </span>
                  </label>
                  <div style={{ display: "inline-flex", alignItems: "center", gap: 4, flexShrink: 0 }}>
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || picked <= 0} onClick={() => onAdjust(mat.id, maxQty, picked - 1)}>-</button>
                    <span style={{ minWidth: 34, textAlign: "center", fontVariantNumeric: "tabular-nums" }}>{picked}/{maxQty}</span>
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || picked >= maxQty} onClick={() => onAdjust(mat.id, maxQty, picked + 1)}>+</button>
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || picked >= maxQty} onClick={() => onAdjust(mat.id, maxQty, maxQty)}>{uiText(lang, "Max", "Tối đa", "全部")}</button>
                  </div>
                </div>
              );
            })
          )}
        </div>

        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 8 }}>
          <div style={COMPARE_BOX_STYLE} data-testid="advance-modal-breakdown">
            <strong style={{ color: "var(--ttd-ink-gilt)" }}>{uiText(lang, "Odds Breakdown", "Chi tiết tỷ lệ", "概率构成")}</strong>
            {preview.steps.map((s) => (
              <div key={s.label} style={{ display: "flex", justifyContent: "space-between" }}>
                <span style={{ color: "var(--ttd-ink-muted)" }}>{s.label}</span>
                <strong>{s.value}</strong>
              </div>
            ))}
          </div>
          <div style={COMPARE_BOX_STYLE} data-testid="advance-modal-reasons">
            <strong style={{ color: preview.ineligibleReasons.length > 0 ? "var(--ttd-cinnabar)" : "var(--ttd-jade)" }}>
              {preview.ineligibleReasons.length > 0
                ? uiText(lang, "Requirements & Notes", "Lưu ý điều kiện", "条件提示")
                : uiText(lang, "Ready to Attempt", "Đủ điều kiện", "可开始突破")}
            </strong>
            {preview.ineligibleReasons.length > 0 ? (
              preview.ineligibleReasons.map((r) => <span key={r} style={{ color: "var(--ttd-cinnabar)" }}>· {r}</span>)
            ) : (
              <span style={{ color: "var(--ttd-jade)" }}>{uiText(lang, "All material checks satisfied.", "Đã đạt điều kiện nguyên liệu.", "材料估值已达标。")}</span>
            )}
          </div>
        </div>

        <div style={{ display: "flex", justifyContent: "flex-end", gap: 8 }}>
          <button type="button" className="ttd-btn" disabled={busy} data-testid="btn-advance-modal-cancel" onClick={onClose}>
            {uiText(lang, "Cancel", "Hủy", "取消")}
          </button>
          <button type="button" className="ttd-btn ttd-btn-commit" disabled={!canCommit} data-testid="btn-advance-modal-confirm" onClick={onConfirm}>
            {kind === "beast"
              ? uiText(lang, "Commit Advancement", "Xác nhận tiến giai", "确认进阶")
              : uiText(lang, "Commit Evolution", "Xác nhận tiến hóa", "确认进化")}
          </button>
        </div>
      </div>
    </div>
  );
}
