/**
 * v1 `World` and `Rules & Forge` tabs for `GodModeDrawer.tsx` (`V19` GM-02, GM-04).
 *
 * Houses the `world` and `forge` op lists cleanly on parchment cards without red
 * error outlines on unselected destructive ops, plus collapsible `Story Seeds (10)`
 * inside `Rules & Forge` (keeping `Sculpt` clean and compact).
 */

import type { GodModeStateView } from "@ttd/bridge-types";
import { uiText, type UiLang } from "../components/index.js";
import type { GodOpDef } from "./god_mode_catalog.js";
import { GodModeSeedsSection } from "./god_mode_seeds_section.js";

export interface GodModeWorldForgeTabProps {
  readonly lang: UiLang;
  readonly mode: "world" | "forge";
  readonly ops: readonly GodOpDef[];
  readonly selectedOpId: string;
  readonly loading: boolean;
  readonly error: string | null;
  readonly data: GodModeStateView | null;
  readonly busyCmd: boolean;
  readonly sandboxOn: boolean;
  readonly readTargetLive: () => string;
  readonly onSelectOp: (op: GodOpDef) => void;
  readonly onRunSeed: (seedId: string) => void;
}

/** Renders `World` or `Rules & Forge` ops + collapsible Story Seeds catalog. */
export function GodModeWorldForgeTab({
  lang,
  mode,
  ops,
  selectedOpId,
  loading,
  error,
  data,
  busyCmd,
  sandboxOn,
  readTargetLive,
  onSelectOp,
  onRunSeed,
}: GodModeWorldForgeTabProps) {
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid={`god-${mode}-tab`}>
      <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
        {ops.map((item) => {
          const isSelected = selectedOpId === item.op;
          return (
            <button
              key={item.op}
              type="button"
              disabled={busyCmd}
              data-testid={`god-op-${item.op}`}
              aria-pressed={isSelected}
              onClick={() => onSelectOp(item)}
              style={{
                display: "flex",
                alignItems: "flex-start",
                gap: 7,
                padding: "6px 8px",
                borderRadius: 2,
                border: isSelected ? "2px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-sepia-line)",
                backgroundColor: isSelected ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-card)",
                color: "var(--ttd-ink-dark)",
                textAlign: "left",
                cursor: "pointer",
              }}
            >
              <img src={item.icon} alt="" width={18} height={18} style={{ flexShrink: 0, marginTop: 1 }} />
              <span style={{ flex: 1, minWidth: 0 }}>
                <strong style={{ display: "block", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>
                  {uiText(lang, item.en, item.vi, item.zh)}
                </strong>
                <span style={{ display: "block", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.3 }}>
                  {uiText(lang, item.hintEn, item.hintVi, item.hintZh)}
                </span>
              </span>
            </button>
          );
        })}
      </div>

      {mode === "forge" && (
        <GodModeSeedsSection
          lang={lang}
          loading={loading}
          error={error}
          data={data}
          busyCmd={busyCmd}
          sandboxOn={sandboxOn}
          readTargetLive={readTargetLive}
          onRunSeed={onRunSeed}
        />
      )}
    </div>
  );
}
