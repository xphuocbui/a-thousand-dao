/**
 * V1-cloned Relationship card for the Song-Ming Social Web (`REL-05..10`).
 *
 * Includes Dao Companion accent highlight, `52x67` realm-framed hero portrait vs `56x56`
 * soft portrait, `68x7` center-0 gauge, direction/inheritance/favour metadata, Giang Hồ
 * status badges & rich tooltips, Pin (`person_pin`), Visit (`person_travel`), and dimming.
 */

import { useEffect, useRef, useState, type CSSProperties } from "react";
import type { Command, TooltipView } from "@ttd/bridge-types";
import { playGameSfx } from "../../../audio/ui_cues.js";
import {
  EntityLink, formatLt, formatNum, formatRealm, humanizeSlug,
  navigateToWindow, realmApertureInsetStyle, resolvePortraitUrl,
  resolveTieIcon, uiText, type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps, useTooltipTrigger } from "../../tooltip/use_tooltip_trigger.js";
import { realmFrameOrnamentUrl } from "../character/portrait_resolver.js";
import { TieActionConfirm, type ConfirmedTieVerb } from "./TieActionConfirm.js";
import { TieGiangHoBadges, buildErrandTooltip, buildSwornHelpTooltip, buildVisitTooltip } from "./TieGiangHoRow.js";
import {
  DISCIPLE_ERRAND_KINDS, attitudeWord, canAdoptDiscipleAsChild, canAdoptTieDisciple,
  canInteractWithTieTarget, canMutateTieVerbs, clampTieFavour, classifyTieGroup,
  computeSearchDimOpacity, formatDirectionLabel, isHeroPortraitTie, resolveRealmCrestUrl,
  resolveTieKind, tieStrengthBand, type ExtendedTieRowDto, type TieGroup, type TieKind,
} from "./tie_logic.js";

export type { ExtendedTieRowDto };

/** Dispatches canonical gameplay SFX on successful social tie commands (`RC16-8C-P2-03`). */
export function playTieCommandSuccessSfx(cmd: Command): boolean {
  if (cmd.kind === "co_reside_dao_lu") return playGameSfx("sfx_dao_companion_guzheng");
  return false;
}

/** Formats dimensionless favour (`debt_strength`, 0..=100) cleanly without Linh Thạch currency suffix. */
export function formatTieFavour(debtStrength: number): string {
  return formatNum(clampTieFavour(debtStrength), 1);
}

export interface RelationshipFilterTab {
  readonly id: string; readonly en: string; readonly vi: string; readonly zh: string; readonly iconUrl: string;
}

export const RELATIONSHIP_FILTERS: readonly RelationshipFilterTab[] = [
  { id: "all", en: "All", vi: "Tất cả", zh: "全部", iconUrl: "/assets/icons/ui/win_relationships.png" },
  { id: "pinned", en: "Pinned", vi: "Ghim", zh: "命定", iconUrl: "/assets/icons/ui/status_star.png" },
  { id: "feud", en: "Feuds", vi: "Thù oán", zh: "宿怨", iconUrl: "/assets/icons/ui/tie_feud.png" },
  { id: "soft", en: "Soft ties and debts", vi: "Giao tình & Nợ", zh: "泛交与恩债", iconUrl: "/assets/icons/ui/tie_debt.png" },
  { id: "met", en: "Met, no tie", vi: "Từng gặp", zh: "一面之缘", iconUrl: "/assets/icons/ui/bubble_people.png" },
];

