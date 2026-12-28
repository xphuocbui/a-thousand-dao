/**
 * v1-framed Quest Journal & Commission Board cards (`quests_window.gd:700-1508`).
 */

import { useState } from "react";
import {
  FILTER_ROW_STYLE,
  RichMarkupText,
  SpiritStoneAmount,
  formatSeason,
  humanizeSlug,
  navigateToWindow,
  resolveItemIcon,
  resolvePlaceArt,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  SEASONS_PER_YEAR,
  buildBudgetBreakdownText,
  computeQuestSlack,
  type ExtendedQuestBoardSlotDto,
  type ExtendedQuestSummaryDto,
} from "./quest_types_helpers.js";

export { SEASONS_PER_YEAR, type ExtendedQuestBoardSlotDto };

function stageProgressPct(quest: ExtendedQuestSummaryDto): number {
  if (typeof quest.progress_pct === "number" && Number.isFinite(quest.progress_pct)) return Math.max(0, Math.min(100, quest.progress_pct));
  const s = quest.status.toLowerCase();
  if (["completed", "done", "delivered", "finished", "ready", "turn_in"].includes(s)) return 100;
  const numMatch = /(\d+)\s*\/\s*(\d+)/.exec(quest.stage);
  if (numMatch !== null) {
    const cur = Number.parseInt(numMatch[1] ?? "0", 10);
    const max = Number.parseInt(numMatch[2] ?? "1", 10);
    if (max > 0) return Math.max(0, Math.min(100, (cur / max) * 100));
  }
  if (typeof quest.total_stages === "number" && quest.total_stages > 0) {
    const curStage = Number.parseInt(quest.stage, 10);
    if (Number.isFinite(curStage) && curStage >= 0) return Math.max(0, Math.min(100, (curStage / quest.total_stages) * 100));
  }
  return 0;
}

function formatBoardLabel(offer: ExtendedQuestBoardSlotDto, lang: UiLang): string {
  if (offer.board_name !== undefined && offer.board_name.trim().length > 0) return offer.board_name.trim();
  const base = (offer.board_id.trim().split(":")[0] ?? offer.board_id).trim();
  if (/^s\d+$/i.test(base)) return uiText(lang, `Sect Board (${base.toUpperCase()})`, `Bảng Tông (${base.toUpperCase()})`, `宗门榜（${base.toUpperCase()}）`);
  if (/^l\d+$/i.test(base)) return uiText(lang, `Local Board (${base.toUpperCase()})`, `Bảng Địa Phương (${base.toUpperCase()})`, `地方榜（${base.toUpperCase()}）`);
  if (/^v\d+$/i.test(base)) return uiText(lang, `Province Board (${base.toUpperCase()})`, `Bảng Châu (${base.toUpperCase()})`, `州府榜（${base.toUpperCase()}）`);
  return humanizeSlug(offer.board_id.trim());
}

const isFailedStatus = (s: string) => ["failed", "expired", "abandoned"].includes(s.toLowerCase());
const isCompletedStatus = (s: string) => ["completed", "done", "delivered", "finished"].includes(s.toLowerCase());

function formatDeadline(absSeason: number, lang: UiLang): string {
  const year = Math.floor(absSeason / SEASONS_PER_YEAR);
  const season = ((absSeason % SEASONS_PER_YEAR) + SEASONS_PER_YEAR) % SEASONS_PER_YEAR;
  return `Y${year} ${formatSeason(season, lang)}`;
}

export function resolveQuestStepAction(quest: Pick<ExtendedQuestSummaryDto, "current_stage_kind">): "mission" | "stage" {
  return (quest.current_stage_kind ?? "").trim().toLowerCase() === "mission" ? "mission" : "stage";
}

export interface ActiveQuestCardProps {
  readonly quest: ExtendedQuestSummaryDto;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly currentAbsSeason?: number | null;
  readonly playerLoc?: string | null;
  readonly onAdvance?: (questId: string) => void;
  readonly onMission?: (questId: string) => void;
  readonly onTravel?: (placeId: string) => void;
  readonly onDeliver: (questId: string) => void;
  readonly onAbandon: (questId: string) => void;
}

