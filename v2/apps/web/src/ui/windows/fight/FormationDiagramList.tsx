/**
 * Left column of the Formation Board: the 50 formation diagrams with an IME-safe search and a "Known" filter.
 * Escape unwinds one step at a time: the focused search blurs first, then a set filter clears.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { DiagramSummaryDto } from "@ttd/bridge-types";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { InlineSymbol } from "../../components/InlineSymbol.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { trFight } from "./fight_l10n.js";
import { COL_STYLE, HEAD_STYLE, filterDiagrams } from "./formation_board_helpers.js";
import { bindFormationEscStep } from "./formation_esc.js";
import type { DiagramVisualCatalogEntry } from "./formation_figures.js";

export interface FormationDiagramListProps {
  readonly diagrams: readonly DiagramSummaryDto[];
  readonly catalog: ReadonlyMap<string, DiagramVisualCatalogEntry>;
  readonly activeDiagramId: string | null;
  readonly locale: SupportedUiLocale;
  readonly disabled: boolean;
  readonly onSelect: (diagram: DiagramSummaryDto) => void;
}

export function FormationDiagramList({ diagrams, catalog, activeDiagramId, locale, disabled, onSelect }: FormationDiagramListProps) {
  const [query, setQuery] = useState("");
  const [knownOnly, setKnownOnly] = useState(false);
  const shown = useMemo(() => filterDiagrams(diagrams, catalog, query, knownOnly), [catalog, diagrams, knownOnly, query]);
  const filtering = query.trim().length > 0 || knownOnly;
  const clearFilter = (): void => { setQuery(""); setKnownOnly(false); };
  const escRef = useRef<() => boolean>(() => false);
  escRef.current = () => {
    if (!filtering) return false;
    clearFilter();
    return true;
  };
  useEffect(() => bindFormationEscStep(() => escRef.current()), []);

  return (
    <section style={COL_STYLE}>
      <div style={HEAD_STYLE}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", color: "var(--ttd-brass)" }}>
          {trFight(locale, "Diagrams", "Trận Đồ", "阵图")}{" "}
          <span data-testid="formation-diagram-count">({filtering ? `${shown.length}/${diagrams.length}` : diagrams.length})</span>
        </strong>
        <button
          type="button"
          className={`ttd-btn ttd-btn-compact ${knownOnly ? "ttd-btn-active" : ""}`}
          aria-pressed={knownOnly}
          onClick={() => setKnownOnly((prev) => !prev)}
          data-testid="btn-diagram-known-only"
        >
          {trFight(locale, "Known", "Đã biết", "已习得")}
        </button>
      </div>
      <div style={{ padding: "6px 6px 0" }}>
        <UncontrolledTextInput
          className="ttd-input"
          type="search"
          syncValue={query}
          onRawInput={setQuery}
          placeholder={trFight(locale, "Search name, idea or G2...", "Tìm tên, ý tưởng hoặc G2...", "搜索名称、阵意或 G2...")}
          ariaLabel={trFight(locale, "Search formation diagrams", "Tìm trận đồ", "搜索阵图")}
          data-testid="input-diagram-search"
        />
      </div>
      <div style={{ flex: 1, overflowY: "auto", padding: 6, display: "flex", flexDirection: "column", gap: 4 }} data-testid="formation-diagram-list">
        {shown.map((diag) => {
          const lockedTip = createTooltipTriggerProps<HTMLButtonElement>({
            entityKey: `ui:formation:diag:${diag.id}`,
            inlineFallback: !diag.unlocked
              ? buildInlineTooltip(`ui:formation:diag:${diag.id}`, diag.name, trFight(locale, "Diagram not unlocked yet", "Chưa mở khóa trận đồ", "尚未解锁此阵图"))
              : undefined,
            disabled: diag.unlocked,
          });
          return (
            <button
              key={diag.id}
              type="button"
              className={`ttd-btn ttd-btn-compact ${activeDiagramId === diag.id ? "ttd-btn-active" : ""}`}
              disabled={disabled || !diag.unlocked}
              style={{ textAlign: "left", display: "flex", justifyContent: "space-between", alignItems: "center", padding: "5px 8px", whiteSpace: "normal" }}
              onClick={() => onSelect(diag)}
              data-testid={`btn-diagram-${diag.id}`}
              {...lockedTip}
            >
              <span style={{ display: "inline-flex", alignItems: "center", minWidth: 0, flex: "1 1 auto", overflow: "hidden" }}>
                <InlineSymbol id={diag.unlocked ? "bullet_seal" : "lock"} size={14} gapRight={4} />
                <span title={diag.name} style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap", minWidth: 0 }}>{diag.name}</span>
              </span>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", marginLeft: 6, whiteSpace: "nowrap", flexShrink: 0 }}>
                G{diag.grade} · {trFight(locale, `${diag.slot_count} slots`, `${diag.slot_count} ô`, `${diag.slot_count} 阵眼`)}
              </span>
            </button>
          );
        })}
        {shown.length === 0 && diagrams.length > 0 && (
          <div style={{ padding: 8, display: "flex", flexDirection: "column", gap: 6, color: "var(--ttd-bone-muted)" }} data-testid="formation-diagram-empty">
            {trFight(locale, "No diagram matches this filter.", "Không có trận đồ nào khớp.", "没有符合条件的阵图。")}
            <button type="button" className="ttd-btn ttd-btn-compact" onClick={clearFilter} data-testid="btn-diagram-clear-filter">
              {trFight(locale, "Show all", "Hiện tất cả", "显示全部")}
            </button>
          </div>
        )}
      </div>
    </section>
  );
}
