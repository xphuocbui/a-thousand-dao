/**
 * Compact v1-faithful Spirit Beast roster card (`BST-08`, audit #34):
 * Displays portrait socket, rank-slot pill (`#1 · 100%`), Art Synergy/Excluded/Prepaid pills,
 * loyalty bar, and quick `Pin` / `Tend` / `Advance` / `Deploy` actions.
 */

import type { CSSProperties } from "react";
import {
  formatLt, formatNum, formatRealm, humanizeSlug, resolveBeastIcon, uiText, type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import type { BeastShareRankEntry, ExtendedBeastDto } from "./beasts_logic.js";

export interface BeastRosterCardProps {
  readonly beast: ExtendedBeastDto;
  readonly selected: boolean;
  readonly shareRank?: BeastShareRankEntry | null;
  readonly pinned?: boolean;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onSelect: () => void;
  readonly onToggleActive: () => void;
  readonly onPin?: () => void;
  readonly onTend?: () => void;
  readonly onOpenAdvance?: () => void;
}

function statePillStyle(tone: "natal" | "active" | "rest" | "egg" | "warn" | "jade"): CSSProperties {
  const bg =
    tone === "natal" ? "var(--ttd-crimson-lacquer)"
      : tone === "active" || tone === "jade" ? "var(--ttd-codex-known-bg)"
        : tone === "egg" ? "var(--ttd-codex-seen-bg)"
          : tone === "warn" ? "var(--ttd-cinnabar)"
            : "var(--ttd-lacquer-bg)";
  return {
    display: "inline-flex", alignItems: "center", padding: "1px 5px", borderRadius: 2,
    border: "1px solid var(--ttd-brass-dim)", backgroundColor: bg,
    color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 600,
    whiteSpace: "nowrap", lineHeight: 1.3,
  };
}

/** Compact selectable beast card rendered inside the `420px` Spirit Beasts roster inset. */
export function BeastRosterCard({
  beast, selected, shareRank = null, pinned = false, lang, busy,
  onSelect, onToggleActive, onPin, onTend, onOpenAdvance,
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
      role="button" tabIndex={0} aria-pressed={selected}
      data-testid={`beast-card-${beast.entity_id}`}
      onClick={onSelect}
      onKeyDown={(ev) => {
        if (ev.key === "Enter" || ev.key === " ") { ev.preventDefault(); onSelect(); return; }
        cardTipProps.onKeyDown(ev);
      }}
      onMouseEnter={cardTipProps.onMouseEnter} onMouseLeave={cardTipProps.onMouseLeave}
      onFocus={cardTipProps.onFocus} onBlur={cardTipProps.onBlur}
      aria-describedby={cardTipProps["aria-describedby"]}
      style={{
        display: "flex", flexDirection: "column", gap: 6, padding: 8, borderRadius: 2, cursor: "pointer",
        border: `${selected ? 2 : 1}px solid ${selected ? "var(--ttd-gold-underline)" : beast.is_natal ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"}`,
        backgroundColor: selected ? "var(--ttd-row-paper-sel)" : "var(--ttd-row-paper)", color: "var(--ttd-ink-dark)",
      }}
    >
      <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
        <div style={{ width: 58, height: 58, borderRadius: 2, overflow: "hidden", flexShrink: 0, border: `2px solid ${beast.is_natal ? "var(--ttd-brass-bright)" : "var(--ttd-brass-dim)"}`, backgroundColor: "var(--ttd-lacquer-deep)" }}>
          <img src={portraitUrl} alt={beast.name} width={58} height={58} decoding="sync" style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }} />
        </div>
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 4 }}>
            <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, color: beast.is_natal ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
              {beast.name}
            </strong>
            <div style={{ display: "inline-flex", gap: 3, flexShrink: 0, flexWrap: "wrap", justifyContent: "flex-end" }}>
              {beast.is_natal && <span style={statePillStyle("natal")}>{uiText(lang, "Natal", "Bản mệnh", "本命")}</span>}
              <span style={statePillStyle(statusTone)}>{statusLabel}</span>
            </div>
          </div>

          <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            <span>{humanizeSlug(beast.species)} · {formatRealm(beast.realm_index, lang)}</span>
            {shareRank !== null && (
              <span style={statePillStyle("jade")} data-testid={`beast-rank-slot-${beast.entity_id}`}>
                #{shareRank.rank} · {shareRank.pct}%
              </span>
            )}
            {beast.art_synergy && <span style={statePillStyle("jade")}>{uiText(lang, "Art Synergy", "Cộng Hưởng", "功法共鸣")}</span>}
            {beast.excluded_slot && <span style={statePillStyle("warn")}>{uiText(lang, "Excluded", "Loại khỏi ô", "不计入栏")}</span>}
            {(beast.prepaid_lt ?? 0) > 0 && <span style={statePillStyle("egg")}>{uiText(lang, `Prepaid ${formatLt(beast.prepaid_lt!)}`, `Trả trước ${formatLt(beast.prepaid_lt!)}`, `预付 ${formatLt(beast.prepaid_lt!)}`)}</span>}
          </div>

          <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", whiteSpace: "nowrap" }}>
              {uiText(lang, "Loyalty", "Trung thành", "忠诚")} {formatNum(beast.loyalty, 0)}%
            </span>
            <div className="ttd-kit-bar-trough" style={{ flex: 1, height: 6 }}>
              <div style={{ width: `${loyaltyPct}%`, height: "100%", backgroundColor: loyaltyPct >= 60 ? "var(--ttd-meter-good)" : loyaltyPct >= 30 ? "var(--ttd-meter-warn)" : "var(--ttd-meter-bad)" }} />
            </div>
          </div>
        </div>
      </div>

      <div style={{ display: "flex", justifyContent: "flex-end", gap: 4, flexWrap: "wrap" }}>
        {onPin && (
          <button type="button" className="ttd-wood-btn" disabled={busy} data-testid={`btn-card-pin-${beast.entity_id}`} style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} onClick={(ev) => { ev.stopPropagation(); onPin(); }}>
            {pinned ? uiText(lang, "Unpin", "Bỏ ghim", "取消置顶") : uiText(lang, "Pin", "Ghim", "置顶")}
          </button>
        )}
        {onTend && beast.hatched && (
          <button type="button" className="ttd-wood-btn" disabled={busy} data-testid={`btn-card-tend-${beast.entity_id}`} style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} onClick={(ev) => { ev.stopPropagation(); onTend(); }}>
            {uiText(lang, "Tend", "Chăm sóc", "照料")}
          </button>
        )}
        {onOpenAdvance && beast.hatched && (
          <button type="button" className="ttd-wood-btn" disabled={busy} data-testid={`btn-card-advance-${beast.entity_id}`} style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} onClick={(ev) => { ev.stopPropagation(); onOpenAdvance(); }}>
            {uiText(lang, "Advance", "Tiến giai", "进阶")}
          </button>
        )}
        <span
          tabIndex={0}
          style={{ display: "inline-flex" }}
          {...createTooltipTriggerProps<HTMLSpanElement>({
            entityKey: `ui:beast:deploy:${beast.entity_id}`,
            inlineFallback: buildInlineTooltip(
              `ui:beast:deploy:${beast.entity_id}`,
              beast.active_in_combat ? uiText(lang, "Recall", "Thu hồi", "召回") : uiText(lang, "Deploy", "Xuất chiến", "出战"),
              !beast.hatched
                ? uiText(lang, "Unhatched egg cannot be deployed yet.", "Trứng chưa nở, chưa thể xuất chiến.", "灵兽蛋尚未孵化，暂不可出战。")
                : busy
                  ? uiText(lang, "Action in progress...", "Đang xử lý...", "操作进行中…")
                  : beast.active_in_combat
                    ? uiText(lang, "Recall this beast from active combat.", "Thu hồi linh thú khỏi đội hình chiến đấu.", "将此灵兽召回休整。")
                    : uiText(lang, "Deploy this beast into active combat.", "Đưa linh thú vào đội hình chiến đấu.", "派遣此灵兽出战。"),
            ),
          })}
        >
          <button type="button" className="ttd-wood-btn" disabled={busy || !beast.hatched} style={{ padding: "2px 7px", fontSize: "var(--ttd-text-xs)" }} onClick={(ev) => { ev.stopPropagation(); onToggleActive(); }}>
            {beast.active_in_combat ? uiText(lang, "Recall", "Thu hồi", "召回") : uiText(lang, "Deploy", "Xuất chiến", "出战")}
          </button>
        </span>
      </div>
    </article>
  );
}
