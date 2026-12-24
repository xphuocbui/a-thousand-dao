/**
 * Rosewood Map Lens & Traveler Filter popover controlling `FrontendBlock::observer_map_lens`
 * and `FrontendBlock::map_traveler_filter` via `Command::UpdateFrontend`.
 */

import type { CSSProperties } from "react";
import type { TravelerScope } from "@ttd/bridge-types";
import type { L10nStore } from "../../l10n/index.js";

export interface LensOption {
  readonly id: string;
  readonly label: string;
  readonly hint: string;
}

export const MAP_LENS_OPTIONS: readonly LensOption[] = [
  { id: "sect_realms", label: "Political / Sects", hint: "Sect territories & borders" },
  { id: "qi_density", label: "Qi Density", hint: "Spiritual qi across land" },
  { id: "population", label: "Population", hint: "Living demographic heat map" },
  { id: "tax_base", label: "Prosperity / Tax", hint: "Provincial economic output" },
];

const TRAVELER_SCOPES: readonly TravelerScope[] = ["off", "watched", "all"];

export interface MapLensPopoverProps {
  readonly open: boolean;
  readonly activeLens: string;
  readonly travelerScope: TravelerScope;
  readonly disabled: boolean;
  readonly l10n?: L10nStore;
  readonly onSelectLens: (lensId: string) => void;
  readonly onSelectTravelerScope: (scope: TravelerScope) => void;
  readonly onClose: () => void;
}

const POPOVER_STYLE: CSSProperties = {
  position: "absolute",
  bottom: 92,
  left: "50%",
  transform: "translateX(-50%)",
  width: 268,
  padding: 10,
  zIndex: 45,
};

const TITLE_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  marginBottom: 6,
  fontFamily: "var(--ttd-font-heading)",
  fontSize: "var(--ttd-text-large)",
  color: "var(--ttd-brass)",
};

const SECTION_LABEL_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-xs)",
  color: "var(--ttd-bone-muted)",
  textTransform: "uppercase",
  letterSpacing: "0.05em",
  margin: "8px 0 4px 0",
};

function label(l10n: L10nStore | undefined, key: string, fallback: string): string {
  if (l10n !== undefined) {
    const out = l10n.t(key);
    if (!out.startsWith("[MISSING:")) {
      return out;
    }
  }
  return fallback;
}

/** Popover menu for switching active campaign map lens and traveler visibility. */
export function MapLensPopover({
  open,
  activeLens,
  travelerScope,
  disabled,
  l10n,
  onSelectLens,
  onSelectTravelerScope,
  onClose,
}: MapLensPopoverProps) {
  if (!open) {
    return null;
  }

  return (
    <div
      className="ttd-panel"
      style={POPOVER_STYLE}
      role="dialog"
      aria-label="Map Lens Selector"
      data-testid="map-lens-popover"
    >
      <div style={TITLE_STYLE}>
        <span>Map Lens</span>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          onClick={onClose}
          aria-label={label(l10n, "ui.common.close", "Close")}
        >
          ×
        </button>
      </div>

      <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
        {MAP_LENS_OPTIONS.map((opt) => {
          const isActive = activeLens === opt.id;
          return (
            <button
              key={opt.id}
              type="button"
              disabled={disabled}
              data-testid={`lens-option-${opt.id}`}
              className={`ttd-btn ttd-btn-compact ${isActive ? "ttd-btn-active" : ""}`}
              style={{ textAlign: "left", padding: "5px 8px" }}
              onClick={() => onSelectLens(opt.id)}
            >
              <div style={{ fontWeight: isActive ? 700 : 500 }}>{opt.label}</div>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                {opt.hint}
              </div>
            </button>
          );
        })}
      </div>

      <div style={SECTION_LABEL_STYLE}>Traveler Markers</div>
      <div style={{ display: "flex", gap: 4 }}>
        {TRAVELER_SCOPES.map((scope) => (
          <button
            key={scope}
            type="button"
            disabled={disabled}
            data-testid={`traveler-scope-${scope}`}
            className={`ttd-btn ttd-btn-compact ${travelerScope === scope ? "ttd-btn-active" : ""}`}
            style={{ flex: 1, textTransform: "capitalize" }}
            onClick={() => onSelectTravelerScope(scope)}
          >
            {scope}
          </button>
        ))}
      </div>
    </div>
  );
}