export function ActiveQuestCard({
  quest, lang, busy, currentAbsSeason = null, playerLoc = null,
  onAdvance, onMission, onTravel, onDeliver, onAbandon,
}: ActiveQuestCardProps) {
  const [confirmAbandon, setConfirmAbandon] = useState(false);
  const pct = stageProgressPct(quest);
  const statusLow = quest.status.toLowerCase();
  const isOrphaned = statusLow === "orphaned";
  const failed = isFailedStatus(quest.status);
  const completed = isCompletedStatus(quest.status);
  const archived = completed || failed;
  const stageKind = (quest.current_stage_kind ?? "").trim().toLowerCase();
  const isMissionStage = resolveQuestStepAction(quest) === "mission";
  const isDeliverStage = stageKind === "deliver" || stageKind === "turn_in";
  const slackInfo = computeQuestSlack(quest.deadline_season, currentAbsSeason, quest.travel_seasons);
  const urgent = !archived && (slackInfo.state === "tight" || slackInfo.state === "unreachable" || isOrphaned);
  const placeFromObj = /\[\[(l\d+)(?:\||\]\])/i.exec(quest.objective)?.[1] ?? null;
  const provFromObj = /\[\[(v\d+)(?:\||\]\])/i.exec(quest.objective)?.[1] ?? null;
  const targetPlaceId = quest.target_place_id ?? placeFromObj;
  const targetProvinceId = quest.target_province_id ?? provFromObj;
  const isOnSite = typeof quest.on_site === "boolean" ? quest.on_site : (targetPlaceId === null || playerLoc === null || targetPlaceId === playerLoc);
  const offSiteFieldBlocked = isMissionStage && !isOnSite;

  const questCardTip = createTooltipTriggerProps<HTMLElement>({
    entityKey: `ui:quest:${quest.quest_id}`,
    inlineFallback: buildInlineTooltip(
      `ui:quest:${quest.quest_id}`, quest.title,
      `${uiText(lang, "Stage", "Giai đoạn", "阶段")} ${quest.stage} · ${humanizeSlug(quest.status)} (${pct.toFixed(0)}%)`,
      quest.deadline_season !== null ? `${uiText(lang, "Due", "Hạn", "截止")}: ${formatDeadline(quest.deadline_season, lang)}` : null,
    ),
  });

  return (
    <article className={`ttd-quest-card${failed || urgent ? " ttd-quest-card-urgent" : ""}`} data-testid={`quest-card-${quest.quest_id}`} tabIndex={0} {...questCardTip}>
      <div className="ttd-quest-card-watermark" aria-hidden="true" />
      <div style={{ display: "flex", gap: 9, alignItems: "flex-start", position: "relative" }}>
        <div className="ttd-quest-socket">
          <img
            src={targetPlaceId ? resolvePlaceArt(targetPlaceId, quest.title, null) : "/assets/icons/ui/win_quests.png"}
            alt={quest.title}
            style={targetPlaceId ? { width: "100%", height: "100%", objectFit: "cover", display: "block" } : { width: 30, height: 30, objectFit: "contain", display: "block" }}
          />
        </div>
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "flex-start", gap: 6, flexWrap: "wrap" }}>
            <strong style={{ color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-small)" }}>{quest.title}</strong>
            <div style={{ display: "inline-flex", alignItems: "center", gap: 4, flexWrap: "wrap" }}>
              {isOrphaned && <span className="ttd-quest-pill ttd-quest-pill-urgent" data-testid={`quest-orphaned-${quest.quest_id}`}>{uiText(lang, "Orphaned", "Khuyết chủ", "无主")}</span>}
              {targetPlaceId !== null && (
                <span className={`ttd-quest-pill${isOnSite ? " ttd-quest-pill-done" : ""}`} data-testid={`quest-presence-${quest.quest_id}`}>
                  {isOnSite ? uiText(lang, "On-site", "Tại chỗ", "在场") : uiText(lang, "Remote", "Ở xa", "异地")}
                </span>
              )}
              {typeof quest.renown_bonus === "number" && quest.renown_bonus > 0 && <span className="ttd-quest-pill">+{quest.renown_bonus} {uiText(lang, "Renown", "Danh vọng", "声望")}</span>}
              {typeof quest.sect_contrib_bonus === "number" && quest.sect_contrib_bonus > 0 && <span className="ttd-quest-pill">+{quest.sect_contrib_bonus} {uiText(lang, "Contrib", "Cống hiến", "贡献")}</span>}
              <span className="ttd-quest-pill">
                <img src="/assets/icons/ui/badge_star_dao.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
                {uiText(lang, "Stage", "Giai đoạn", "阶段")} {quest.stage}{typeof quest.total_stages === "number" && quest.total_stages > 0 && !quest.stage.includes("/") ? `/${quest.total_stages}` : ""}
              </span>
              <span className={failed || urgent ? "ttd-quest-pill ttd-quest-pill-urgent" : completed ? "ttd-quest-pill ttd-quest-pill-done" : "ttd-quest-pill"}>{humanizeSlug(quest.status)}</span>
            </div>
          </div>

          <div className="ttd-quest-stage-well">
            {quest.objective.length > 0 && <div style={{ color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-compact)", lineHeight: 1.4 }}><RichMarkupText markup={quest.objective} /></div>}
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
              <span>{uiText(lang, "Progress", "Tiến độ", "进度")}: <strong style={{ color: "var(--ttd-ink-dark)" }}>{pct.toFixed(0)}%</strong></span>
              {quest.deadline_season !== null && (
                <span style={{ display: "inline-flex", alignItems: "center", gap: 4, color: urgent ? "var(--ttd-cinnabar-light)" : "var(--ttd-ink-gilt)", fontWeight: 700 }}>
                  <img src="/assets/icons/ui/badge_warn_brass.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
                  {uiText(lang, "Due", "Hạn", "截止")}: {formatDeadline(quest.deadline_season, lang)}
                  {slackInfo.state === "unreachable" && <span data-testid={`quest-unreachable-${quest.quest_id}`}>({uiText(lang, "Unreachable", "Không kịp", "难以赶上")})</span>}
                </span>
              )}
            </div>
            <div className="ttd-quest-gauge">
              <div className={failed || urgent ? "ttd-quest-gauge-fill ttd-quest-gauge-fill-urgent" : completed ? "ttd-quest-gauge-fill ttd-quest-gauge-fill-done" : "ttd-quest-gauge-fill"} style={{ width: `${pct.toFixed(0)}%` }} />
            </div>
            {(quest.later_stages?.length ?? 0) > 0 && (
              <div style={{ display: "flex", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                <strong>{uiText(lang, "Later:", "Sau đó:", "后续：")}</strong>
                {quest.later_stages!.map((st, idx) => <span key={idx}>{st.title ?? st.objective ?? `${uiText(lang, "Stage", "Bước", "阶段")} ${st.index ?? idx + 2}`}</span>)}
              </div>
            )}
          </div>
        </div>
      </div>

      {!archived && (
        <div style={{ ...FILTER_ROW_STYLE, position: "relative" }}>
          {isMissionStage && onMission !== undefined ? (
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={busy || offSiteFieldBlocked}
              title={offSiteFieldBlocked ? uiText(lang, "Travel to the quest site first to perform this field mission.", "Hãy di chuyển tới địa điểm nhiệm vụ để thực hiện.", "请先前往目标地点再执行外勤。") : uiText(lang, "Spend 1 season working this mission stage.", "Tốn 1 mùa để thực hiện giai đoạn nhiệm vụ này.", "消耗 1 季执行此任务阶段。")}
              data-testid={`btn-quest-mission-${quest.quest_id}`}
              onClick={() => onMission(quest.quest_id)}
            >
              {uiText(lang, "Work Mission (1 season)", "Làm nhiệm vụ (1 mùa)", "执行任务 (1季)")}
            </button>
          ) : onAdvance !== undefined ? (
            <button type="button" className="ttd-wood-btn" disabled={busy || isDeliverStage} data-testid={`btn-quest-stage-${quest.quest_id}`} onClick={() => onAdvance(quest.quest_id)}>
              {uiText(lang, "Advance", "Tiến độ", "推进")}
            </button>
          ) : null}
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy} data-testid={`btn-quest-deliver-${quest.quest_id}`} onClick={() => onDeliver(quest.quest_id)}>
            <img src="/assets/icons/ui/badge_verdict_yes.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ marginRight: 3 }} />
            {uiText(lang, "Deliver", "Giao nộp", "交付")}
          </button>
          {targetPlaceId !== null && !isOnSite && onTravel !== undefined && (
            <button type="button" className="ttd-wood-btn" disabled={busy} data-testid={`btn-quest-travel-${quest.quest_id}`} onClick={() => onTravel(targetPlaceId)}>
              {uiText(lang, "Travel", "Di chuyển", "前往")}
            </button>
          )}
          <button
            type="button" className="ttd-wood-btn" disabled={targetPlaceId === null && targetProvinceId === null}
            onClick={() => { if (targetPlaceId !== null) navigateToWindow("places", targetPlaceId); else if (targetProvinceId !== null) navigateToWindow("provinces", targetProvinceId); }}
          >
            <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
            {uiText(lang, "Locate", "Vị trí", "定位")}
          </button>
          {isOrphaned ? (
            <button type="button" className="ttd-quest-abandon-btn" disabled={busy} data-testid={`btn-quest-drop-${quest.quest_id}`} onClick={() => onAbandon(quest.quest_id)}>
              {uiText(lang, "Drop", "Bỏ", "舍弃")}
            </button>
          ) : confirmAbandon ? (
            <>
              <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy} data-testid={`btn-quest-confirm-abandon-${quest.quest_id}`} onClick={() => { setConfirmAbandon(false); onAbandon(quest.quest_id); }} style={{ marginLeft: "auto" }}>
                {uiText(lang, "Confirm Abandon", "Xác nhận hủy", "确认放弃")}
              </button>
              <button type="button" className="ttd-wood-btn" disabled={busy} onClick={() => setConfirmAbandon(false)}>{uiText(lang, "Cancel", "Giữ lại", "取消")}</button>
            </>
          ) : (
            <button type="button" className="ttd-quest-abandon-btn" disabled={busy} data-testid={`btn-quest-abandon-${quest.quest_id}`} onClick={() => setConfirmAbandon(true)}>
              {uiText(lang, "Abandon", "Hủy", "放弃")}
            </button>
          )}
        </div>
      )}
    </article>
  );
}

export interface QuestBoardCardProps {
  readonly offer: ExtendedQuestBoardSlotDto;
  readonly isLocal: boolean;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly currentAbsSeason?: number | null;
  readonly onAccept: (offerId: string) => void;
  readonly onDecline?: (offerId: string) => void;
}

export function QuestBoardCard({
  offer, isLocal, lang, busy, currentAbsSeason = null, onAccept, onDecline,
}: QuestBoardCardProps) {
  const rewardIcon = resolveItemIcon(offer.kind, offer.kind, null, offer.reward_lt >= 300 ? 3 : 1);
  const boardLabel = formatBoardLabel(offer, lang);
  const boardTarget = offer.board_id.split(":")[0] ?? offer.board_id;
  const canLocateBoard = /^(?:s|l|v)\d+$/i.test(boardTarget);
  const slack = computeQuestSlack(offer.deadline_season, currentAbsSeason, offer.travel_seasons);

  const offerTip = createTooltipTriggerProps<HTMLElement>({
    entityKey: `ui:quest-offer:${offer.board_id}:${offer.offer_id}`,
    inlineFallback: buildInlineTooltip(
      `ui:quest-offer:${offer.board_id}:${offer.offer_id}`,
      offer.title,
      `${humanizeSlug(offer.kind)} · ${boardLabel}\n${buildBudgetBreakdownText(offer, lang)}`,
      isLocal ? uiText(lang, "Available here", "Có thể nhận tại đây", "可在本地接取") : uiText(lang, "Remote board", "Bảng ở xa", "异地榜单"),
    ),
  });

  return (
    <article className="ttd-quest-card" data-testid={`quest-offer-${offer.board_id}-${offer.offer_id}`} tabIndex={0} {...offerTip}>
      <div className="ttd-quest-card-watermark" aria-hidden="true" />
      <div style={{ display: "flex", alignItems: "flex-start", gap: 9, position: "relative" }}>
        <span className="ttd-quest-socket">
          <img src={rewardIcon} alt={offer.kind} width={34} height={34} decoding="sync" style={{ width: 34, height: 34, objectFit: "contain" }} />
        </span>

        <div style={{ minWidth: 0, flex: 1, display: "flex", flexDirection: "column", gap: 5 }}>
          <div style={{ display: "flex", alignItems: "flex-start", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>{offer.title}</strong>
            <span className="ttd-quest-reward-pill" title={buildBudgetBreakdownText(offer, lang)}>
              <SpiritStoneAmount amount={offer.reward_lt} size={14} />
            </span>
          </div>

          <div className="ttd-quest-stage-well">
            <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              <span className="ttd-quest-pill">{humanizeSlug(offer.kind)}</span>
              <span style={{ display: "inline-flex", alignItems: "center", gap: 4, color: "var(--ttd-ink-dark)" }}>
                <img src={offer.board_id.startsWith("s") ? "/assets/icons/ui/bubble_sect.png" : "/assets/icons/ui/win_places.png"} alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
                {boardLabel}
              </span>
              {!isLocal && <span className="ttd-quest-pill">{uiText(lang, "Remote", "Ở xa", "异地")}</span>}
              {slack.state === "unreachable" ? (
                <span className="ttd-quest-pill ttd-quest-pill-urgent" data-testid={`offer-unreachable-${offer.offer_id}`}>{uiText(lang, "Unreachable deadline", "Không kịp đường", "鞭长莫及")}</span>
              ) : slack.slack !== null ? (
                <span className={`ttd-quest-pill${slack.state === "tight" ? " ttd-quest-pill-urgent" : ""}`} data-testid={`offer-slack-${offer.offer_id}`}>
                  {uiText(lang, `Slack: ${slack.slack}s`, `Dư: ${slack.slack}m`, `余量: ${slack.slack}季`)}
                </span>
              ) : null}
              {offer.adversary_name && <span className="ttd-quest-pill">{uiText(lang, "Rival", "Đối thủ", "对手")}: {offer.adversary_name}</span>}
              {typeof offer.renown_bonus === "number" && offer.renown_bonus > 0 && <span className="ttd-quest-pill">+{offer.renown_bonus} {uiText(lang, "Renown", "Danh vọng", "声望")}</span>}
              {typeof offer.sect_contrib_bonus === "number" && offer.sect_contrib_bonus > 0 && <span className="ttd-quest-pill">+{offer.sect_contrib_bonus} {uiText(lang, "Contrib", "Cống hiến", "贡献")}</span>}
            </div>
            {(offer.source_fact || offer.stake_text || offer.offer_text) && (
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)", display: "flex", flexDirection: "column", gap: 2 }}>
                {offer.source_fact && <span><strong>{uiText(lang, "Source:", "Nguồn tin:", "起因：")}</strong> {offer.source_fact}</span>}
                {offer.stake_text && <span><strong>{uiText(lang, "Stakes:", "Hệ quả:", "利害：")}</strong> {offer.stake_text}</span>}
                {offer.offer_text && <span style={{ fontStyle: "italic" }}>{offer.offer_text}</span>}
              </div>
            )}
            {offer.stage1_detail && (
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)", borderTop: "1px solid var(--ttd-parchment-border)", paddingTop: 3 }}>
                <strong>{uiText(lang, "Stage 1:", "Bước 1:", "阶段一：")}</strong> {offer.stage1_detail}
              </div>
            )}
            {(offer.later_stages?.length ?? 0) > 0 && (
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                <strong>{uiText(lang, "Later stages:", "Các bước sau:", "后续阶段：")}</strong> {offer.later_stages!.map((s) => s.title ?? s.objective).filter(Boolean).join(" → ")}
              </div>
            )}
            {(offer.world_outcomes?.length ?? 0) > 0 && (
              <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 4, marginTop: 2 }}>
                {offer.world_outcomes!.map((wo, idx) => (
                  <div key={idx} style={{ fontSize: "var(--ttd-text-xs)", color: wo.tone === "pos" ? "var(--ttd-delta-pos)" : wo.tone === "neg" ? "var(--ttd-delta-neg)" : "var(--ttd-ink-dark)" }}>
                    <strong>{wo.label}:</strong> {wo.value}
                  </div>
                ))}
              </div>
            )}
            {offer.lasting_gain_notice && (
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>{offer.lasting_gain_notice}</div>
            )}
          </div>

          <div style={FILTER_ROW_STYLE}>
            {isLocal ? (
              <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy} data-testid={`btn-quest-accept-${offer.offer_id}`} onClick={() => onAccept(offer.offer_id)}>
                <img src="/assets/ui/ornaments/seal_jade.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ marginRight: 3 }} />
                {uiText(lang, "Accept", "Nhận", "接取")}
              </button>
            ) : canLocateBoard ? (
              <button type="button" className="ttd-wood-btn" data-testid={`btn-quest-locate-board-${offer.offer_id}`} onClick={() => { if (/^s\d+$/i.test(boardTarget)) navigateToWindow("sect", boardTarget); else if (/^l\d+$/i.test(boardTarget)) navigateToWindow("places", boardTarget); else if (/^v\d+$/i.test(boardTarget)) navigateToWindow("provinces", boardTarget); }}>
                <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
                {uiText(lang, "Visit Board", "Tới bảng", "前往榜单")}
              </button>
            ) : null}
            {onDecline !== undefined && (
              <button type="button" className="ttd-quest-abandon-btn" disabled={busy} data-testid={`btn-quest-decline-${offer.offer_id}`} onClick={() => onDecline(offer.offer_id)}>
                {uiText(lang, "Decline", "Từ chối", "婉拒")}
              </button>
            )}
          </div>
        </div>
      </div>
    </article>
  );
}
