/**
 * Relationship card & filter metadata for the Song-Ming Social Web (`relationships`).
 *
 * Fixes RC08-P1-39 (renders favour strength rather than LT currency, negates `rival`
 * affinity sign, adds `Soft / Debts` filter tab, wires `co_reside_dao_lu`,
 * `call_sworn_sibling_help`, `dispatch_disciple_errand`, and `adopt_disciple`),
 * RC08-P2-04 (`zh_CN`), and RC08-P3-10 (real age when available).
 */

import type { MouseEvent } from "react";
import type { Command, TooltipView } from "@ttd/bridge-types";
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
import {
  canAdoptTieDisciple,
  canInteractWithTieTarget,
  canMutateTieVerbs,
  clampTieFavour,
  type ExtendedTieRowDto,
} from "./tie_logic.js";

export type { ExtendedTieRowDto };

/** Formats dimensionless favour (`debt_strength`, 0..=100) cleanly without Linh Thạch currency suffix. */
export function formatTieFavour(debtStrength: number): string {
  return formatNum(clampTieFavour(debtStrength), 1);
}

export interface RelationshipFilterTab {
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly iconUrl: string;
}

export const RELATIONSHIP_FILTERS: readonly RelationshipFilterTab[] = [
  { id: "all", en: "All", vi: "Tất cả", zh: "全部", iconUrl: "/assets/icons/ui/win_relationships.png" },
  { id: "pinned", en: "Pinned", vi: "Ghim", zh: "命定", iconUrl: "/assets/icons/ui/status_star.png" },
  { id: "sworn", en: "Sworn", vi: "Kết nghĩa", zh: "结义", iconUrl: "/assets/icons/ties/ket_nghia.png" },
  { id: "family", en: "Family / Dao Lu", vi: "Gia tộc & Đạo lữ", zh: "亲族/道侣", iconUrl: "/assets/icons/ties/dao_lu.png" },
  { id: "su_do", en: "Master / Disciple", vi: "Sư đồ", zh: "师徒", iconUrl: "/assets/icons/ties/master.png" },
  { id: "enmity", en: "Rivals / Feud", vi: "Đối thủ & Thù", zh: "敌对/宿怨", iconUrl: "/assets/icons/ties/feud.png" },
  { id: "friends", en: "Friends", vi: "Bằng hữu", zh: "挚友", iconUrl: "/assets/icons/ties/friend.png" },
  { id: "soft", en: "Soft / Debts", vi: "Giao tình & Nợ", zh: "人情/恩债", iconUrl: "/assets/icons/ties/debt.png" },
];

export function matchesTieFilter(tie: ExtendedTieRowDto, filter: string): boolean {
  if (filter === "all") return true;
  if (filter === "pinned") return tie.pinned;
  const cat = tie.category.toLowerCase();
  const lbl = tie.label.toLowerCase();
  const hasDebt = tie.debt_lt > 0 || tie.debt_strength > 0;
  if (filter === "sworn") return cat.includes("sworn") || lbl.includes("ket_nghia") || lbl.includes("sworn");
  if (filter === "family") return cat.includes("family") || cat.includes("dao_lu") || lbl.includes("kin") || lbl.includes("dao_lu");
  if (filter === "su_do") return lbl.includes("su_do") || lbl.includes("master") || lbl.includes("disciple") || cat.includes("master") || cat.includes("disciple");
  if (filter === "enmity") return cat.includes("enmity") || lbl.includes("rival") || lbl.includes("feud") || tie.feud_score > 0;
  if (filter === "friends") return lbl.includes("friend") || lbl.includes("companion") || lbl.includes("ban_huu");
  if (filter === "soft") return cat === "soft" || (!tie.pinned && tie.feud_score <= 0) || hasDebt;
  return cat === filter;
}

function effectiveAffinity(tie: ExtendedTieRowDto): number {
  const lbl = tie.label.toLowerCase();
  const cat = tie.category.toLowerCase();
  const raw = Math.max(-100, Math.min(100, tie.affinity));
  if ((lbl.includes("rival") || cat.includes("rival")) && raw > 0) {
    return -raw;
  }
  return raw;
}

