/**
 * v1 `Weave` tab for `GodModeDrawer.tsx` (`V19` GM-02, Wave 25E Parity).
 *
 * Houses the 5 fate-weaving operations (`trigger_event`, `trigger_arc`, `edit_tie`,
 * `relocate_npc`, `force_duel`) with `Pick on Map` buttons, interactive `opFlag`
 * toggle (`Lethal duel`), and the collapsible `Story Seeds (10)` accordion moved
 * back into `Weave` (MAJOR #21, matching `god_mode_drawer.gd:5434-6573`).
 */

import type { QueryErrorSource } from "../components/QueryErrorNotice.js";
import type { GodModeStateView } from "@ttd/bridge-types";
import { uiText, type UiLang } from "../components/index.js";
import type { GodOpDef } from "./god_mode_catalog.js";
import { GodModeOpFlagToggle, GodModeSeedsSection } from "./god_mode_seeds_section.js";
import type { GodMapPickMode } from "./god_mode_state_store.js";

export interface GodModeWeaveTabProps {
  readonly lang: UiLang;
  readonly ops: readonly GodOpDef[];
  readonly selectedOpId: string;
  readonly opFlag: boolean;
  readonly loading: boolean;
  readonly query: QueryErrorSource;
  readonly data: GodModeStateView | null;
  readonly busyCmd: boolean;
  readonly sandboxOn: boolean;
  readonly readTargetLive: () => string;
  readonly onSelectOp: (op: GodOpDef) => void;
  readonly onChangeOpFlag: (next: boolean) => void;
  readonly onPickOnMap: (mode: GodMapPickMode, field: string) => void;
  readonly onRunSeed: (seedId: string) => void;
}

/** `Weave` tab listing the 5 fate-weaving operations + collapsible Story Seeds (10). */
export function GodModeWeaveTab({
  lang,
  ops,
  selectedOpId,
  opFlag,
  loading,
  query,
  data,
  busyCmd,
  sandboxOn,
  readTargetLive,
  onSelectOp,
  onChangeOpFlag,
  onPickOnMap,
  onRunSeed,
}: GodModeWeaveTabProps) {
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="god-weave-tab">
      <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
        {ops.map((item) => {
          const isSelected = selectedOpId === item.op;
          return (
            <div key={item.op} style={{ display: "flex", flexDirection: "column", gap: 4 }}>
              <button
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

              {isSelected && (
                <div style={{ display: "flex", flexDirection: "column", gap: 4, paddingLeft: 4 }}>
                  {item.flagLabelEn !== undefined && (
                    <GodModeOpFlagToggle lang={lang} op={item} checked={opFlag} disabled={busyCmd} onChange={onChangeOpFlag} />
                  )}
                  <div style={{ display: "flex", gap: 4, flexWrap: "wrap" }}>
                    {item.op !== "trigger_event" && (
                      <button type="button" className="ttd-wood-btn" style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} data-testid={`btn-weave-pick-target-${item.op}`} onClick={() => onPickOnMap("npc", "target")}>
                        {uiText(lang, "Pick NPC on Map", "Chọn NPC bản đồ", "地图选修士")}
                      </button>
                    )}
                    {item.op === "relocate_npc" && (
                      <button type="button" className="ttd-wood-btn" style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} data-testid="btn-weave-pick-place" onClick={() => onPickOnMap("place", "secondary")}>
                        {uiText(lang, "Pick Place on Map", "Chọn địa điểm bản đồ", "地图选地点")}
                      </button>
                    )}
                    {(item.op === "force_duel" || item.op === "edit_tie" || item.op === "trigger_arc") && (
                      <button type="button" className="ttd-wood-btn" style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} data-testid={`btn-weave-pick-secondary-${item.op}`} onClick={() => onPickOnMap("npc", "secondary")}>
                        {uiText(lang, "Pick 2nd NPC on Map", "Chọn NPC phụ bản đồ", "地图选次修士")}
                      </button>
                    )}
                  </div>
                </div>
              )}
            </div>
          );
        })}
      </div>

      {/* Story Seeds (10) housed inside Weave tab per v1 god_mode_drawer.gd:5474 */}
      <details style={{ borderRadius: 2, border: "1px solid var(--ttd-brass-line)", overflow: "hidden" }} data-testid="god-weave-seeds-accordion">
        <summary style={{ padding: "6px 8px", backgroundColor: "var(--ttd-lacquer-header)", color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-compact)", fontWeight: 700, cursor: "pointer", listStyle: "none" }}>
          {uiText(lang, "Story Seeds (10)", "Hạt Giống Cốt Truyện (10)", "剧情种子 (10)")}
        </summary>
        <GodModeSeedsSection
          lang={lang}
          loading={loading}
          query={query}
          data={data}
          busyCmd={busyCmd}
          sandboxOn={sandboxOn}
          readTargetLive={readTargetLive}
          onRunSeed={onRunSeed}
        />
      </details>
    </div>
  );
}
