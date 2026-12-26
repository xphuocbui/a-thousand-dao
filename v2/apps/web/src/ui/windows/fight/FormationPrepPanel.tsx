/**
 * Formation Board pre-fight talisman preparation panel extracted from `FormationBoard.tsx`
 * (`RC608-P1-20`, `RC608-P1-29`, mandatory pre-edit LOC split).
 */

import type { TalismanItemDto } from "@ttd/bridge-types";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { trFight } from "./fight_l10n.js";
import { buildSetFightPrepCommand, hydratePrepTalismanId } from "./formation_prep_logic.js";

export { buildSetFightPrepCommand, hydratePrepTalismanId };

export interface FormationPrepPanelProps {
  readonly locale: SupportedUiLocale;
  readonly isDisabled: boolean;
  readonly offenseTalismans: readonly TalismanItemDto[];
  readonly defenseTalismans: readonly TalismanItemDto[];
  readonly offensePrep: string;
  readonly defensePrep: string;
  readonly onChangeOffense: (id: string) => void;
  readonly onChangeDefense: (id: string) => void;
  readonly onApplyPrep: () => void;
  readonly onRunPractice?: () => void;
}

/** Pre-fight offense/defense talisman selectors + Clear/Apply & Practice Duel button. */
export function FormationPrepPanel({
  locale,
  isDisabled,
  offenseTalismans,
  defenseTalismans,
  offensePrep,
  defensePrep,
  onChangeOffense,
  onChangeDefense,
  onApplyPrep,
  onRunPractice,
}: FormationPrepPanelProps) {
  const clearing = offensePrep.length === 0 && defensePrep.length === 0;
  return (
    <>
      <label style={{ display: "flex", flexDirection: "column", gap: 4 }}>
        <span style={{ color: "var(--ttd-brass)" }}>
          {trFight(locale, "Offense Prep Talisman", "Phù Công Chuẩn Bị", "进攻备战符箓")}
        </span>
        <select
          className="ttd-input"
          value={offensePrep}
          onChange={(ev) => onChangeOffense(ev.currentTarget.value)}
          data-testid="select-prep-offense"
        >
          <option value="">
            {offenseTalismans.length === 0
              ? trFight(locale, "No offense prep talismans", "Không có phù công chuẩn bị", "无进攻备战符")
              : trFight(locale, "(none)", "(không)", "（无）")}
          </option>
          {offenseTalismans.map((t) => (
            <option key={`off-${t.item_id}`} value={t.item_id}>
              {t.name} ({Math.round(t.charges)}/{Math.round(t.max_charges)})
            </option>
          ))}
        </select>
      </label>

      <label style={{ display: "flex", flexDirection: "column", gap: 4 }}>
        <span style={{ color: "var(--ttd-brass)" }}>
          {trFight(locale, "Defense Prep Talisman", "Phù Thủ Chuẩn Bị", "防御备战符箓")}
        </span>
        <select
          className="ttd-input"
          value={defensePrep}
          onChange={(ev) => onChangeDefense(ev.currentTarget.value)}
          data-testid="select-prep-defense"
        >
          <option value="">
            {defenseTalismans.length === 0
              ? trFight(locale, "No defense prep talismans", "Không có phù thủ chuẩn bị", "无防御备战符")
              : trFight(locale, "(none)", "(không)", "（无）")}
          </option>
          {defenseTalismans.map((t) => (
            <option key={`def-${t.item_id}`} value={t.item_id}>
              {t.name} ({Math.round(t.charges)}/{Math.round(t.max_charges)})
            </option>
          ))}
        </select>
      </label>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        disabled={isDisabled}
        onClick={onApplyPrep}
        data-testid="btn-set-fight-prep"
      >
        {clearing
          ? trFight(locale, "Clear Prep Talismans", "Xóa Phù Chuẩn Bị", "清空备战符")
          : trFight(locale, "Apply Prep Talismans", "Áp Dụng Phù Chuẩn Bị", "应用备战符")}
      </button>

      {onRunPractice !== undefined && (
        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-commit"
          style={{ marginTop: "auto" }}
          disabled={isDisabled}
          onClick={onRunPractice}
          data-testid="btn-formation-test-duel"
        >
          {trFight(locale, "Test in Practice Duel", "Thử Trận Tỷ Thí", "演武实测")}
        </button>
      )}
    </>
  );
}