function makeAffinityTooltip(tie: ExtendedTieRowDto, lang: UiLang): TooltipView {
  const affinityNorm = effectiveAffinity(tie);
  const parts = [
    `${uiText(lang, "Affinity", "Thiện cảm", "好感")} ${formatNum(affinityNorm, 1)}`,
    `${uiText(lang, "Feud", "Thù", "仇怨")} ${formatNum(tie.feud_score, 1)}`,
  ];
  if (tie.debt_strength > 0) {
    parts.push(`${uiText(lang, "Favour", "Ân tình", "人情")} ${formatTieFavour(tie.debt_strength)}`);
  }
  if (tie.debt_lt > 0) {
    parts.push(`${uiText(lang, "Debt", "Nợ", "债务")} ${formatLt(tie.debt_lt)}`);
  }
  parts.push(`[[${tie.target_id}|${uiText(lang, "Inspect", "Xem", "查看")}]]`);
  return {
    key: tie.target_id,
    title: tie.target_name,
    subtitle: `${humanizeSlug(tie.category)} · ${humanizeSlug(tie.label)}`,
    body_markup: parts.join(" · "),
    breakdown: null,
    wiki_slug: null,
  };
}

export interface TieCardProps {
  readonly tie: ExtendedTieRowDto;
  readonly playerId?: string | null;
  readonly isSelfSubject?: boolean;
  readonly subjectRealmIndex?: number | null;
  readonly subjectAge?: number | null;
  readonly subjectSectId?: string | null;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onVerb: (tie: ExtendedTieRowDto, verb: string) => void;
  readonly onCommand: (tie: ExtendedTieRowDto, cmd: Command) => void;
}