export function matchesTieFilter(tie: ExtendedTieRowDto, filter: string): boolean {
  if (filter === "all") return true;
  const group = classifyTieGroup(tie);
  if (filter === "pinned") return group === "pinned";
  if (filter === "feud" || filter === "enmity") return group === "feud";
  if (filter === "soft") return group === "soft";
  if (filter === "met") return false;
  const cat = tie.category.toLowerCase();
  const lbl = tie.label.toLowerCase();
  if (filter === "sworn") return cat.includes("sworn") || lbl.includes("ket_nghia") || lbl.includes("sworn");
  if (filter === "family") return cat.includes("family") || cat.includes("dao_lu") || lbl.includes("kin") || lbl.includes("dao_lu");
  if (filter === "su_do") return lbl.includes("su_do") || lbl.includes("master") || lbl.includes("disciple") || cat.includes("master") || cat.includes("disciple");
  if (filter === "friends") return lbl.includes("friend") || lbl.includes("companion") || lbl.includes("ban_huu");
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

function groupAccentVar(group: TieGroup, isDaoLu: boolean): string {
  if (isDaoLu && group !== "feud") return "var(--ttd-crimson-edge)";
  return group === "pinned" ? "var(--ttd-brass-bright)" : group === "feud" ? "var(--ttd-cinnabar)" : "var(--ttd-jade)";
}

function darkPillBgVar(tie: ExtendedTieRowDto, group: TieGroup): string {
  const hay = `${tie.category} ${tie.label}`.toLowerCase();
  if (group === "feud") return hay.includes("enmity") && tie.feud_score <= 0 ? "var(--ttd-codex-seen-bg)" : "var(--ttd-cinnabar)";
  if (hay.includes("debt") || tie.debt_lt > 0 || tie.debt_strength > 0) return "var(--ttd-brass-line)";
  return group === "pinned" ? "var(--ttd-hint-got-it)" : "var(--ttd-qi-pill-bg)";
}

function formatDualTieTitle(tie: ExtendedTieRowDto, kind: TieKind, lang: UiLang): string {
  switch (kind) {
    case "dao_lu": return uiText(lang, "Đạo Lữ (Dao Companion)", "Đạo Lữ", "道侣");
    case "sworn": return uiText(lang, "Kết Nghĩa (Sworn)", "Kết Nghĩa", "结义");
    case "master": return uiText(lang, "Sư Phụ (Master)", "Sư Phụ", "师父");
    case "disciple": return uiText(lang, "Đồ Nhi (Disciple)", "Đồ Nhi", "徒弟");
    case "feud": return uiText(lang, "Huyết Thù (Feud)", "Huyết Thù", "血仇");
    case "enmity": return uiText(lang, "Oán Thù (Enmity)", "Oán Thù", "仇怨");
    case "rival": return uiText(lang, "Địch Thủ (Rival)", "Địch Thủ", "宿敌");
    case "debt": return uiText(lang, "Ân Nợ (Debt)", "Ân Nợ", "恩债");
    case "kin": return uiText(lang, "Huyết Thống (Kin)", "Huyết Thống", "亲族");
    case "companion": return uiText(lang, "Đồng Hành (Companion)", "Đồng Hành", "同行");
    case "friend": return uiText(lang, "Bằng Hữu (Friend)", "Bằng Hữu", "挚友");
    case "other": return humanizeSlug(tie.label || tie.category);
  }
}

function makeAffinityTooltip(tie: ExtendedTieRowDto, lang: UiLang): TooltipView {
  const parts = [
    `${uiText(lang, "Affinity", "Thiện cảm", "好感")} ${formatNum(effectiveAffinity(tie), 1)}`,
    `${uiText(lang, "Feud", "Thù", "仇怨")} ${formatNum(tie.feud_score, 1)}`,
  ];
  if (tie.debt_strength > 0) parts.push(`${uiText(lang, "Favour", "Ân tình", "人情")} ${formatTieFavour(tie.debt_strength)}`);
  if (tie.debt_lt > 0) parts.push(`${uiText(lang, "Debt", "Nợ", "债务")} ${formatLt(tie.debt_lt)}`);
  if (tie.favour && tie.favour_call_seasons) {
    parts.push(uiText(lang, `Favour owed (${tie.favour}, call in ${tie.favour_call_seasons}s)`, `Nợ ân tình (${tie.favour}, đòi trong ${tie.favour_call_seasons} mùa)`, `欠下人情 (${tie.favour}, ${tie.favour_call_seasons} 季)`));
  }
  if (tie.favour_refuse_delta && tie.favour_cost_lt) {
    parts.push(uiText(lang, `Refusal: ${tie.favour_refuse_delta} / Pay: ${formatLt(tie.favour_cost_lt)}`, `Từ chối: ${tie.favour_refuse_delta} / Trả: ${formatLt(tie.favour_cost_lt)}`, `拒绝：${tie.favour_refuse_delta} / 偿付：${formatLt(tie.favour_cost_lt)}`));
  }
  if (tie.inherited) parts.push(uiText(lang, `Inherited${tie.cause ? `: ${tie.cause}` : ""}`, `Kế thừa${tie.cause ? `: ${tie.cause}` : ""}`, `承袭${tie.cause ? `：${tie.cause}` : ""}`));
  parts.push(`[[${tie.target_id}|${uiText(lang, "Inspect", "Xem", "查看")}]]`);
  return {
    key: tie.target_id, title: tie.target_name,
    subtitle: `${humanizeSlug(tie.category)} · ${humanizeSlug(tie.label)}`,
    body_markup: parts.join(" · "), breakdown: null, wiki_slug: null,
  };
}

const WOOD_BTN_STYLE: CSSProperties = { height: 26, padding: "2px 8px", gap: 4, fontSize: "var(--ttd-text-xs)" };
const HERO_SOCKET_STYLE: CSSProperties = { position: "relative", width: 52, height: 67, flexShrink: 0, borderRadius: 2, overflow: "hidden", backgroundColor: "var(--ttd-lacquer-deep)" };
const SOFT_SOCKET_STYLE: CSSProperties = { width: 56, height: 56, padding: 1, flexShrink: 0, borderRadius: 2, border: "2px solid var(--ttd-brass-dim)", backgroundColor: "var(--ttd-lacquer-deep)", overflow: "hidden" };
const SECT_BADGE_STYLE: CSSProperties = { display: "inline-flex", alignItems: "center", gap: 3, padding: "1px 5px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-well)", color: "var(--ttd-ink-dark)" };
const GAUGE_TRACK_STYLE: CSSProperties = { position: "relative", width: 68, height: 7, borderRadius: 1, backgroundColor: "var(--ttd-meter-trough)", border: "1px solid var(--ttd-brass-dim)", overflow: "hidden" };
const DEAD_PILL_STYLE: CSSProperties = { display: "inline-flex", alignItems: "center", gap: 3, padding: "0 5px", borderRadius: 2, backgroundColor: "var(--ttd-finder-fallen-bg)", color: "var(--ttd-gold-tab)", border: "1px solid var(--ttd-brass-dim)", fontSize: "var(--ttd-text-xs)", fontWeight: 600 };

export interface TieCardProps {
  readonly tie: ExtendedTieRowDto;
  readonly sectName?: string | null;
  readonly playerId?: string | null;
  /** Where the player stands; `null` while unknown. `tie.colocated` is relative to the subject instead. */
  readonly playerLocationId?: string | null;
  readonly isSelfSubject?: boolean;
  readonly subjectRealmIndex?: number | null;
  readonly subjectAge?: number | null;
  readonly subjectSectId?: string | null;
  readonly outlinerPinned?: boolean;
  readonly dimmed?: boolean;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onVerb: (tie: ExtendedTieRowDto, verb: string) => void;
  readonly onCommand: (tie: ExtendedTieRowDto, cmd: Command) => void;
  readonly onPin?: (personId: string) => void;
  /** Plans a journey to the target; it never spends the season by itself. */
  readonly onVisit?: (placeId: string, placeName: string | null) => void;
}

export function TieCard({
  tie, sectName = null, playerId = null, playerLocationId = null, isSelfSubject = false, subjectRealmIndex = null,
  subjectAge = null, subjectSectId = null, outlinerPinned = false, dimmed = false,
  lang, busy, onVerb, onCommand, onPin, onVisit,
}: TieCardProps) {
  const [errandKind, setErrandKind] = useState<string>("gather");
  const [armedVerb, setArmedVerb] = useState<ConfirmedTieVerb | null>(null);
  const giftBtnRef = useRef<HTMLButtonElement | null>(null);
  const sparBtnRef = useRef<HTMLButtonElement | null>(null);
  const cancelArmed = (): void => {
    const opener = armedVerb === "gift" ? giftBtnRef : sparBtnRef;
    setArmedVerb(null);
    queueMicrotask(() => opener.current?.focus({ preventScroll: true }));
  };
  const group = classifyTieGroup(tie);
  const kind = resolveTieKind(tie);
  const isDaoLu = kind === "dao_lu";
  const isSworn = kind === "sworn";
  const isDisciple = kind === "disciple";
  const accent = groupAccentVar(group, isDaoLu);
  const heroPortrait = isHeroPortraitTie(tie, group);
  const strength = tieStrengthBand(tie);
  const portrait = resolvePortraitUrl({
    person_id: tie.target_id, name: tie.target_name, age: tie.target_age ?? 30,
    realm_index: tie.target_realm_index, sect_id: tie.target_sect_id ?? null, sect_name: sectName,
    sex: tie.sex ?? null, portrait_path: tie.portrait_path ?? null,
  });
  const tieIcon = resolveTieIcon(kind === "other" ? tie.label || tie.category : kind === "sworn" ? "ket_nghia" : kind);
  const affinity = effectiveAffinity(tie);
  const halfFillPct = Math.min(50, Math.abs(affinity) / 2);
  const favourStrength = tie.debt_strength;
  const allowMutatingVerbs = canMutateTieVerbs(isSelfSubject);
  const allowInteractVerbs = canInteractWithTieTarget(tie, isSelfSubject, playerId);
  useEffect(() => {
    if (!allowInteractVerbs) setArmedVerb(null);
  }, [allowInteractVerbs]);
  const dirLabel = formatDirectionLabel(tie.direction, lang);
  const placeLabel = (tie.place_name ?? "").trim();
  const knownPlayerPlace = playerLocationId || null;
  const atPlayerLocation = knownPlayerPlace === null || isSelfSubject
    ? tie.colocated === true || (knownPlayerPlace !== null && tie.place_id === knownPlayerPlace)
    : tie.place_id === knownPlayerPlace;
  const canVisit = Boolean(tie.place_id && tie.alive && !atPlayerLocation && onVisit);
  const interactDisabledTip = !allowInteractVerbs
    ? !tie.alive
      ? uiText(lang, "Cannot interact with deceased cultivators.", "Không thể tương tác với tu sĩ đã mất.", "无法与已故修士交互。")
      : !isSelfSubject
        ? uiText(lang, "Switch to your own character to interact.", "Chuyển về nhân vật của bạn để tương tác.", "请切回主角后进行交互。")
        : uiText(lang, "Must be at the same location to interact.", "Cần ở cùng địa điểm để tương tác.", "须身处同一地点方可交互。")
    : undefined;
  const canAdoptDisciple = canAdoptTieDisciple(tie, isSelfSubject, subjectRealmIndex, subjectAge, subjectSectId);
  const canAdoptChild = canAdoptDiscipleAsChild(tie, isSelfSubject);
  const portraitFilter = tie.alive ? undefined : "grayscale(0.85)";
  const resolvedSectLabel = sectName?.trim() || uiText(lang, "Loose cultivator", "Tán tu", "散修");

  const cardTip = useTooltipTrigger<HTMLElement>({
    entityKey: tie.target_id,
    inlineFallback: makeAffinityTooltip(tie, lang),
    placement: "top-left",
  });
  const interactTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: `ui:tie:interact:${tie.tie_id}`,
    inlineFallback: interactDisabledTip !== undefined
      ? buildInlineTooltip(`ui:tie:interact:${tie.tie_id}`, uiText(lang, "Interaction unavailable", "Không thể tương tác", "无法交互"), interactDisabledTip)
      : undefined,
    disabled: interactDisabledTip === undefined,
  });

  return (
    <article
      tabIndex={0}
      data-dao-lu={isDaoLu ? "true" : undefined}
      data-tie-kind={kind}
      data-alive={tie.alive ? "true" : "false"}
      style={{
        display: "flex", flexDirection: "column", gap: 6, padding: "6px 8px", borderRadius: 3,
        backgroundColor: !tie.alive ? "var(--ttd-parchment-recess)" : isDaoLu ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-base)",
        border: `1px ${tie.alive ? "solid" : "dashed"} var(--ttd-parchment-border)`,
        borderLeft: `3px solid ${accent}`, borderBottom: `2px solid ${accent}`,
        boxShadow: isDaoLu ? "inset 0 0 0 1px var(--ttd-brass-bright)" : undefined,
        opacity: computeSearchDimOpacity(!dimmed, true),
        color: "var(--ttd-ink-dark)",
      }}
      data-testid={`tie-card-${tie.tie_id}`}
      {...cardTip}
    >
      <div style={{ display: "flex", gap: 8, alignItems: "flex-start" }}>
        {heroPortrait ? (
          <div style={HERO_SOCKET_STYLE}>
            <div style={realmApertureInsetStyle(tie.target_realm_index)}>
              <img src={portrait} alt={tie.target_name} style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block", filter: portraitFilter }} />
            </div>
            <img
              src={realmFrameOrnamentUrl(tie.target_realm_index)} alt="" aria-hidden="true"
              style={{ position: "absolute", inset: 0, width: "100%", height: "100%", objectFit: "contain", pointerEvents: "none", filter: group === "feud" ? "sepia(0.35) saturate(1.8) hue-rotate(-25deg)" : undefined }}
            />
          </div>
        ) : (
          <div style={SOFT_SOCKET_STYLE}>
            <img src={portrait} alt={tie.target_name} width={52} height={52} style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block", filter: portraitFilter }} />
          </div>
        )}

        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "flex-start", gap: 6 }}>
            <div style={{ display: "flex", alignItems: "center", gap: 5, minWidth: 0, flexWrap: "wrap" }}>
              <EntityLink entityKey={tie.target_id} label={tie.target_name} targetKind="character" style={{ fontWeight: 700, fontSize: "var(--ttd-text-small)" }} />
              {!tie.alive && (
                <span style={DEAD_PILL_STYLE} data-testid={`tie-deceased-${tie.tie_id}`}>
                  <img src="/assets/icons/ui/badge_memorial_tablet.png" alt="" aria-hidden="true" width={13} height={13} style={{ objectFit: "contain" }} />
                  {uiText(lang, "Deceased", "Đã mất", "已故")}
                </span>
              )}
            </div>

            <div style={{ display: "flex", flexDirection: "column", alignItems: "flex-end", gap: 2, flexShrink: 0 }}>
              <div style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", fontWeight: 700, fontVariantNumeric: "tabular-nums" }}>
                <img src={affinity >= 0 ? "/assets/ui/ornaments/seal_jade.png" : "/assets/ui/ornaments/seal_vermilion.png"} alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
                <span style={{ color: affinity >= 0 ? "var(--ttd-jade)" : "var(--ttd-cinnabar)" }}>
                  {attitudeWord(affinity, lang)} {affinity >= 0 ? `+${formatNum(affinity, 0)}` : formatNum(affinity, 0)}
                </span>
              </div>
              <div aria-hidden="true" style={GAUGE_TRACK_STYLE}>
                <span style={{ position: "absolute", left: "25%", top: 0, bottom: 0, width: 1, backgroundColor: "var(--ttd-kit-inset-brass-soft)" }} />
                <span style={{ position: "absolute", left: "75%", top: 0, bottom: 0, width: 1, backgroundColor: "var(--ttd-kit-inset-brass-soft)" }} />
                <span style={{ position: "absolute", top: 0, bottom: 0, ...(affinity >= 0 ? { left: "50%", width: `${halfFillPct.toFixed(1)}%`, backgroundColor: "var(--ttd-meter-good)" } : { right: "50%", width: `${halfFillPct.toFixed(1)}%`, backgroundColor: "var(--ttd-meter-bad)" }) }} />
                <span style={{ position: "absolute", left: "50%", top: 0, bottom: 0, width: 1, backgroundColor: "var(--ttd-brass-bright)" }} />
              </div>
            </div>
          </div>

          <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 3, fontWeight: 600 }}>
              <img src={resolveRealmCrestUrl(tie.target_realm_index)} alt="" aria-hidden="true" width={19} height={19} style={{ objectFit: "contain" }} />
              {formatRealm(tie.target_realm_index, lang)}
            </span>
            <span style={SECT_BADGE_STYLE}>
              <img src="/assets/icons/ui/win_sect.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {resolvedSectLabel}
            </span>
            {tie.alive && (
              <span
                data-testid={isSelfSubject && tie.alive && tie.colocated !== true ? `tie-remote-${tie.tie_id}` : undefined}
                style={{ display: "inline-flex", alignItems: "center", gap: 3, color: tie.colocated === true ? "var(--ttd-jade)" : "var(--ttd-ink-muted)", fontStyle: tie.colocated === true ? "normal" : "italic" }}
              >
                <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
                {tie.colocated === true
                  ? uiText(lang, "Here", "Tại đây", "同地")
                  : placeLabel.length > 0
                    ? `${placeLabel} (${uiText(lang, "away", "khác nơi", "异地")})`
                    : uiText(lang, "Away (different location)", "Khác nơi (khác địa điểm)", "异地（不在同处）")}
              </span>
            )}
          </div>

          <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 6 }}>
            <span
              style={{
                display: "inline-flex", alignItems: "center", gap: 5, padding: "2px 7px", borderRadius: 2,
                border: "1px solid var(--ttd-brass-bright)", backgroundColor: darkPillBgVar(tie, group),
                color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 600,
              }}
            >
              <img src={tieIcon} alt="" aria-hidden="true" width={18} height={18} style={{ objectFit: "contain", flexShrink: 0 }} />
              <span>{formatDualTieTitle(tie, kind, lang)} · {uiText(lang, strength.en, strength.vi, strength.zh)}</span>
              <span aria-hidden="true" style={{ display: "inline-flex", gap: 2, marginLeft: 2 }}>
                {[1, 2, 3].map((idx) => (
                  <span key={idx} style={{ width: 5, height: 5, display: "inline-block", borderRadius: 1, border: "1px solid var(--ttd-brass-dim)", backgroundColor: idx <= strength.strokes ? "var(--ttd-gold-underline)" : "var(--ttd-switch-track-off)" }} />
                ))}
              </span>
            </span>
            {dirLabel.length > 0 && <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{dirLabel}</span>}
            {tie.inherited && (
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-warn)", fontStyle: "italic" }}>
                {uiText(lang, `Inherited${tie.cause ? `: ${tie.cause}` : ""}`, `Kế thừa${tie.cause ? `: ${tie.cause}` : ""}`, `承袭${tie.cause ? `：${tie.cause}` : ""}`)}
              </span>
            )}
          </div>

          <TieGiangHoBadges tie={tie} isDaoLu={isDaoLu} isFeud={group === "feud"} lang={lang} />

          <div style={{ display: "flex", flexWrap: "wrap", gap: 8, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
            {tie.pinned && <span style={{ color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>{uiText(lang, "Pinned · does not fade", "Ghim · không phai nhạt", "命定 · 永不淡去")}</span>}
            {favourStrength > 0 && <span style={{ color: "var(--ttd-ink-gilt)" }} data-testid={`tie-favour-${tie.tie_id}`}>{uiText(lang, "Favour", "Ân tình", "人情")}: {formatTieFavour(favourStrength)}</span>}
            {tie.favour && <span style={{ color: "var(--ttd-ink-gilt)" }}>{uiText(lang, `Favour owed: ${tie.favour}`, `Nợ ân tình: ${tie.favour}`, `欠人情：${tie.favour}`)}</span>}
            {tie.debt_lt > 0 && <span style={{ color: "var(--ttd-ink-gilt)" }} data-testid={`tie-debt-${tie.tie_id}`}>{uiText(lang, "Debt", "Nợ", "债务")}: {formatLt(tie.debt_lt)}</span>}
            {tie.feud_score > 0 && <span style={{ color: "var(--ttd-cinnabar)", fontWeight: 700 }}>{uiText(lang, "Feud", "Thù", "仇怨")}: {formatNum(tie.feud_score, 0)}</span>}
          </div>
        </div>
      </div>

      {armedVerb !== null && (
        <TieActionConfirm
          verb={armedVerb} targetId={tie.target_id} targetName={tie.target_name} lang={lang} busy={busy || !allowInteractVerbs}
          onCancel={cancelArmed}
          onConfirm={() => { setArmedVerb(null); onVerb(tie, armedVerb); }}
        />
      )}

      <div style={{ display: "flex", flexWrap: "wrap", justifyContent: "flex-end", alignItems: "center", gap: 4 }}>
        <span style={{ display: "inline-flex" }} {...interactTip}>
          <button type="button" className="ttd-wood-btn" style={WOOD_BTN_STYLE} disabled={busy || !allowInteractVerbs} data-testid={`btn-tie-talk-${tie.target_id}`} onClick={() => { setArmedVerb(null); onVerb(tie, "talk"); }}>
            <img src="/assets/icons/ui/bubble_people.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
            {uiText(lang, "Talk", "Đàm đạo", "交谈")}
          </button>
        </span>
        <span style={{ display: "inline-flex" }} {...interactTip}>
          <button ref={giftBtnRef} type="button" className="ttd-wood-btn" style={WOOD_BTN_STYLE} disabled={busy || !allowInteractVerbs} aria-expanded={armedVerb === "gift"} data-testid={`btn-tie-gift-${tie.target_id}`} onClick={() => setArmedVerb("gift")}>
            <img src="/assets/icons/ui/tie_debt.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
            {uiText(lang, "Gift", "Tặng lễ", "赠礼")}
          </button>
        </span>
        <span style={{ display: "inline-flex" }} {...interactTip}>
          <button ref={sparBtnRef} type="button" className="ttd-wood-btn" style={WOOD_BTN_STYLE} disabled={busy || !allowInteractVerbs} aria-expanded={armedVerb === "spar"} data-testid={`btn-tie-spar-${tie.target_id}`} onClick={() => setArmedVerb("spar")}>
            <img src="/assets/icons/ui/badge_cat_duel.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
            {uiText(lang, "Spar", "Luận bàn", "切磋")}
          </button>
        </span>
        {allowMutatingVerbs && isDaoLu && tie.alive && (
          <button type="button" className="ttd-wood-btn" style={WOOD_BTN_STYLE} disabled={busy} data-testid={`btn-tie-coreside-${tie.target_id}`} onClick={() => onCommand(tie, { kind: "co_reside_dao_lu", target_id: tie.target_id, enable: !tie.co_residing })}>
            <img src="/assets/icons/ui/tie_dao_lu.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
            {tie.co_residing ? uiText(lang, "Separate", "Tách cư", "分居") : uiText(lang, "Co-Reside", "Đồng cư", "同居")}
          </button>
        )}
        {allowMutatingVerbs && isSworn && tie.alive && (
          <span style={{ display: "inline-flex" }} {...createTooltipTriggerProps<HTMLSpanElement>({ entityKey: `ui:rel:help:${tie.tie_id}`, inlineFallback: buildSwornHelpTooltip(tie, lang) })}>
            <button type="button" className="ttd-wood-btn" style={WOOD_BTN_STYLE} disabled={busy || tie.can_call_help === false} data-testid={`btn-tie-sworn-help-${tie.target_id}`} onClick={() => onCommand(tie, { kind: "call_sworn_sibling_help", target_id: tie.target_id, reason: "combat" })}>
              <img src="/assets/icons/ui/tie_ket_nghia.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, "Call Help", "Cầu viện", "呼援")}
            </button>
          </span>
        )}
        {allowMutatingVerbs && isDisciple && tie.alive && (
          <>
            <select
              className="ttd-input" value={errandKind} disabled={busy}
              aria-label={uiText(lang, "Disciple errand", "Việc phái đệ tử", "弟子差遣")}
              data-testid={`tie-errand-kind-${tie.target_id}`}
              style={{ flex: "none", width: 106, height: 26, fontSize: "var(--ttd-text-xs)", padding: "2px 4px" }}
              onChange={(ev) => setErrandKind(ev.currentTarget.value)}
            >
              {DISCIPLE_ERRAND_KINDS.map((kind) => <option key={kind.id} value={kind.id}>{uiText(lang, kind.en, kind.vi, kind.zh)}</option>)}
            </select>
            <span style={{ display: "inline-flex" }} {...createTooltipTriggerProps<HTMLSpanElement>({ entityKey: `ui:rel:errand:${tie.tie_id}`, inlineFallback: buildErrandTooltip(tie, lang) })}>
              <button type="button" className="ttd-wood-btn" style={WOOD_BTN_STYLE} disabled={busy || tie.errand_eligible === false} data-testid={`btn-tie-errand-${tie.target_id}`} onClick={() => onCommand(tie, { kind: "dispatch_disciple_errand", disciple_id: tie.target_id, errand_kind: errandKind })}>
                <img src="/assets/icons/ui/tie_disciple.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
                {uiText(lang, "Errand", "Phái đi", "差遣")}
              </button>
            </span>
          </>
        )}
        {canAdoptChild && (
          <button type="button" className="ttd-wood-btn" style={WOOD_BTN_STYLE} disabled={busy} data-testid={`btn-tie-adopt-child-${tie.target_id}`} onClick={() => onCommand(tie, { kind: "adopt_disciple_as_child", person_id: tie.target_id })}>
            <img src="/assets/icons/ui/tie_kin.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
            {uiText(lang, "Adopt as Child", "Nhận làm con", "收为义子")}
          </button>
        )}
        {canAdoptDisciple && (
          <button type="button" className="ttd-wood-btn" style={WOOD_BTN_STYLE} disabled={busy} data-testid={`btn-tie-adopt-${tie.target_id}`} onClick={() => onCommand(tie, { kind: "adopt_disciple", person_id: tie.target_id })}>
            <img src="/assets/icons/ui/tie_master.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
            {uiText(lang, "Adopt Disciple", "Thu đồ đệ", "收徒")}
          </button>
        )}
        {onPin && (
          <button type="button" className="ttd-wood-btn" style={WOOD_BTN_STYLE} disabled={busy} data-testid={`btn-tie-pin-${tie.target_id}`} onClick={() => onPin(tie.target_id)}>
            <img src="/assets/icons/ui/status_star.png" alt="" aria-hidden="true" width={13} height={13} style={{ objectFit: "contain" }} />
            {outlinerPinned ? uiText(lang, "Unpin", "Bỏ ghim", "取消置顶") : uiText(lang, "Pin", "Ghim", "置顶")}
          </button>
        )}
        {canVisit && (
          <span style={{ display: "inline-flex" }} {...createTooltipTriggerProps<HTMLSpanElement>({ entityKey: `ui:rel:visit:${tie.tie_id}`, inlineFallback: buildVisitTooltip(tie.tie_id, tie.target_name, lang) })}>
            <button type="button" className="ttd-wood-btn" style={WOOD_BTN_STYLE} disabled={busy} data-testid={`btn-tie-visit-${tie.target_id}`} onClick={() => onVisit?.(tie.place_id!, placeLabel.length > 0 ? placeLabel : null)}>
              <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={13} height={13} style={{ objectFit: "contain" }} />
              {uiText(lang, "Visit", "Tới thăm", "拜访")}
            </button>
          </span>
        )}
        <button type="button" className="ttd-wood-btn" style={WOOD_BTN_STYLE} onClick={() => navigateToWindow("character", tie.target_id)}>
          <img src="/assets/icons/ui/win_character.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
          {uiText(lang, "Inspect", "Xem", "查看")}
        </button>
      </div>
    </article>
  );
}
