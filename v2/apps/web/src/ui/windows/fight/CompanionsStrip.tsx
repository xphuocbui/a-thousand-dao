/**
 * Combat Bay `CompanionsStrip` matching v1 `src/ui/fight/fight_screen.gd:11420-11520`.
 *
 * Renders up to 4 painted companion tiles with count badge, cooldown readout,
 * `+N` overflow chip with Rosewood tooltip, and click-to-filter Fight Log integration.
 */

import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { useActiveWindowTooltipRootKey } from "../../components/WindowTooltipPortal.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../components/use_tooltip_trigger.js";
import { trFight } from "./fight_l10n.js";

export interface FightCompanionTile {
  readonly id: string;
  readonly name: string;
  readonly kind: string;
  readonly count: number;
  readonly intervalSec: number;
  readonly iconUrl?: string;
}

export interface CompanionsStripProps {
  readonly side: "A" | "B";
  readonly companions: readonly FightCompanionTile[];
  readonly activeFilterArtId?: string | null;
  readonly lang: SupportedUiLocale;
  readonly onToggleArtFilter?: ((side: "A" | "B", artId: string, label: string) => void) | undefined;
}

const DEFAULT_COMP_ICON = "/assets/icons/symbols/sym_beast.png";

/** Compact bottom-bay companion strip (max 4 visible tiles + overflow chip + click-to-filter). */
export function CompanionsStrip({
  side,
  companions,
  activeFilterArtId = null,
  lang,
  onToggleArtFilter,
}: CompanionsStripProps) {
  const activeTipKey = useActiveWindowTooltipRootKey();
  if (companions.length === 0) return null;
  const visible = companions.slice(0, 4);
  const overflow = companions.slice(4);
  const alignRight = side === "B";

  const overflowTip = createTooltipTriggerProps<HTMLSpanElement>(
    {
      entityKey: `ui:fight:comp-overflow:${side}`,
      inlineFallback: buildInlineTooltip(
        `ui:fight:comp-overflow:${side}`,
        trFight(lang, `+${overflow.length} More Companions`, `+${overflow.length} Linh Thú Khác`, `另 +${overflow.length} 灵宠`),
        overflow.map((c) => (c.count > 1 ? `${c.name} ×${c.count}` : c.name)).join("\n"),
      ),
      placement: "top-left",
    },
    activeTipKey,
  );

  return (
    <div
      data-testid={`companions-strip-${side.toLowerCase()}`}
      style={{
        display: "flex",
        alignItems: "center",
        flexWrap: "wrap",
        justifyContent: alignRight ? "flex-end" : "flex-start",
        gap: 4,
        padding: "3px 6px",
        borderRadius: 3,
        border: "1px solid var(--ttd-fight-plate-border)",
        backgroundColor: "var(--ttd-fight-plate-bg)",
      }}
    >
      <span
        style={{
          fontSize: "var(--ttd-text-xs)",
          fontWeight: 700,
          color: "var(--ttd-brass-bright)",
          letterSpacing: "0.05em",
          textTransform: "uppercase",
        }}
      >
        {trFight(lang, "COMPANIONS", "LINH THÚ", "灵宠")}
      </span>

      {visible.map((comp, idx) => {
        const isFiltered = activeFilterArtId === comp.id;
        const tipKey = `ui:fight:comp:${side}:${comp.id}`;
        const tipProps = createTooltipTriggerProps<HTMLButtonElement>(
          {
            entityKey: tipKey,
            inlineFallback: buildInlineTooltip(
              tipKey,
              comp.count > 1 ? `${comp.name} ×${comp.count}` : comp.name,
              `${comp.kind} · ${trFight(lang, `Interval ${comp.intervalSec.toFixed(1)} s`, `Chu kỳ ${comp.intervalSec.toFixed(1)}s`, `间隔 ${comp.intervalSec.toFixed(1)} 秒`)}\n${trFight(lang, "Click to filter Fight Log.", "Nhấp để lọc Nhật Ký Đấu.", "点击筛选战报。")}`,
              trFight(lang, "Combat Companion", "Chiến Thú Trợ Trận", "参战灵宠"),
            ),
            placement: "top-left",
          },
          activeTipKey,
        );
        return (
          <button
            key={comp.id}
            type="button"
            data-testid={`companion-tile-${side.toLowerCase()}-${idx}`}
            onClick={() => onToggleArtFilter?.(side, comp.id, comp.name)}
            style={{
              display: "inline-flex",
              alignItems: "center",
              gap: 4,
              padding: "2px 6px",
              borderRadius: 3,
              border: `1.5px solid ${isFiltered ? "var(--ttd-gold-tab)" : "var(--ttd-brass-line)"}`,
              backgroundColor: isFiltered ? "var(--ttd-lacquer-header)" : "var(--ttd-recess)",
              color: "var(--ttd-gold-text)",
              fontSize: "var(--ttd-text-xs)",
              cursor: "pointer",
            }}
            {...tipProps}
          >
            <img
              src={comp.iconUrl ?? DEFAULT_COMP_ICON}
              alt=""
              aria-hidden="true"
              width={18}
              height={18}
              style={{ borderRadius: 2, objectFit: "cover", flexShrink: 0 }}
              onError={(ev) => { ev.currentTarget.src = DEFAULT_COMP_ICON; }}
            />
            <span>
              <strong>{comp.name}</strong>
              {comp.count > 1 ? ` ×${comp.count}` : ""}
            </span>
            <span style={{ color: "var(--ttd-brass-bright)", fontVariantNumeric: "tabular-nums" }}>
              {comp.intervalSec.toFixed(1)}s
            </span>
          </button>
        );
      })}

      {overflow.length > 0 && (
        <span
          tabIndex={0}
          data-testid={`companion-overflow-${side.toLowerCase()}`}
          style={{
            padding: "2px 7px",
            borderRadius: 3,
            border: "1px solid var(--ttd-brass-bright)",
            backgroundColor: "var(--ttd-lacquer-header)",
            color: "var(--ttd-gold-tab)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 700,
            cursor: "help",
          }}
          {...overflowTip}
        >
          +{overflow.length}
        </span>
      )}
    </div>
  );
}
