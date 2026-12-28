/**
 * R6 Forge Outcome / Attempt Result Overlay (`refining/`).
 *
 * Mirrors v1 `refining_window.gd:3969-4188`: dedicated modal card displaying outcome kind
 * (`crit` w/ `KhiVanCritSeal`, `safe_fail` w/ `SafeFailureSeal`, `cracked_billet` w/
 * `CrackedBilletSeal`, `natal_attuned`, `success`), rolled stats, Khí Đạo level-up banner,
 * burned fuel & commission fee, XP gained, and `[Back to Workbench]`, `[Forge Again]`
 * (hidden on `natal_attuned`), and `[Return]` buttons with Escape dismiss.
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
import type { RefiningOutcomePayload } from "./refining_preview_logic.js";

export interface RefiningOutcomeModalProps {
  readonly payload: RefiningOutcomePayload;
  readonly lang: UiLang;
  readonly onClose: () => void;
  readonly onForgeAgain?: () => void;
  readonly onReturn?: () => void;
}

/** Dedicated R6 Forge Outcome overlay modal matching v1 `R6ResultCard`. */
export function RefiningOutcomeModal({
  payload,
  lang,
  onClose,
  onForgeAgain,
  onReturn,
}: RefiningOutcomeModalProps) {
  const backBtnRef = useRef<HTMLButtonElement | null>(null);
  const isCrit = payload.outcome === "crit";
  const isSafeFail = payload.outcome === "safe_fail";
  const isCracked = payload.outcome === "cracked_billet";
  const isNatal = payload.outcome === "natal_attuned";

  useEffect(() => {
    backBtnRef.current?.focus();
    const onKeyDown = (ev: KeyboardEvent): void => {
      if (ev.key === "Escape") {
        ev.preventDefault();
        onClose();
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [onClose]);

  const heading = isCrit
    ? uiText(lang, "Masterwork Critical Forge!", "Tuyệt Phẩm Khí Vận!", "气运绝品成器！")
    : isSafeFail
      ? uiText(lang, "Safe Failure — Billet Preserved", "Thất Bại An Toàn — Bảo Toàn Phôi", "稳妥失手——坯体完好")
      : isCracked
        ? uiText(lang, "Cracked Billet — Forge Failed", "Nứt Phôi — Luyện Chế Thất Bại", "坯体开裂——炼制失败")
        : isNatal
          ? uiText(lang, "Natal Bond Attuned", "Bản Mệnh Tế Luyện Thành Công", "本命祭炼完成")
          : uiText(lang, "Forge Succeeded", "Khai Lò Thành Công", "开炉成器");

  const borderColor = isCrit
    ? "var(--ttd-brass-bright)"
    : isSafeFail
      ? "var(--ttd-jade)"
      : isCracked
        ? "var(--ttd-delta-neg)"
        : "var(--ttd-brass-line)";

  const headingColor = isCrit
    ? "var(--ttd-ink-gilt)"
    : isCracked
      ? "var(--ttd-delta-neg)"
      : "var(--ttd-delta-pos)";

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label={heading}
      data-testid="refining-r6-overlay"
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
      onClick={onClose}
    >
      <div
        data-testid="refining-r6-card"
        style={{
          width: "min(600px, 100%)",
          backgroundColor: "var(--ttd-parchment-card)",
          border: `3px solid ${borderColor}`,
          borderRadius: 4,
          padding: 16,
          boxShadow: "0 12px 36px var(--ttd-shadow)",
          color: "var(--ttd-ink-dark)",
          display: "flex",
          flexDirection: "column",
          gap: 10,
        }}
        onClick={(ev) => ev.stopPropagation()}
      >
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
          <strong
            data-testid="refining-r6-heading"
            style={{
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-large)",
              color: headingColor,
            }}
          >
            {heading}
          </strong>
          {isCrit && (
            <span
              data-testid="refining-khi-van-crit-seal"
              style={{
                ...PILL_BADGE_STYLE,
                borderColor: "var(--ttd-brass-bright)",
                backgroundColor: "var(--ttd-lacquer-header)",
                color: "var(--ttd-gold-tab)",
                fontWeight: 700,
              }}
            >
              {uiText(lang, "Khí Vận Crit (+1 Rank)", "Khí Vận Chí Mạng (+1 Phẩm)", "气运暴击（+1品）")}
            </span>
          )}
          {isSafeFail && (
            <span
              data-testid="refining-safe-fail-seal"
              style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-jade)", color: "var(--ttd-delta-pos)" }}
            >
              {uiText(lang, "Safe Fail", "Thất bại an toàn", "保底无损")}
            </span>
          )}
          {isCracked && (
            <span
              data-testid="refining-cracked-billet-seal"
              style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-delta-neg)", color: "var(--ttd-delta-neg)" }}
            >
              {uiText(lang, "Cracked Billet", "Nứt phôi", "坯体开裂")}
            </span>
          )}
        </div>

        <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />

        {isSafeFail && (
          <div
            data-testid="refining-safe-fail-banner"
            style={{
              padding: "8px 10px",
              borderRadius: 2,
              border: "1px solid var(--ttd-jade)",
              backgroundColor: "var(--ttd-delta-pos-bg)",
              color: "var(--ttd-delta-pos)",
              fontSize: "var(--ttd-text-compact)",
            }}
          >
            {uiText(
              lang,
              "The furnace steadied before collapse. Your structural billet stayed intact.",
              "Lò lửa ổn định kịp lúc. Phôi pháp bảo vẫn được bảo toàn.",
              "炉火及时稳住，主材坯体未受损毁。",
            )}
          </div>
        )}

        {isCracked && (
          <div
            data-testid="refining-cracked-billet-banner"
            style={{
              padding: "8px 10px",
              borderRadius: 2,
              border: "1px solid var(--ttd-delta-neg)",
              backgroundColor: "var(--ttd-parchment-recess)",
              color: "var(--ttd-delta-neg)",
              fontSize: "var(--ttd-text-compact)",
            }}
          >
            {uiText(
              lang,
              "Thermal stress cracked the billet during quenching. Fuel and part of the materials were consumed.",
              "Nhiệt độ lệch nhịp làm nứt phôi khi tôi lửa. Nhiên liệu và một phần vật liệu đã hao tổn.",
              "淬火失衡导致坯体开裂，炉费与部分主材已损耗。",
            )}
          </div>
        )}

        {payload.leveledUp && !isNatal && (
          <div
            data-testid="refining-r6-level-up"
            style={{
              padding: "6px 10px",
              borderRadius: 2,
              border: "1px solid var(--ttd-jade)",
              backgroundColor: "var(--ttd-delta-pos-bg)",
              color: "var(--ttd-delta-pos)",
              fontWeight: 700,
              fontSize: "var(--ttd-text-compact)",
            }}
          >
            {uiText(
              lang,
              `Khí Đạo Leveled Up! Lv.${payload.oldLevel} -> Lv.${payload.newLevel}`,
              `Khí Đạo Thăng Cấp! C${payload.oldLevel} -> C${payload.newLevel}`,
              `器道突破！${payload.oldLevel}级 -> ${payload.newLevel}级`,
            )}
          </div>
        )}

        <div
          style={{
            display: "flex",
            flexDirection: "column",
            gap: 6,
            padding: "8px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-base)",
            fontSize: "var(--ttd-text-compact)",
          }}
        >
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
            <strong>{payload.itemName}</strong>
            <span style={PILL_BADGE_STYLE}>{payload.tierLabel}</span>
          </div>

          {!isNatal && (
            <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 8, fontSize: "var(--ttd-text-xs)" }}>
              <div>
                <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Roll Odds", "Tỷ lệ đổ", "结算概率")}</div>
                <strong data-testid="refining-r6-odds">{formatNum(payload.oddsPct, 1)}%</strong>
              </div>
              <div>
                <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Fuel Burned", "Linh thạch tiêu", "炉费耗损")}</div>
                <strong data-testid="refining-r6-fuel">
                  <SpiritStoneAmount amount={payload.fuelBurnedLt} mode="icon_unit" size={14} />
                  {payload.commissionFeeLt > 0 ? ` (+${payload.commissionFeeLt})` : ""}
                </strong>
              </div>
              <div>
                <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Khí Đạo XP", "Kinh nghiệm", "器道经验")}</div>
                <strong data-testid="refining-r6-xp">+{payload.xpGained} XP</strong>
              </div>
            </div>
          )}

          {payload.rolledStats.length > 0 && (
            <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }} data-testid="refining-r6-rolled-stats">
              {payload.rolledStats.map((st, idx) => (
                <span key={`${st}-${idx}`} style={PILL_BADGE_STYLE}>{st}</span>
              ))}
            </div>
          )}

          {payload.message.length > 0 && (
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {payload.message}
            </div>
          )}
        </div>

        <div style={{ display: "flex", flexWrap: "wrap", justifyContent: "flex-end", gap: 8 }}>
          <button
            ref={backBtnRef}
            type="button"
            className="ttd-wood-btn"
            data-testid="btn-refining-r6-back"
            onClick={onClose}
          >
            {uiText(lang, "Back to Workbench", "Về Đài Luyện", "返回炼器台")}
          </button>
          {!isNatal && onForgeAgain !== undefined && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              data-testid="btn-refining-r6-again"
              onClick={() => {
                onClose();
                onForgeAgain();
              }}
            >
              {uiText(lang, "Forge Again", "Luyện Tiếp", "再次炼制")}
            </button>
          )}
          {onReturn !== undefined && (
            <button
              type="button"
              className="ttd-wood-btn"
              data-testid="btn-refining-r6-return"
              onClick={() => {
                onClose();
                onReturn();
              }}
            >
              {uiText(lang, "Return", "Quay Lại", "返回")}
            </button>
          )}
        </div>
      </div>
    </div>
  );
}
