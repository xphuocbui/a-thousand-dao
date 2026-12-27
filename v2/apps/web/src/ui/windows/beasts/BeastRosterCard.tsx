/**
 * Compact v1-faithful Spirit Beast roster card for the left `420px` roster column.
 *
 * Displays a `64x64` dark-wood brass-socketed painted portrait, dark-tinted WCAG
 * state pills (`Natal`, `Active` / `Rest` / `Egg`), loyalty micro-bar, and compact
 * Deploy/Recall toggle (`BST-08`).
 */

import type { CSSProperties } from "react";
import type { BeastDto } from "@ttd/bridge-types";
import {
  formatNum,
  formatRealm,
  humanizeSlug,
  resolveBeastIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";

export interface BeastRosterCardProps {
  readonly beast: BeastDto;
  readonly selected: boolean;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onSelect: () => void;
  readonly onToggleActive: () => void;
}

function statePillStyle(tone: "natal" | "active" | "rest" | "egg"): CSSProperties {
  const bg =
    tone === "natal"
      ? "var(--ttd-crimson-lacquer)"
      : tone === "active"
        ? "var(--ttd-codex-known-bg)"
        : tone === "egg"
          ? "var(--ttd-codex-seen-bg)"
          : "var(--ttd-lacquer-bg)";
  return {
    display: "inline-flex",
    alignItems: "center",
    padding: "1px 6px",
    borderRadius: 2,
    border: "1px solid var(--ttd-brass-dim)",
    backgroundColor: bg,
    color: "var(--ttd-gold-tab)",
    fontSize: "var(--ttd-text-xs)",
    fontWeight: 600,
    whiteSpace: "nowrap",
    lineHeight: 1.3,
  };
}

/** Compact selectable beast card rendered inside the `420px` Spirit Beasts roster inset. */
export function BeastRosterCard({
  beast,
  selected,
  lang,
  busy,
  onSelect,
  onToggleActive,
}: BeastRosterCardProps) {
  const loyaltyPct = Math.max(0, Math.min(100, beast.loyalty));
  const portraitUrl = resolveBeastIcon(beast.species || beast.name);
  const statusTone = !beast.hatched ? "egg" : beast.active_in_combat ? "active" : "rest";
  const statusLabel = !beast.hatched
    ? uiText(lang, "Egg", "Trứng", "蛋")
    : beast.active_in_combat
      ? uiText(lang, "Active", "Xuất chiến", "出战")
      : uiText(lang, "Rest", "Nghỉ", "休整");
  const cardTipProps = createTooltipTriggerProps<HTMLElement>({
    entityKey: `beast:${beast.entity_id}`,
    inlineFallback: buildInlineTooltip(
      `beast:${beast.entity_id}`,
      beast.name,
      `${humanizeSlug(beast.species)} · ${formatRealm(beast.realm_index, lang)} · ${uiText(lang, "Loyalty", "Trung thành", "忠诚")} ${formatNum(beast.loyalty, 0)}%`,
      statusLabel,
    ),
    placement: "right",
  });

  return (
    <article
      role="button"
      tabIndex={0}
      aria-pressed={selected}
      data-testid={`beast-card-${beast.entity_id}`}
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
        gap: 10,
        padding: 8,
        borderRadius: 2,
        cursor: "pointer",
        border: `${selected ? 2 : 1}px solid ${selected ? "var(--ttd-gold-underline)" : beast.is_natal ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"}`,
        backgroundColor: selected ? "var(--ttd-row-paper-sel)" : "var(--ttd-row-paper)",
        color: "var(--ttd-ink-dark)",
      }}
    >
      <div
        style={{
          width: 64,
          height: 64,
          borderRadius: 2,
          overflow: "hidden",
          flexShrink: 0,
          border: `2px solid ${beast.is_natal ? "var(--ttd-brass-bright)" : "var(--ttd-brass-dim)"}`,
          backgroundColor: "var(--ttd-lacquer-deep)",
        }}
      >
        <img
          src={portraitUrl}
          alt={beast.name}
          width={64}
          height={64}
          decoding="sync"
          style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }}
        />
      </div>

      <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
          <strong
            style={{
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-small)",
              fontWeight: 700,
              color: beast.is_natal ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)",
              overflow: "hidden",
              textOverflow: "ellipsis",
              whiteSpace: "nowrap",
            }}
          >
            {beast.name}
          </strong>
          <div style={{ display: "inline-flex", gap: 4, flexShrink: 0 }}>
            {beast.is_natal && (
              <span style={statePillStyle("natal")}>
                {uiText(lang, "Natal", "Bản mệnh", "本命")}
              </span>
            )}
            <span style={statePillStyle(statusTone)}>{statusLabel}</span>
          </div>
        </div>

        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {humanizeSlug(beast.species)} · {formatRealm(beast.realm_index, lang)}
        </div>

        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", whiteSpace: "nowrap" }}>
            {uiText(lang, "Loyalty", "Trung thành", "忠诚")} {formatNum(beast.loyalty, 0)}%
          </span>
          <div className="ttd-kit-bar-trough" style={{ flex: 1, height: 6 }}>
            <div
              style={{
                width: `${loyaltyPct}%`,
                height: "100%",
                backgroundColor:
                  loyaltyPct >= 60
                    ? "var(--ttd-meter-good)"
                    : loyaltyPct >= 30
                      ? "var(--ttd-meter-warn)"
                      : "var(--ttd-meter-bad)",
              }}
            />
          </div>
          <span
            style={{ display: "inline-flex", flexShrink: 0 }}
            {...(!beast.hatched
              ? createTooltipTriggerProps<HTMLSpanElement>({
                  entityKey: `ui:beast:deploy_blocked:${beast.entity_id}`,
                  inlineFallback: buildInlineTooltip(
                    `ui:beast:deploy_blocked:${beast.entity_id}`,
                    uiText(lang, "Cannot Deploy", "Không thể xuất chiến", "无法出战"),
                    uiText(lang, "Unhatched eggs cannot be deployed.", "Trứng chưa nở không thể xuất chiến.", "未孵化的灵兽蛋无法出战。"),
                  ),
                })
              : {})}
          >
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={busy || !beast.hatched}
              onClick={(ev) => {
                ev.stopPropagation();
                onToggleActive();
              }}
              style={{ padding: "2px 7px", fontSize: "var(--ttd-text-xs)", flexShrink: 0 }}
            >
              {beast.active_in_combat
                ? uiText(lang, "Recall", "Thu hồi", "召回")
                : uiText(lang, "Deploy", "Xuất chiến", "出战")}
            </button>
          </span>
        </div>
      </div>
    </article>
  );
}