export function TieCard({
  tie,
  playerId = null,
  isSelfSubject = false,
  subjectRealmIndex = null,
  subjectAge = null,
  subjectSectId = null,
  lang,
  busy,
  onVerb,
  onCommand,
}: TieCardProps) {
  // Neutral age bracket (`30` = prime) when `target_age` is null (RC508-P2-41).
  const portrait = resolvePortraitUrl({
    person_id: tie.target_id,
    name: tie.target_name,
    age: tie.target_age ?? 30,
    realm_index: tie.target_realm_index,
    sect_id: null,
    sect_name: null,
  });
  const tieIcon = resolveTieIcon(tie.label || tie.category);
  const affinity = effectiveAffinity(tie);
  const affinityPct = Math.max(0, Math.min(100, (affinity + 100) / 2));
  const favourStrength = tie.debt_strength;
  const catLow = tie.category.toLowerCase();
  const lblLow = tie.label.toLowerCase();
  const isDaoLu = catLow.includes("dao_lu") || lblLow.includes("dao_lu") || lblLow.includes("spouse");
  const isSworn = catLow.includes("sworn") || lblLow.includes("ket_nghia") || lblLow.includes("sworn");
  const isDisciple =
    tie.is_disciple ||
    tie.role?.toLowerCase() === "disciple" ||
    lblLow.includes("disciple") ||
    lblLow.includes("do_nhi") ||
    catLow.includes("disciple");
  const allowMutatingVerbs = canMutateTieVerbs(isSelfSubject);
  const allowInteractVerbs = canInteractWithTieTarget(tie, isSelfSubject, playerId);
  const canAdoptDisciple = canAdoptTieDisciple(tie, isSelfSubject, subjectRealmIndex, subjectAge, subjectSectId);

  return (
    <article
      style={{
        ...PANEL_CARD_STYLE,
        borderColor: tie.pinned ? "var(--ttd-brass-bright)" : tie.feud_score > 0 ? "var(--ttd-cinnabar-light)" : "var(--ttd-parchment-border)",
      }}
      data-testid={`tie-card-${tie.tie_id}`}
      onMouseEnter={(ev: MouseEvent<HTMLElement>) => {
        const rect = ev.currentTarget.getBoundingClientRect();
        hoverWindowTooltip(tie.target_id, rect.left, rect.top, makeAffinityTooltip(tie, lang));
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
            style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }}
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
                {uiText(lang, "Pinned", "Ghim", "命定")}
              </span>
            )}
            {favourStrength > 0 && (
              <span style={{ color: "var(--ttd-ink-gilt)" }} data-testid={`tie-favour-${tie.tie_id}`}>
                {uiText(lang, "Favour", "Ân tình", "人情")}: {formatTieFavour(favourStrength)}
              </span>
            )}
            {tie.debt_lt > 0 && (
              <span style={{ color: "var(--ttd-ink-gilt)" }} data-testid={`tie-debt-${tie.tie_id}`}>
                {uiText(lang, "Debt", "Nợ", "债务")}: {formatLt(tie.debt_lt)}
              </span>
            )}
            {tie.feud_score > 0 && (
              <span style={{ color: "var(--ttd-cinnabar-light)", fontWeight: 700 }}>
                {uiText(lang, "Feud", "Thù", "仇怨")}: {formatNum(tie.feud_score, 0)}
              </span>
            )}
            {!tie.alive && (
              <span style={{ color: "var(--ttd-cinnabar-light)", fontWeight: 700 }}>
                {uiText(lang, "Deceased", "Đã mất", "已故")}
              </span>
            )}
          </div>
        </div>
      </div>

      <div style={{ display: "flex", flexDirection: "column", gap: 2 }}>
        <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
          <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Regard / Affinity", "Thiện cảm", "好感")}</span>
          <strong style={{ color: affinity >= 0 ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)" }}>
            {affinity >= 0 ? `+${formatNum(affinity, 0)}` : formatNum(affinity, 0)}
          </strong>
        </div>
        <div className="ttd-kit-bar-trough" style={{ height: 7 }}>
          <div
            style={{
              width: `${affinityPct.toFixed(0)}%`,
              height: "100%",
              backgroundColor: affinity >= 0 ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
            }}
          />
        </div>
      </div>

      <div style={FILTER_ROW_STYLE}>
        <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || !allowInteractVerbs} onClick={() => onVerb(tie, "talk")}>
          {uiText(lang, "Talk", "Đàm đạo", "交谈")}
        </button>
        <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || !allowInteractVerbs} onClick={() => onVerb(tie, "gift")}>
          {uiText(lang, "Gift", "Tặng lễ", "赠礼")}
        </button>
        <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || !allowInteractVerbs} onClick={() => onVerb(tie, "spar")}>
          {uiText(lang, "Spar", "Luận bàn", "切磋")}
        </button>
        {allowMutatingVerbs && isDaoLu && tie.alive && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={busy}
            data-testid={`btn-tie-coreside-${tie.target_id}`}
            onClick={() => onCommand(tie, { kind: "co_reside_dao_lu", target_id: tie.target_id, enable: !tie.co_residing })}
          >
            {tie.co_residing
              ? uiText(lang, "Separate", "Tách cư", "分居")
              : uiText(lang, "Co-Reside", "Đồng cư", "同居")}
          </button>
        )}
        {allowMutatingVerbs && isSworn && tie.alive && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={busy}
            data-testid={`btn-tie-sworn-help-${tie.target_id}`}
            onClick={() => onCommand(tie, { kind: "call_sworn_sibling_help", target_id: tie.target_id, reason: "combat" })}
          >
            {uiText(lang, "Call Help", "Cầu viện", "呼援")}
          </button>
        )}
        {allowMutatingVerbs && isDisciple && tie.alive && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={busy}
            data-testid={`btn-tie-errand-${tie.target_id}`}
            onClick={() => onCommand(tie, { kind: "dispatch_disciple_errand", disciple_id: tie.target_id, errand_kind: "gather" })}
          >
            {uiText(lang, "Errand", "Phái đi", "差遣")}
          </button>
        )}
        {canAdoptDisciple && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={busy}
            data-testid={`btn-tie-adopt-${tie.target_id}`}
            onClick={() => onCommand(tie, { kind: "adopt_disciple", person_id: tie.target_id })}
          >
            {uiText(lang, "Adopt Disciple", "Thu đồ đệ", "收徒")}
          </button>
        )}
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={{ marginLeft: "auto" }}
          onClick={() => navigateToWindow("character", tie.target_id)}
        >
          {uiText(lang, "Inspect", "Xem", "查看")}
        </button>
      </div>
    </article>
  );
}
