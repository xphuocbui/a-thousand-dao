/**
 * Compact inline SVG Formation Diagram Preview for `CharacterCombatFormationSection`.
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`.
 */

import type { DiagramSlotDto } from "@ttd/bridge-types";
import type { UiLang } from "../../components/index.js";
import { trChar } from "./character_helpers.js";

function slotXY(index: number, total: number): { readonly x: number; readonly y: number } {
  const n = Math.max(1, total);
  if (n === 1) return { x: 180, y: 92 };
  const angle = -Math.PI / 2 + (index / n) * Math.PI * 2;
  return {
    x: Math.round(180 + Math.cos(angle) * 66),
    y: Math.round(92 + Math.sin(angle) * 56),
  };
}

export interface CharacterFormationPreviewSvgProps {
  readonly diagramName: string;
  readonly slots: readonly DiagramSlotDto[];
  readonly selectedSlotIndex: number;
  readonly lang: UiLang;
  readonly onSelectSlot: (slotIndex: number) => void;
}

/** Inline circular SVG diagram showing feed edges and selectable art slots. */
export function CharacterFormationPreviewSvg({
  diagramName,
  slots,
  selectedSlotIndex,
  lang,
  onSelectSlot,
}: CharacterFormationPreviewSvgProps) {
  const renderSlots =
    slots.length > 0
      ? slots
      : [{ slot_index: 0, polarity: "plus", condition: null, art_id: null, art_name: null, feeds_to: [] as number[] }];

  return (
    <div
      style={{
        borderRadius: 3,
        border: "1px solid var(--ttd-brass-line)",
        backgroundColor: "var(--ttd-lacquer-deep)",
        padding: 6,
        display: "flex",
        flexDirection: "column",
        alignItems: "center",
        justifyContent: "center",
      }}
    >
      <div style={{ width: "100%", display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-text)", marginBottom: 4 }}>
        <strong>{diagramName}</strong>
        <span>
          {slots.filter((s) => s.art_id !== null).length}/{Math.max(1, slots.length)} {trChar(lang, "slotted", "đã khảm", "已嵌")}
        </span>
      </div>
      <svg viewBox="0 0 360 184" style={{ width: "100%", height: 156 }} aria-label="Inline formation preview">
        <circle cx={180} cy={92} r={74} fill="none" stroke="var(--ttd-brass-dim)" strokeWidth={1} strokeDasharray="5 4" />
        <circle cx={180} cy={92} r={46} fill="none" stroke="var(--ttd-brass-line)" strokeWidth={0.8} />
        {slots.map((slot) => {
          const p0 = slotXY(slot.slot_index, slots.length);
          return slot.feeds_to.map((tid) => {
            const p1 = slotXY(tid, slots.length);
            return (
              <line
                key={`${slot.slot_index}-${tid}`}
                x1={p0.x}
                y1={p0.y}
                x2={p1.x}
                y2={p1.y}
                stroke="var(--ttd-player-wood)"
                strokeWidth={1.6}
                strokeOpacity={0.7}
              />
            );
          });
        })}
        {renderSlots.map((slot) => {
          const p = slotXY(slot.slot_index, renderSlots.length);
          const sel = slot.slot_index === selectedSlotIndex;
          return (
            <g
              key={slot.slot_index}
              role="button"
              tabIndex={0}
              style={{ cursor: "pointer" }}
              onClick={() => onSelectSlot(slot.slot_index)}
              onKeyDown={(ev) => {
                if (ev.key === "Enter" || ev.key === " ") {
                  ev.preventDefault();
                  onSelectSlot(slot.slot_index);
                }
              }}
            >
              <circle
                cx={p.x}
                cy={p.y}
                r={sel ? 22 : 18}
                fill="var(--ttd-lacquer-elevated)"
                stroke={sel ? "var(--ttd-gold-tab)" : "var(--ttd-brass-bright)"}
                strokeWidth={sel ? 2.2 : 1.5}
              />
              <text x={p.x} y={p.y + 4} textAnchor="middle" fill="var(--ttd-gold-text)" fontSize={9}>
                {(slot.art_name ?? `S${slot.slot_index + 1}`).slice(0, 8)}
              </text>
            </g>
          );
        })}
      </svg>
    </div>
  );
}
