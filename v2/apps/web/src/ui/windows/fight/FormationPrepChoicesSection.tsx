/**
 * Pre-fight Effect Prep Choices (`set_prep_choice_preset`) & Situational Insight
 * tag selector (`set_si_chosen_tag`) extracted from `FormationBoard.tsx`
 * (`IC-W16-M1-03`, `RC16-8B-P1-02`).
 *
 * Strictly zero raw `#hex` literals, zero `as any`, zero `three` imports.
 */

import type { Command, FormationBoardView, PrepChoiceDto } from "@ttd/bridge-types";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { trFight } from "./fight_l10n.js";
import {
  buildSetPrepChoicePresetCommand,
  buildSetSiChosenTagCommand,
} from "./formation_prep_helpers.js";

export interface FormationPrepChoicesSectionProps {
  readonly view: FormationBoardView | null;
  readonly locale: SupportedUiLocale;
  readonly disabled: boolean;
  readonly onSendCommand: (
    label: string,
    command: Extract<Command, { readonly kind: "world_misc_op" }>,
  ) => void;
}

function renderPrepControl(
  choice: PrepChoiceDto,
  disabled: boolean,
  onSend: (label: string, cmd: Extract<Command, { readonly kind: "world_misc_op" }>) => void,
  locale: SupportedUiLocale,
) {
  const mode = choice.mode.trim().toLowerCase();
  if (mode === "int_range" || mode === "slider") {
    const curVal = Number.parseInt(choice.selected_choice, 10);
    const clamped = Number.isFinite(curVal)
      ? Math.max(choice.min, Math.min(choice.max, curVal))
      : choice.min;
    return (
      <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
        <input
          type="range"
          min={choice.min}
          max={Math.max(choice.min, choice.max)}
          value={clamped}
          disabled={disabled}
          data-testid={`input-prep-choice-${choice.effect_id}`}
          onChange={(ev) =>
            onSend(
              trFight(locale, `Updated ${choice.label}: ${ev.currentTarget.value}`, `Đã đặt ${choice.label}: ${ev.currentTarget.value}`, `已设 ${choice.label}：${ev.currentTarget.value}`),
              buildSetPrepChoicePresetCommand(choice.effect_id, ev.currentTarget.value),
            )
          }
          style={{ flex: 1 }}
        />
        <span style={{ fontSize: "var(--ttd-text-xs)", minWidth: 24, textAlign: "right" }}>{clamped}</span>
      </div>
    );
  }
  if (mode === "multi") {
    const activeSet = new Set(
      choice.selected_choice
        .split(",")
        .map((s) => s.trim())
        .filter((s) => s.length > 0),
    );
    const toggleOpt = (opt: string): void => {
      const next = new Set(activeSet);
      if (next.has(opt)) {
        next.delete(opt);
      } else if (choice.max_picks <= 0 || next.size < choice.max_picks) {
        next.add(opt);
      }
      const encoded = [...next].join(",");
      onSend(
        trFight(locale, `Updated ${choice.label}`, `Đã cập nhật ${choice.label}`, `已更新 ${choice.label}`),
        buildSetPrepChoicePresetCommand(choice.effect_id, encoded),
      );
    };
    return (
      <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
        {choice.options.map((opt) => (
          <button
            key={opt}
            type="button"
            className={`ttd-btn ttd-btn-compact ${activeSet.has(opt) ? "ttd-btn-active" : ""}`}
            disabled={disabled || (!activeSet.has(opt) && choice.max_picks > 0 && activeSet.size >= choice.max_picks)}
            data-testid={`btn-prep-choice-${choice.effect_id}-${opt}`}
            onClick={() => toggleOpt(opt)}
          >
            {opt}
          </button>
        ))}
      </div>
    );
  }
  return (
    <select
      className="ttd-input"
      value={choice.selected_choice}
      disabled={disabled}
      data-testid={`select-prep-choice-${choice.effect_id}`}
      onChange={(ev) =>
        onSend(
          trFight(locale, `Updated ${choice.label}: ${ev.currentTarget.value}`, `Đã đặt ${choice.label}: ${ev.currentTarget.value}`, `已设 ${choice.label}：${ev.currentTarget.value}`),
          buildSetPrepChoicePresetCommand(choice.effect_id, ev.currentTarget.value),
        )
      }
    >
      {choice.options.map((opt) => (
        <option key={opt} value={opt}>{opt}</option>
      ))}
    </select>
  );
}

/** Displays Situational Insight tag selection and effect prep choices from `FormationBoardView`. */
export function FormationPrepChoicesSection({
  view,
  locale,
  disabled,
  onSendCommand,
}: FormationPrepChoicesSectionProps) {
  if (view === null) return null;
  const hasSi = view.si_available_tags.length > 0;
  const hasChoices = view.prep_choices.length > 0;
  if (!hasSi && !hasChoices) return null;

  return (
    <div
      style={{ display: "flex", flexDirection: "column", gap: 6, paddingTop: 6, borderTop: "1px solid var(--ttd-tile-edge)" }}
      data-testid="formation-prep-choices-section"
    >
      {hasSi && (
        <label style={{ display: "flex", flexDirection: "column", gap: 4 }}>
          <span style={{ color: "var(--ttd-brass)" }}>
            {trFight(locale, "Situational Insight Tag", "Thiên Cơ Tag", "情境洞察标签")}
          </span>
          <select
            className="ttd-input"
            value={view.si_chosen_tag ?? ""}
            disabled={disabled}
            data-testid="select-si-chosen-tag"
            onChange={(ev) =>
              onSendCommand(
                trFight(locale, `SI tag: ${ev.currentTarget.value || "none"}`, `Tag: ${ev.currentTarget.value || "trống"}`, `标签：${ev.currentTarget.value || "无"}`),
                buildSetSiChosenTagCommand(ev.currentTarget.value),
              )
            }
          >
            <option value="">{trFight(locale, "(none)", "(trống)", "（无）")}</option>
            {view.si_available_tags.map((tag) => (
              <option key={tag} value={tag}>{tag}</option>
            ))}
          </select>
        </label>
      )}
      {view.prep_choices.map((choice) => (
        <div key={choice.effect_id} style={{ display: "flex", flexDirection: "column", gap: 3 }}>
          <span style={{ color: "var(--ttd-brass)", fontSize: "var(--ttd-text-xs)" }}>
            {choice.label}
          </span>
          {renderPrepControl(choice, disabled, onSendCommand, locale)}
        </div>
      ))}
    </div>
  );
}
