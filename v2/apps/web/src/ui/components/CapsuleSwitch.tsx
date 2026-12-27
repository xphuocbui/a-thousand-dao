/**
 * Song-Ming Rosewood & Antique-Brass capsule toggle switch (`IC-W20-02`).
 * Replaces unstyled native `<input type="checkbox">` controls across Settings
 * and modal overlays with a crisp `38x20` pill track + `13px` ivory knob.
 */

import type { ReactNode } from "react";

export interface CapsuleSwitchProps {
  readonly checked: boolean;
  readonly onChange: (next: boolean) => void;
  readonly label?: ReactNode;
  readonly disabled?: boolean;
  readonly testId?: string;
  readonly ariaLabel?: string;
}

/** Accessible `role="switch"` capsule toggle styled strictly via `--ttd-switch-*` tokens. */
export function CapsuleSwitch({
  checked,
  onChange,
  label,
  disabled = false,
  testId,
  ariaLabel,
}: CapsuleSwitchProps) {
  return (
    <button
      type="button"
      role="switch"
      aria-checked={checked}
      aria-label={ariaLabel}
      disabled={disabled}
      className="ttd-switch-capsule"
      data-checked={checked ? "true" : "false"}
      data-testid={testId}
      onClick={() => {
        if (!disabled) {
          onChange(!checked);
        }
      }}
    >
      <span className="ttd-switch-capsule-track" aria-hidden="true">
        <span className="ttd-switch-capsule-knob" />
      </span>
      {label !== undefined && <span>{label}</span>}
    </button>
  );
}
