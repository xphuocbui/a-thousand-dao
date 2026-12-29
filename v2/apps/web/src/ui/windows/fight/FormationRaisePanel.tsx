/** Raise Diagram Level button with what the next level changes: strength, slots and links, laying fuel, and cost. */

import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { formatLt } from "../../components/panel_styles.js";
import { trFight } from "./fight_l10n.js";
import { describeNodeRule } from "./formation_board_helpers.js";
import type { DiagramVisualCatalogEntry } from "./formation_figures.js";
import type { FormationRaisePreview } from "./formation_progression.js";

export interface FormationRaisePanelProps {
  readonly preview: FormationRaisePreview | null;
  readonly entry: DiagramVisualCatalogEntry | null;
  readonly locale: SupportedUiLocale;
  readonly disabled: boolean;
  readonly onRaise: () => void;
}

export function FormationRaisePanel({ preview, entry, locale, disabled, onRaise }: FormationRaisePanelProps) {
  const level = preview?.level ?? null;
  const maxed = preview?.state === "maxed";
  const ready = preview?.state === "raise";
  const levelText =
    level === null
      ? trFight(locale, "Level unknown", "Chưa rõ cấp", "等级未知")
      : level.min === level.max
        ? trFight(locale, `Level ${level.min} of ${level.maxLevel}`, `Cấp ${level.min}/${level.maxLevel}`, `等级 ${level.min}/${level.maxLevel}`)
        : trFight(locale, `Level ${level.min}–${level.max} of ${level.maxLevel}`, `Cấp ${level.min}–${level.max}/${level.maxLevel}`, `等级 ${level.min}–${level.max}/${level.maxLevel}`);

  return (
    <div
      style={{ display: "flex", flexDirection: "column", gap: 5, padding: "7px 12px", borderTop: "1px solid var(--ttd-tile-edge)", width: "100%", boxSizing: "border-box", fontSize: "var(--ttd-text-compact)", fontVariantNumeric: "tabular-nums" }}
      data-testid="formation-raise-panel"
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 10 }}>
        <strong style={{ color: "var(--ttd-brass)" }} data-testid="formation-level">{levelText}</strong>
        <button type="button" className="ttd-btn ttd-btn-compact" disabled={disabled || maxed} data-testid="btn-raise-diagram" onClick={onRaise}>
          {maxed
            ? trFight(locale, "Highest level reached", "Đã đạt cấp cao nhất", "已达最高等级")
            : ready
              ? trFight(locale, `Raise to level ${preview.nextLevel} · ${formatLt(preview.costLt, locale)}`, `Nâng lên cấp ${preview.nextLevel} · ${formatLt(preview.costLt, locale)}`, `提升至 ${preview.nextLevel} 级 · ${formatLt(preview.costLt, locale)}`)
              : trFight(locale, "Raise Diagram Level", "Nâng Cấp Trận Đồ", "提升阵图等级")}
        </button>
      </div>
      {ready && (
        <div style={{ display: "flex", flexWrap: "wrap", gap: "2px 16px", color: "var(--ttd-bone-muted)" }} data-testid="formation-raise-preview">
          <span>
            {trFight(locale, "Strength", "Uy lực", "威能")} ×{preview.strengthNow.toFixed(2)} → <strong style={{ color: "var(--ttd-jade)" }}>×{preview.strengthNext.toFixed(2)}</strong>
          </span>
          <span>
            {trFight(locale, "Open slots", "Ô đã mở", "已开阵眼")} {preview.openNow} → <strong style={{ color: preview.openNext > preview.openNow ? "var(--ttd-jade)" : "var(--ttd-bone)" }}>{preview.openNext}</strong>
          </span>
          {preview.newLinks > 0 && (
            <span style={{ color: "var(--ttd-jade)" }}>
              {trFight(locale, `+${preview.newLinks} ${preview.newLinks === 1 ? "link" : "links"}`, `+${preview.newLinks} liên kết`, `+${preview.newLinks} 条连线`)}
            </span>
          )}
          {preview.fuelNext !== null && (
            <span>
              {trFight(locale, "Fuel", "Linh thạch khi bố trận", "布阵耗石")} {formatLt(preview.fuelNow, locale)} → <strong style={{ color: "var(--ttd-amber-wood)" }}>{formatLt(preview.fuelNext, locale)}</strong>
            </span>
          )}
          {preview.newSlots.map((idx) => (
            <span key={idx} style={{ color: "var(--ttd-bone)" }} data-testid={`formation-raise-new-slot-${idx}`}>
              {trFight(locale, `Opens slot ${idx + 1}`, `Mở ô ${idx + 1}`, `解锁阵眼 ${idx + 1}`)}: {describeNodeRule(entry?.nodes[idx], preview.strengthNext, locale)}
            </span>
          ))}
        </div>
      )}
    </div>
  );
}
