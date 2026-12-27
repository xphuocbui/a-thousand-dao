/**
 * Compact v1-faithful Colony Priority Roster card (`48x48` icon, `#idx Name · Realm`,
 * dark mode pill, and `32x32` `↑`/`↓` priority reorder buttons) (`BST-10`).
 */

import type { InsectColonyDto } from "@ttd/bridge-types";
import {
  formatNum,
  formatRealm,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { formatColonyRealmSuffix, getColonyEvolveMinCount, resolveInsectIcon } from "./beasts_logic.js";

export interface ColonyRosterCardProps {
  readonly colony: InsectColonyDto;
  readonly index: number;
  readonly total: number;
  readonly selected: boolean;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onSelect: () => void;
  readonly onMoveUp: () => void;
  readonly onMoveDown: () => void;
}

/** Compact selectable row for the left `420px` Colony Priority Roster inset. */
export function ColonyRosterCard({
  colony,
  index,
  total,
  selected,
  lang,
  busy,
  onSelect,
  onMoveUp,
  onMoveDown,
}: ColonyRosterCardProps) {
  const evolveTarget = getColonyEvolveMinCount(colony.realm_index ?? 0);
  const swarmPct =
    evolveTarget === null
      ? 100
      : Math.max(0, Math.min(100, (colony.population / evolveTarget) * 100));
  const cardTipProps = createTooltipTriggerProps<HTMLElement>({
    entityKey: `colony:${colony.colony_id}`,
    inlineFallback: buildInlineTooltip(
      `colony:${colony.colony_id}`,
      colony.name,
      `${humanizeSlug(colony.species)} · ${formatNum(colony.population, 0)}${evolveTarget !== null ? ` / ${formatNum(evolveTarget, 0)}` : ` (${uiText(lang, "max tier", "cấp tối đa", "满阶")})`}`,
      humanizeSlug(colony.mode),
    ),
    placement: "right",
  });

  return (
    <article
      role="button"
      tabIndex={0}
      aria-pressed={selected}
      data-testid={`colony-card-${colony.colony_id}`}
      onClick={onSelect}
      onKeyDown={(ev) => {
        if (ev.key === "Enter" || ev.key === " ") {
          ev.preventDefault();
          onSelect();
          return;
        }
        cardTipProps.onKeyDown(ev);
      }}
      onMouseEnter={cardTipProps.onMouseEnter}
      onMouseLeave={cardTipProps.onMouseLeave}
      onFocus={cardTipProps.onFocus}
      onBlur={cardTipProps.onBlur}
      aria-describedby={cardTipProps["aria-describedby"]}
      style={{
        display: "flex",
        alignItems: "center",
        gap: 8,
        padding: 8,
        borderRadius: 2,
        cursor: "pointer",
        border: `${selected ? 2 : 1}px solid ${selected ? "var(--ttd-gold-underline)" : colony.deployed ? "var(--ttd-jade)" : "var(--ttd-parchment-border)"}`,
        backgroundColor: selected ? "var(--ttd-row-paper-sel)" : "var(--ttd-row-paper)",
        color: "var(--ttd-ink-dark)",
      }}
    >
      <div
        style={{
          width: 48,
          height: 48,
          borderRadius: 2,
          flexShrink: 0,
          border: "1.5px solid var(--ttd-brass-dim)",
          backgroundColor: "var(--ttd-lacquer-deep)",
          display: "inline-flex",
          alignItems: "center",
          justifyContent: "center",
          overflow: "hidden",
        }}
      >
        <img
          src={resolveInsectIcon(colony.species)}
          alt={colony.name}
          width={40}
          height={40}
          decoding="sync"
          style={{ width: 40, height: 40, objectFit: "contain" }}
        />
      </div>

      <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 3 }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
          <strong
            style={{
              fontSize: "var(--ttd-text-small)",
              color: "var(--ttd-ink-dark)",
              overflow: "hidden",
              textOverflow: "ellipsis",
              whiteSpace: "nowrap",
            }}
          >
            #{index + 1} {colony.name}
            {formatColonyRealmSuffix(colony.realm_index ?? null, (idx) => formatRealm(idx, lang))}
          </strong>
          <span
            style={{
              padding: "1px 6px",
              borderRadius: 2,
              border: "1px solid var(--ttd-brass-dim)",
              backgroundColor: colony.deployed ? "var(--ttd-codex-known-bg)" : "var(--ttd-lacquer-bg)",
              color: "var(--ttd-gold-tab)",
              fontSize: "var(--ttd-text-xs)",
              fontWeight: 600,
              whiteSpace: "nowrap",
            }}
          >
            {humanizeSlug(colony.mode)}
          </span>
        </div>

        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
          {humanizeSlug(colony.species)} · {formatNum(colony.population, 0)}
          {evolveTarget !== null ? ` / ${formatNum(evolveTarget, 0)}` : ""} {uiText(lang, "swarm", "cá thể", "只")}
        </div>

        <div className="ttd-kit-bar-trough" style={{ height: 6 }}>
          <div style={{ width: `${swarmPct}%`, height: "100%", backgroundColor: "var(--ttd-brass-bright)" }} />
        </div>
      </div>

      {total > 1 && (
        <div style={{ display: "flex", flexDirection: "column", gap: 2, flexShrink: 0 }}>
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={busy || index === 0}
            aria-label={`Move ${colony.name} up`}
            onClick={(ev) => {
              ev.stopPropagation();
              onMoveUp();
            }}
            style={{ width: 28, height: 22, padding: 0, fontSize: "var(--ttd-text-xs)" }}
          >
            ↑
          </button>
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={busy || index === total - 1}
            aria-label={`Move ${colony.name} down`}
            onClick={(ev) => {
              ev.stopPropagation();
              onMoveDown();
            }}
            style={{ width: 28, height: 22, padding: 0, fontSize: "var(--ttd-text-xs)" }}
          >
            ↓
          </button>
        </div>
      )}
    </article>
  );
}
