/**
 * Relationship card & filter metadata for the Song-Ming Social Web (`relationships`).
 *
 * Uses verified `/assets/icons/ties/*.png` via `resolveTieIcon` (all 11 tie icons)
 * and live portraits via `resolvePortraitUrl`.
 */

import type { MouseEvent } from "react";
import type { TieRowDto, TooltipView } from "@ttd/bridge-types";
import {
  EntityLink,
  FILTER_ROW_STYLE,
  PILL_BADGE_STYLE,
  formatLt,
  formatNum,
  formatRealm,
  hoverWindowTooltip,
  humanizeSlug,
  leaveWindowTooltip,
  navigateToWindow,
  resolvePortraitUrl,
  resolveTieIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";

export interface RelationshipFilterTab {
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly iconUrl: string;
}

export const RELATIONSHIP_FILTERS: readonly RelationshipFilterTab[] = [
  { id: "all", en: "All", vi: "Tất cả", iconUrl: "/assets/icons/ui/win_relationships.png" },
  { id: "pinned", en: "Pinned", vi: "Ghim", iconUrl: "/assets/icons/ui/status_star.png" },
  { id: "sworn", en: "Sworn", vi: "Kết nghĩa", iconUrl: "/assets/icons/ties/ket_nghia.png" },
  { id: "family", en: "Family / Dao Lu", vi: "Gia tộc & Đạo lữ", iconUrl: "/assets/icons/ties/dao_lu.png" },
  { id: "su_do", en: "Master / Disciple", vi: "Sư đồ", iconUrl: "/assets/icons/ties/master.png" },
  { id: "enmity", en: "Rivals / Feud", vi: "Đối thủ & Thù", iconUrl: "/assets/icons/ties/feud.png" },
  { id: "friends", en: "Friends", vi: "Bằng hữu", iconUrl: "/assets/icons/ties/friend.png" },
];

export function matchesTieFilter(tie: TieRowDto, filter: string): boolean {
  if (filter === "all") return true;
  if (filter === "pinned") return tie.pinned;
  const cat = tie.category.toLowerCase();
  const lbl = tie.label.toLowerCase();
  if (filter === "sworn") return cat.includes("sworn") || lbl.includes("ket_nghia") || lbl.includes("sworn");
  if (filter === "family") return cat.includes("family") || cat.includes("dao_lu") || lbl.includes("kin") || lbl.includes("dao_lu");
  if (filter === "su_do") return lbl.includes("master") || lbl.includes("disciple") || cat.includes("master") || cat.includes("disciple");
  if (filter === "enmity") return cat.includes("enmity") || lbl.includes("rival") || lbl.includes("feud") || tie.feud_score > 0;
  if (filter === "friends") return lbl.includes("friend") || lbl.includes("companion") || cat.includes("soft");
  return cat === filter;
}

function makeAffinityTooltip(tie: TieRowDto): TooltipView {
  return {
    key: tie.target_id,
    title: tie.target_name,
    subtitle: `${humanizeSlug(tie.category)} · ${humanizeSlug(tie.label)}`,
    body_markup: `Affinity ${formatNum(tie.affinity, 1)} · Feud ${formatNum(tie.feud_score, 1)} · Debt ${formatLt(tie.debt_lt)} · [[${tie.target_id}|Inspect]]`,
    breakdown: null,
    wiki_slug: `person/${tie.target_id}`,
  };
}

export interface TieCardProps {
  readonly tie: TieRowDto;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onVerb: (tie: TieRowDto, verb: string) => void;
}

export function TieCard({ tie, lang, busy, onVerb }: TieCardProps) {
  const portrait = resolvePortraitUrl({
    person_id: tie.target_id,
    name: tie.target_name,
    age: 30 + tie.target_realm_index * 40,
    realm_index: tie.target_realm_index,
    sect_id: null,
    sect_name: null,
  });
  const tieIcon = resolveTieIcon(tie.label || tie.category);
  const affinityPct = Math.max(0, Math.min(100, (tie.affinity + 100) / 2));

  return (
    <article
      style={{
        ...PANEL_CARD_STYLE,
        borderColor: tie.pinned ? "var(--ttd-brass-bright)" : tie.feud_score > 0 ? "var(--ttd-cinnabar-light)" : "var(--ttd-parchment-border)",
      }}
      data-testid={`tie-card-${tie.tie_id}`}
      onMouseEnter={(ev: MouseEvent<HTMLElement>) => {
        const rect = ev.currentTarget.getBoundingClientRect();
        hoverWindowTooltip(tie.target_id, rect.left, rect.top, makeAffinityTooltip(tie));
      }}
      onMouseLeave={leaveWindowTooltip}
    >
      <div style={{ display: "flex", gap: 8, alignItems: "center" }}>
        <div
          style={{
            position: "relative",
            width: 44,
            height: 44,
            borderRadius: "50%",
            overflow: "hidden",
            flexShrink: 0,
            border: `2px solid ${tie.pinned ? "var(--ttd-brass-bright)" : "var(--ttd-brass-line)"}`,
            backgroundColor: "var(--ttd-lacquer-deep)",
          }}
        >
          <img
            src={portrait}
            alt={tie.target_name}
            width={44}
            height={44}
            style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
          />
          <img
            src={tieIcon}
            alt=""
            aria-hidden="true"
            width={16}
            height={16}
            style={{
              position: "absolute",
              right: 0,
              bottom: 0,
              borderRadius: "50%",
              backgroundColor: "var(--ttd-lacquer-deep)",
              objectFit: "contain",
            }}
          />
        </div>

        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
            <EntityLink
              entityKey={tie.target_id}
              label={tie.target_name}
              targetKind="character"
              style={{ fontWeight: 700, fontSize: "var(--ttd-text-small)" }}
            />
            <span style={{ ...PILL_BADGE_STYLE, gap: 4 }}>
              <img src={tieIcon} alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
              {humanizeSlug(tie.label)}
            </span>
          </div>

          <div style={{ display: "flex", flexWrap: "wrap", gap: 8, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", marginTop: 2, fontVariantNumeric: "tabular-nums" }}>
            <span>{formatRealm(tie.target_realm_index, lang)}</span>
            {tie.pinned && (
              <span style={{ color: "var(--ttd-ink-gilt)", fontWeight: 700 }}>
                {uiText(lang, "Pinned", "Ghim")}
              </span>
            )}
            {tie.debt_lt > 0 && (
              <span style={{ color: "var(--ttd-ink-gilt)" }}>
                {uiText(lang, "Debt", "Nợ")}: {formatLt(tie.debt_lt)}
              </span>
            )}
            {tie.feud_score > 0 && (
              <span style={{ color: "var(--ttd-cinnabar-light)", fontWeight: 700 }}>
                {uiText(lang, "Feud", "Thù")}: {formatNum(tie.feud_score, 0)}
              </span>
            )}
            {!tie.alive && (
              <span style={{ color: "var(--ttd-cinnabar-light)", fontWeight: 700 }}>
                {uiText(lang, "Deceased", "Đã mất")}
              </span>
            )}
          </div>
        </div>
      </div>

      <div style={{ display: "flex", flexDirection: "column", gap: 2 }}>
        <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
          <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Regard / Affinity", "Thiện cảm")}</span>
          <strong style={{ color: tie.affinity >= 0 ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)" }}>
            {tie.affinity >= 0 ? `+${formatNum(tie.affinity, 0)}` : formatNum(tie.affinity, 0)}
          </strong>
        </div>
        <div className="ttd-kit-bar-trough" style={{ height: 7 }}>
          <div
            style={{
              width: `${affinityPct.toFixed(0)}%`,
              height: "100%",
              backgroundColor: tie.affinity >= 0 ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
            }}
          />
        </div>
      </div>

      <div style={FILTER_ROW_STYLE}>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={busy || !tie.alive}
          onClick={() => onVerb(tie, "talk")}
        >
          {uiText(lang, "Talk", "Đàm đạo")}
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={busy || !tie.alive}
          onClick={() => onVerb(tie, "gift")}
        >
          {uiText(lang, "Gift", "Tặng lễ")}
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={busy || !tie.alive}
          onClick={() => onVerb(tie, "spar")}
        >
          {uiText(lang, "Spar", "Luận bàn")}
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={{ marginLeft: "auto" }}
          onClick={() => navigateToWindow("character", tie.target_id)}
        >
          {uiText(lang, "Inspect", "Xem")}
        </button>
      </div>
    </article>
  );
}
