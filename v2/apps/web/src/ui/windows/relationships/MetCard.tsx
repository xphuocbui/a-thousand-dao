/**
 * Renders a real `Met, no tie` acquaintance card (`relationships_window.gd:1637-1650`)
 * with portrait, realm crest, sect badge, location, Pin (`person_pin`), Visit, and Inspect.
 */

import type { CSSProperties } from "react";
import {
  EntityLink, formatNum, formatRealm, navigateToWindow, resolvePortraitUrl, uiText, type UiLang,
} from "../../components/index.js";
import { createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { buildVisitTooltip } from "./TieGiangHoRow.js";
import {
  attitudeWord, computeSearchDimOpacity, resolveRealmCrestUrl, type MetAcquaintanceDto,
} from "./tie_logic.js";

export interface MetCardProps {
  readonly met: MetAcquaintanceDto;
  readonly sectName: string | null;
  readonly pinned: boolean;
  readonly dimmed: boolean;
  readonly lang: UiLang;
  readonly busy: boolean;
  /** Where the player stands; `null` while unknown. */
  readonly playerLocationId?: string | null;
  readonly onPin: (personId: string) => void;
  readonly onVisit: (placeId: string, placeName: string | null) => void;
}

const WOOD_BTN_STYLE: CSSProperties = { height: 26, padding: "2px 8px", gap: 4, fontSize: "var(--ttd-text-xs)" };

export function MetCard({
  met, sectName, pinned, dimmed, lang, busy, playerLocationId = null, onPin, onVisit,
}: MetCardProps) {
  const portrait = resolvePortraitUrl({
    person_id: met.id, name: met.name, age: met.age ?? 30, realm_index: met.realm_index,
    sect_id: met.sect_id ?? null, sect_name: sectName ?? met.sect_name ?? null,
    sex: met.sex ?? null, portrait_path: met.portrait_path ?? null,
  });
  const att = met.attitude ?? 0;
  const resolvedSect = sectName?.trim() || met.sect_name?.trim() || uiText(lang, "Loose cultivator", "Tán tu", "散修");
  const placeLabel = (met.place_name ?? "").trim();

  return (
    <article
      data-testid={`met-card-${met.id}`}
      data-alive={met.alive ? "true" : "false"}
      style={{
        display: "flex", flexDirection: "column", gap: 6, padding: "6px 8px", borderRadius: 3,
        backgroundColor: met.alive ? "var(--ttd-parchment-base)" : "var(--ttd-parchment-recess)",
        border: `1px ${met.alive ? "solid" : "dashed"} var(--ttd-parchment-border)`,
        borderLeft: "3px solid var(--ttd-ink-sepia)", opacity: computeSearchDimOpacity(!dimmed, true),
        color: "var(--ttd-ink-dark)",
      }}
    >
      <div style={{ display: "flex", gap: 8, alignItems: "center" }}>
        <div style={{ width: 46, height: 46, borderRadius: 2, overflow: "hidden", flexShrink: 0, border: "1.5px solid var(--ttd-brass-dim)", backgroundColor: "var(--ttd-lacquer-deep)" }}>
          <img src={portrait} alt={met.name} width={46} height={46} decoding="sync" style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block", filter: met.alive ? undefined : "grayscale(0.85)" }} />
        </div>
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 3 }}>
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
            <EntityLink entityKey={met.id} label={met.name} targetKind="character" style={{ fontWeight: 700, fontSize: "var(--ttd-text-small)" }} />
            <span style={{ fontSize: "var(--ttd-text-xs)", color: att >= 0 ? "var(--ttd-jade)" : "var(--ttd-cinnabar)", fontWeight: 600 }}>
              {attitudeWord(att, lang)} {att >= 0 ? `+${formatNum(att, 0)}` : formatNum(att, 0)}
            </span>
          </div>
          <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 3 }}>
              <img src={resolveRealmCrestUrl(met.realm_index)} alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
              {formatRealm(met.realm_index, lang)}
            </span>
            <span>{resolvedSect}</span>
            {!met.alive && (
              <span style={{ display: "inline-flex", alignItems: "center", gap: 3, fontWeight: 600 }} data-testid={`met-deceased-${met.id}`}>
                <img src="/assets/icons/ui/badge_memorial_tablet.png" alt="" aria-hidden="true" width={13} height={13} style={{ objectFit: "contain" }} />
                {uiText(lang, "Deceased", "Đã mất", "已故")}
              </span>
            )}
            {met.alive && placeLabel.length > 0 && <span>· {placeLabel}</span>}
          </div>
        </div>
      </div>

      <div style={{ display: "flex", justifyContent: "flex-end", gap: 4, flexWrap: "wrap" }}>
        <button type="button" className="ttd-wood-btn" style={WOOD_BTN_STYLE} disabled={busy} data-testid={`btn-met-pin-${met.id}`} onClick={() => onPin(met.id)}>
          <img src="/assets/icons/ui/status_star.png" alt="" aria-hidden="true" width={13} height={13} style={{ objectFit: "contain" }} />
          {pinned ? uiText(lang, "Unpin", "Bỏ ghim", "取消置顶") : uiText(lang, "Pin", "Ghim", "置顶")}
        </button>
        {met.alive && met.location_id && met.location_id !== playerLocationId && (
          <span style={{ display: "inline-flex" }} {...createTooltipTriggerProps<HTMLSpanElement>({ entityKey: `ui:rel:visit:${met.id}`, inlineFallback: buildVisitTooltip(met.id, met.name, lang) })}>
            <button type="button" className="ttd-wood-btn" style={WOOD_BTN_STYLE} disabled={busy} data-testid={`btn-met-visit-${met.id}`} onClick={() => onVisit(met.location_id!, placeLabel.length > 0 ? placeLabel : null)}>
              <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={13} height={13} style={{ objectFit: "contain" }} />
              {uiText(lang, "Visit", "Tới thăm", "拜访")}
            </button>
          </span>
        )}
        <button type="button" className="ttd-wood-btn" style={WOOD_BTN_STYLE} onClick={() => navigateToWindow("character", met.id)}>
          <img src="/assets/icons/ui/win_character.png" alt="" aria-hidden="true" width={13} height={13} style={{ objectFit: "contain" }} />
          {uiText(lang, "Inspect", "Xem", "查看")}
        </button>
      </div>
    </article>
  );
}
