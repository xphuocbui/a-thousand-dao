/**
 * Extracted Sect confirmation dialog (Leave on Good Terms + Desert), Diplomacy tab
 * (War Weariness / Compact Breach gauges, Vassal loyalty bars, Rival Strength vs You
 * preview, `ThienXuOutmatchedBanner`), and leadership/atonement actions.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useRef, useState } from "react";
import type { SectView, SectWarDto } from "@ttd/bridge-types";
import { playGameSfx } from "../../../audio/ui_cues.js";
import { RosewoodModalFrame } from "../../components/RosewoodModalFrame.js";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  EntityLink,
  diplomacyColorVar,
  dispatchWindowCommand,
  formatNum,
  humanizeSlug,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { isStrictElderRank, trSect } from "./sect_helpers.js";
import {
  SECT_HEAD_CLAIM_MIN_CONTRIB,
  SECT_HEAD_CLAIM_MIN_STANDING,
  attachTreasuryCopay,
  evaluateSectHeadClaimGate,
  type SectHeadClaimReason,
} from "./sect_gates.js";
import {
  SectPoliticsGauges,
  SectRivalStrengthPreview,
  ThienXuOutmatchedBanner,
} from "./SectDiplomacyStatus.js";
import { SectDiplomacySummary } from "./SectDiplomacySummary.js";
import { isCopayActive } from "./sect_contracts.js";

/** Dispatches the sect rank bell cue on successful sect promotion or succession (`RC16-8C-P2-03`). */
export function playSectRankBellSfx(): boolean {
  return playGameSfx("sfx_sect_rank_bell");
}

export interface SectLeaveConfirmDialogProps {
  readonly sectName: string;
  readonly currentStanding?: number | null;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onCancel: () => void;
  readonly onConfirm: (desert: boolean) => void;
}

/** 2-step Leave / Desert confirmation modal; Cancel is focused first and always available, even while busy. */
export function SectLeaveConfirmDialog({
  sectName,
  currentStanding = 0,
  busy,
  lang,
  onCancel,
  onConfirm,
}: SectLeaveConfirmDialogProps) {
  const cancelRef = useRef<HTMLButtonElement | null>(null);
  const [leaveMode, setLeaveMode] = useState<"amicable" | "desert">("amicable");
  const stNow = typeof currentStanding === "number" && Number.isFinite(currentStanding) ? currentStanding : 0;
  const desertStanding = Math.min(-30, stNow - 40);

  return (
    <RosewoodModalFrame
      width={440}
      title={trSect(lang, "Leave Sect", "Rời Tông Môn", "离开宗门")}
      emblemUrl="/assets/icons/ui/win_sect.png"
      variant="parchment"
      portal
      role="alertdialog"
      initialFocusRef={cancelRef}
      scrimClose
      onClose={onCancel}
      testId="sect-leave-confirm-dialog"
      locale={lang}
      footer={
        <div style={{ display: "flex", justifyContent: "flex-end", gap: 6, width: "100%" }}>
          <button ref={cancelRef} type="button" className="ttd-btn ttd-btn-compact" data-testid="btn-sect-leave-cancel" onClick={onCancel}>
            {trSect(lang, "Cancel", "Hủy", "取消")}
          </button>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={busy}
            data-testid="btn-sect-leave-confirm"
            onClick={() => onConfirm(leaveMode === "desert")}
          >
            {leaveMode === "desert"
              ? trSect(lang, "Confirm Desert", "Xác nhận phản tông", "确认叛离")
              : trSect(lang, "Confirm Leave", "Xác nhận rời", "确认离开")}
          </button>
        </div>
      }
    >
      <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
        <div style={{ display: "flex", gap: 6 }}>
          <button
            type="button"
            className={leaveMode === "amicable" ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-wood-btn"}
            style={{ flex: 1, justifyContent: "center" }}
            data-testid="btn-sect-leave-mode-amicable"
            onClick={() => setLeaveMode("amicable")}
          >
            {trSect(lang, "Leave on Good Terms", "Thoái môn êm đẹp", "体面退宗")}
          </button>
          <button
            type="button"
            className={leaveMode === "desert" ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-wood-btn"}
            style={{ flex: 1, justifyContent: "center" }}
            data-testid="btn-sect-leave-mode-desert"
            onClick={() => setLeaveMode("desert")}
          >
            {trSect(lang, "Desert", "Phản tông đào thoát", "叛离宗门")}
          </button>
        </div>

        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", color: "var(--ttd-delta-neg)" }}>
          {leaveMode === "desert"
            ? trSect(lang, `Desert ${sectName}?`, `Phản tông rời khỏi ${sectName}?`, `确定叛离${sectName}？`)
            : trSect(lang, `Confirm leaving ${sectName}?`, `Xác nhận rời ${sectName}?`, `确认离开${sectName}？`)}
        </strong>

        {leaveMode === "amicable" ? (
          <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", lineHeight: 1.45 }}>
            {trSect(
              lang,
              `Voluntary departure on good terms (0 standing penalty; standing remains ${formatNum(stNow, 0)}). You lose your rank and access to the Scripture Pavilion and Treasury until you rejoin.`,
              `Thoái môn êm đẹp, tự nguyện (0 trừ uy tín; giữ nguyên ${formatNum(stNow, 0)} uy tín). Bạn sẽ mất chức vị và quyền vào Tàng Kinh Các, Bảo Khố cho tới khi gia nhập lại.`,
              `体面退出宗门（不扣声望，当前保持 ${formatNum(stNow, 0)}）。离宗后将失去职阶与藏经阁、宝库权限。`,
            )}
          </div>
        ) : (
          <div
            data-testid="sect-desert-warning"
            style={{
              padding: "6px 8px",
              borderRadius: 2,
              border: "1px solid var(--ttd-cinnabar-light)",
              backgroundColor: "var(--ttd-delta-bad-bg)",
              fontSize: "var(--ttd-text-compact)",
              color: "var(--ttd-delta-neg)",
              lineHeight: 1.45,
            }}
          >
            {trSect(
              lang,
              `Deserting drops your standing from ${formatNum(stNow, 0)} to ${formatNum(desertStanding, 0)} (−40, capped at −30), marks the sect HOSTILE toward you, and carries half the standing drop to its allies and vassals.`,
              `Phản tông khiến uy tín tụt từ ${formatNum(stNow, 0)} xuống ${formatNum(desertStanding, 0)} (−40, tối đa −30), khiến tông môn trở nên THÙ ĐỊCH và lan một nửa phạt uy tín sang đồng minh, phụ thuộc.`,
              `叛离将使声望从 ${formatNum(stNow, 0)} 骤降至 ${formatNum(desertStanding, 0)}（-40，上限-30），宗门将视你为敌对，盟友与附庸亦承受一半声望惩罚。`,
            )}
          </div>
        )}
      </div>
    </RosewoodModalFrame>
  );
}

export type ExtendedSectWarDto = SectWarDto & {
  readonly loyalty?: number | null;
  readonly strength_ratio?: number | null;
};

export interface SectDiplomacyTabProps {
  readonly data: SectView & { readonly war_weariness?: number | null; readonly compact_breach?: number | null; readonly strength_ratio?: number | null };
  readonly playerPersonId?: string | null;
  readonly playerRealmIndex?: number | null;
  readonly playerCombatRating?: number | null;
  readonly playerRank?: string | null;
  readonly playerRankId?: string | null;
  readonly playerStanding?: number | null;
  readonly playerContrib?: number | null;
  readonly playerExpelled?: boolean;
  readonly atSectSeat?: boolean;
  readonly atHeadOrHq?: boolean;
  readonly canDiplomacy: boolean;
  readonly canRallyBanner?: boolean;
  readonly canLeadSect: boolean;
  readonly treasuryCoPay?: boolean;
  readonly busy: boolean;
  readonly locked: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>, onSuccessSfx?: () => boolean) => Promise<void>;
}

/** Filters Thiên Xu petition aggressor targets (`RC8C-P1-11`, `RC15-8C-P1-04`, `IC-W15-M4-04`). */
export function filterPetitionAggressors(
  diplomacy: readonly ExtendedSectWarDto[],
  currentSectId: string,
): readonly ExtendedSectWarDto[] {
  return diplomacy.filter((rel) => {
    if (rel.sect_id === currentSectId) return false;
    const key = (rel.sect_key ?? "").trim().toLowerCase();
    if (key.length > 0) {
      if (key === "thien_xu") return false;
    } else if (rel.sect_id === "s1") {
      return false;
    }
    const stLow = rel.status.toLowerCase();
    if (rel.is_vassal || stLow === "vassal" || stLow === "tributary") return false;
    if ((rel.sect_kind ?? "").trim().toLowerCase() !== "great") return false;
    if ((rel.compact_breach ?? 0) < 1.5) return false;
    return true;
  });
}

/** Wars & diplomacy relation list wired to live `sect_diplomacy` and sect authority commands. */
export function SectDiplomacyTab({
  data,
  playerPersonId = null,
  playerRealmIndex = null,
  playerCombatRating = null,
  playerRank = null,
  playerRankId = null,
  playerStanding,
  playerContrib,
  playerExpelled,
  atSectSeat = false,
  atHeadOrHq,
  canDiplomacy,
  canRallyBanner,
  canLeadSect,
  treasuryCoPay: treasuryCoPayToggle = false,
  busy,
  locked,
  lang,
  onRunAction,
}: SectDiplomacyTabProps) {
  const effectiveCanRally = canRallyBanner ?? canDiplomacy;
  // Onlookers and Outer Disciples can press none of the per-relation buttons: they get a summary instead (`T-066`).
  const canActOnRelations = data.player_is_member && (canDiplomacy || effectiveCanRally || canLeadSect);
  const treasuryCoPay = isCopayActive(treasuryCoPayToggle, data);
  const activeWars = data.diplomacy.filter((r) => r.status.toLowerCase() === "war");
  const anyActiveWar = activeWars.length > 0;
  const isThienXu = data.key.toLowerCase() === "thien_xu" || (data.key.trim().length === 0 && data.sect_id === "s1");
  const isLeader = data.player_is_member && playerPersonId !== null && data.leader_id !== null && data.leader_id === playerPersonId;
  const isStrictElder = data.player_is_member && isStrictElderRank(playerRank, playerRankId);
  const seatVacant = data.leader_id === null || data.leader_id.trim().length === 0;
  const minSuccessionRealm = data.sect_kind.toLowerCase() === "great" ? 3 : 2;
  const meetsSuccessionRealm = playerRealmIndex === null || playerRealmIndex >= minSuccessionRealm;
  const resolvedStanding = playerStanding ?? data.player_standing ?? null;
  const resolvedContrib = playerContrib ?? data.player_contribution ?? null;

  const warWeariness = typeof data.war_weariness === "number" ? data.war_weariness : Math.min(100, activeWars.length * 24);
  const compactBreach = typeof data.compact_breach === "number"
    ? data.compact_breach
    : data.diplomacy.reduce((acc, d) => Math.max(acc, d.compact_breach ?? 0), 0);

  const challengeGate = evaluateSectHeadClaimGate({
    mode: "challenge",
    isMember: data.player_is_member,
    isLeader,
    seatVacant,
    isStrictElder,
    meetsSuccessionRealm,
    playerStanding: resolvedStanding,
    playerContrib: resolvedContrib,
    ...(atHeadOrHq !== undefined ? { atHeadOrHq } : {}),
  });
  const claimGate = evaluateSectHeadClaimGate({
    mode: "claim",
    isMember: data.player_is_member,
    isLeader,
    seatVacant,
    isStrictElder,
    meetsSuccessionRealm,
    playerStanding: resolvedStanding,
    playerContrib: resolvedContrib,
    ...(atHeadOrHq !== undefined ? { atHeadOrHq } : {}),
  });

  const formatClaimGateTip = (reason: SectHeadClaimReason, mode: "challenge" | "claim"): string | undefined => {
    if (reason === "not_member") return trSect(lang, "Join this sect first.", "Cần gia nhập tông môn trước.", "须先拜入本宗。");
    if (reason === "already_leader") return trSect(lang, "You are already the Sect Head.", "Bạn hiện đã là Tông Chủ.", "你已是本宗宗主。");
    if (reason === "seat_vacant") return trSect(lang, "No incumbent Sect Head to challenge.", "Không có Tông Chủ đương nhiệm để khiêu chiến.", "当前宗主空缺，无可挑战。");
    if (reason === "seat_occupied") return trSect(lang, "Succession may only be claimed while the Sect Head seat is vacant.", "Chỉ có thể nhận vị khi ghế Tông Chủ đang trống.", "仅在宗主空缺时可请立宗主。");
    if (reason === "not_strict_elder") {
      return mode === "challenge"
        ? trSect(lang, "Only sitting Elders (Trưởng Lão) may challenge the Sect Head.", "Chỉ Trưởng Lão đương nhiệm mới có thể khiêu chiến Tông Chủ.", "仅现任长老可挑战宗主。")
        : trSect(lang, "Only sitting Elders (Trưởng Lão) may claim succession.", "Chỉ Trưởng Lão đương nhiệm mới có thể nhận vị.", "仅现任长老可请立宗主。");
    }
    if (reason === "realm_too_low") return trSect(lang, `Requires realm tier ${minSuccessionRealm}+.`, `Cần cảnh giới ${minSuccessionRealm}+.`, `须达第 ${minSuccessionRealm} 境以上。`);
    if (reason === "insufficient_standing") return trSect(lang, `Requires standing ≥ ${SECT_HEAD_CLAIM_MIN_STANDING} (current: ${resolvedStanding ?? "—"}).`, `Cần uy tín ≥ ${SECT_HEAD_CLAIM_MIN_STANDING} (hiện tại: ${resolvedStanding ?? "—"}).`, `须宗门声望 ≥ ${SECT_HEAD_CLAIM_MIN_STANDING}（当前：${resolvedStanding ?? "—"}）。`);
    if (reason === "insufficient_contrib") return trSect(lang, `Requires contribution ≥ ${SECT_HEAD_CLAIM_MIN_CONTRIB} (current: ${resolvedContrib ?? "—"}).`, `Cần cống hiến ≥ ${SECT_HEAD_CLAIM_MIN_CONTRIB} (hiện tại: ${resolvedContrib ?? "—"}).`, `须宗门贡献 ≥ ${SECT_HEAD_CLAIM_MIN_CONTRIB}（当前：${resolvedContrib ?? "—"}）。`);
    if (reason === "not_at_hq_or_head") return trSect(lang, "Travel to the sect HQ or face the Sect Head directly.", "Hãy tới tổng đàn tông môn hoặc gặp trực tiếp Tông Chủ.", "须前往宗门总坛或直面宗主。");
    return undefined;
  };

  const resolvedExpelled = playerExpelled ?? data.player_expelled;
  const aggressorCandidates = filterPetitionAggressors(data.diplomacy as readonly ExtendedSectWarDto[], data.sect_id);
  const [selectedAggressorId, setSelectedAggressorId] = useState<string>("");
  const [hoveredRelId, setHoveredRelId] = useState<string | null>(null);
  const [armedPolitic, setArmedPolitic] = useState<{ readonly kind: "challenge" | "claim" | "petition" | "rally"; readonly targetId?: string; readonly label?: string } | null>(null);
  // An armed action confirms against the live `data.sect_id`, so it must not outlive a sect switch.
  useEffect(() => {
    setArmedPolitic(null);
    setSelectedAggressorId("");
  }, [data.sect_id]);
  const activeAggressor =
    aggressorCandidates.find((c) => c.sect_id === selectedAggressorId) ?? aggressorCandidates[0] ?? null;
  const activeAggressorId = activeAggressor?.sect_id ?? "";
  const thienXuStrengthRatio = activeAggressor?.strength_ratio ?? data.strength_ratio ?? null;

  const leaderRealm = data.leader_realm_index ?? null;

  const tipProps = (key: string, title: string, body: string | undefined) =>
    createTooltipTriggerProps<HTMLSpanElement>({
      entityKey: key,
      disabled: body === undefined,
      placement: "top-left",
      inlineFallback: body !== undefined ? buildInlineTooltip(key, title, body) : undefined,
    });

  const rankTip = !canDiplomacy
    ? trSect(lang, "Only Elders, Supreme Elders, Retired Heads, Guest Elders, or the Sect Head may conduct diplomacy.", "Chỉ Trưởng Lão, Thái Thượng, Khách Khanh hoặc Tông Chủ mới được ngoại giao.", "仅长老、太上、客卿、退位宗主或宗主可执行外交。")
    : undefined;
  const rallyTip = !effectiveCanRally
    ? trSect(lang, "Requires Inner Disciple rank or higher to rally the war banner.", "Cần chức vị Nội Môn trở lên để cổ vũ chiến kỳ.", "须内门弟子及以上职阶方可鼓舞战旗。")
    : undefined;
  const leadTip = !canLeadSect
    ? trSect(lang, "Only Elders, Supreme Elders, Retired Heads, or the Sect Head may pull levers.", "Chỉ Trưởng Lão hoặc Tông Chủ mới có quyền dùng đòn bẩy.", "仅长老、太上、退位宗主或宗主可执行。")
    : undefined;
  const disabledAll = busy || locked;
  const canPetition = canLeadSect && !isThienXu && activeAggressorId.length > 0;
  const petitionTip = isThienXu
    ? trSect(lang, "Thiên Xu Tông cannot petition itself.", "Thiên Xu Tông không thể tự thỉnh cầu chính mình.", "天枢宗不能向自身请愿。")
    : leadTip ?? (activeAggressorId.length === 0 ? trSect(lang, "Select an aggressor sect to petition against.", "Chọn tông môn xâm lược để thỉnh cầu.", "请选择要弹劾的敌对宗门。") : undefined);

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 7 }}>
      <SectPoliticsGauges warWeariness={warWeariness} compactBreach={compactBreach} lang={lang} />

      <section style={PANEL_CARD_STYLE}>
        <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
          {trSect(lang, "WARS & DIPLOMACY", "CHIẾN SỰ & NGOẠI GIAO", "战事与外交")} ({data.diplomacy.length})
        </div>
        {!canDiplomacy && canActOnRelations && (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>{rankTip}</div>
        )}
        {data.diplomacy.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
            {trSect(lang, "No active treaties or conflicts recorded.", "Chưa có hiệp ước hay xung đột nào.", "暂无条约或冲突记录。")}
          </div>
        ) : !canActOnRelations ? (
          <SectDiplomacySummary key={data.sect_id} diplomacy={data.diplomacy} sectName={data.name} isMember={data.player_is_member} lang={lang} />
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 300, overflowY: "auto" }}>
            {(data.diplomacy as readonly ExtendedSectWarDto[]).map((rel) => {
              const stLow = rel.status.toLowerCase();
              const isAtWar = stLow === "war";
              const isAllied = stLow === "ally" || stLow === "allied" || stLow === "pact";
              const isVassal = rel.is_vassal || stLow === "vassal" || stLow === "tributary";
              const loyaltyPct = Math.max(0, Math.min(100, Math.round(typeof rel.loyalty === "number" ? rel.loyalty : (rel.relation_score + 100) * 0.5)));
              const isHovered = hoveredRelId === rel.sect_id;
              const allyTip = rankTip ?? (anyActiveWar ? trSect(lang, "Resolve active sect wars before seeking a new alliance.", "Cần kết thúc mọi chiến sự đang diễn ra trước khi kết minh.", "须先结束当前所有战事方可结盟。") : isAllied ? trSect(lang, "Already allied.", "Đã kết minh.", "已结盟。") : undefined);
              const truceTip = rankTip ?? (!isAtWar ? trSect(lang, "Not currently at war.", "Chưa giao chiến.", "未处于战事中。") : undefined);
              const rallyBtnTip = rallyTip ?? (!isAtWar ? trSect(lang, "Rally War Banner requires an active war.", "Chỉ cổ vũ chiến kỳ khi đang giao chiến.", "须在交战中才可鼓舞战旗。") : undefined);
              return (
                <div
                  key={rel.sect_id}
                  onMouseEnter={() => setHoveredRelId(rel.sect_id)}
                  onMouseLeave={() => setHoveredRelId((prev) => (prev === rel.sect_id ? null : prev))}
                  style={{
                    display: "flex",
                    flexDirection: "column",
                    gap: 4,
                    padding: "4px 6px",
                    borderRadius: 3,
                    border: isHovered ? "1px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                    backgroundColor: isHovered ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-recess)",
                    fontSize: "var(--ttd-text-compact)",
                    transition: "background-color 110ms ease, border-color 110ms ease",
                  }}
                >
                  <div style={{ display: "flex", alignItems: "center", flexWrap: "wrap", gap: 5 }}>
                    <div style={{ flex: 1, minWidth: 110 }}>
                      <EntityLink entityKey={rel.sect_id} label={rel.sect_name} targetKind="sect" />
                    </div>
                    <span style={{ color: diplomacyColorVar(rel.status), fontWeight: 600 }}>{humanizeSlug(rel.status)}</span>
                    <span style={{ fontVariantNumeric: "tabular-nums", color: "var(--ttd-ink-muted)", minWidth: 28, textAlign: "right" }}>
                      {formatNum(rel.relation_score, 0)}
                    </span>
                    <span style={{ display: "inline-flex" }} {...tipProps(`ui:sect:ally:${rel.sect_id}`, trSect(lang, "Ally", "Kết minh", "结盟"), allyTip)}>
                      <button type="button" className="ttd-btn ttd-btn-compact" disabled={disabledAll || !canDiplomacy || anyActiveWar || isAllied} data-testid={`btn-sect-dip-ally-${rel.sect_id}`} onClick={() => void onRunAction(() => dispatchWindowCommand(attachTreasuryCopay({ kind: "sect_diplomacy", target_sect_id: rel.sect_id, action: "ally" }, treasuryCoPay)))}>
                        {trSect(lang, "Ally", "Kết minh", "结盟")}
                      </button>
                    </span>
                    <span style={{ display: "inline-flex" }} {...tipProps(`ui:sect:truce:${rel.sect_id}`, trSect(lang, "Truce", "Hưu chiến", "停战"), truceTip)}>
                      <button type="button" className="ttd-btn ttd-btn-compact" disabled={disabledAll || !canDiplomacy || !isAtWar} data-testid={`btn-sect-dip-truce-${rel.sect_id}`} onClick={() => void onRunAction(() => dispatchWindowCommand(attachTreasuryCopay({ kind: "sect_diplomacy", target_sect_id: rel.sect_id, action: "truce" }, treasuryCoPay)))}>
                        {trSect(lang, "Truce", "Hưu chiến", "停战")}
                      </button>
                    </span>
                    <span style={{ display: "inline-flex" }} {...tipProps(`ui:sect:rally:${rel.sect_id}`, trSect(lang, "Rally Banner", "Cổ vũ chiến kỳ", "鼓舞战旗"), rallyBtnTip)}>
                      <button type="button" className={!disabledAll && effectiveCanRally && isAtWar ? "ttd-btn ttd-btn-compact ttd-btn-commit" : "ttd-btn ttd-btn-compact"} disabled={disabledAll || !effectiveCanRally || !isAtWar} data-testid={`btn-sect-dip-war-${rel.sect_id}`} onClick={() => setArmedPolitic({ kind: "rally", targetId: rel.sect_id, label: rel.sect_name })}>
                        {trSect(lang, "Rally Banner", "Cổ vũ chiến kỳ", "鼓舞战旗")}
                      </button>
                    </span>
                    {isVassal && (
                      <>
                        <span style={{ display: "inline-flex" }} {...tipProps(`ui:sect:tribute:${rel.sect_id}`, trSect(lang, "Demand Tribute", "Đòi triều cống", "索取贡赋"), leadTip)}>
                          <button type="button" className="ttd-btn ttd-btn-compact" disabled={disabledAll || !canLeadSect} data-testid={`btn-sect-lever-vassal-tribute-${rel.sect_id}`} onClick={() => void onRunAction(() => dispatchWindowCommand(attachTreasuryCopay({ kind: "world_misc_op", op: "use_sect_lever_vassal", target_id: rel.sect_id, aux_id: "demand_tribute", flag: null }, treasuryCoPay)))}>
                            {trSect(lang, "Demand Tribute", "Đòi triều cống", "索取贡赋")}
                          </button>
                        </span>
                        <span style={{ display: "inline-flex" }} {...tipProps(`ui:sect:reassure:${rel.sect_id}`, trSect(lang, "Reassure", "Vỗ về", "安抚"), leadTip)}>
                          <button type="button" className="ttd-btn ttd-btn-compact" disabled={disabledAll || !canLeadSect} data-testid={`btn-sect-lever-vassal-reassure-${rel.sect_id}`} onClick={() => void onRunAction(() => dispatchWindowCommand(attachTreasuryCopay({ kind: "world_misc_op", op: "use_sect_lever_vassal", target_id: rel.sect_id, aux_id: "reassure", flag: null }, treasuryCoPay)))}>
                            {trSect(lang, "Reassure", "Vỗ về", "安抚")}
                          </button>
                        </span>
                      </>
                    )}
                  </div>
                  {isVassal && (
                    <div data-testid={`sect-vassal-loyalty-${rel.sect_id}`} style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-xs)" }}>
                      <span style={{ color: "var(--ttd-ink-muted)" }}>{trSect(lang, "Vassal Loyalty", "Trung thành", "附庸忠诚")}:</span>
                      <div className="ttd-kit-bar-trough" style={{ flex: 1, height: 6 }}>
                        <div style={{ width: `${loyaltyPct}%`, height: "100%", backgroundColor: loyaltyPct < 35 ? "var(--ttd-cinnabar-light)" : "var(--ttd-jade)" }} />
                      </div>
                      <strong style={{ fontVariantNumeric: "tabular-nums", color: loyaltyPct < 35 ? "var(--ttd-cinnabar-light)" : "var(--ttd-ink-gilt)" }}>{loyaltyPct}%</strong>
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        )}
      </section>

      {(data.player_is_member || resolvedExpelled) && (
      <section style={{ ...PANEL_CARD_STYLE, gap: 6 }} data-testid="sect-authority-actions">
        <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-compact)", fontWeight: 700, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
          {trSect(lang, "SUCCESSION, ATONEMENT & PETITIONS", "TRUYỀN VỊ, CHUỘC TỘI & THỈNH CẦU", "传承、赎罪与请愿")}
        </div>

        {!seatVacant && data.player_is_member && !isLeader && (
          <SectRivalStrengthPreview
            leaderName={data.leader_name?.trim() || data.leader_id || trSect(lang, "Sect Head", "Tông Chủ", "宗主")}
            leaderRealmIndex={leaderRealm}
            leaderPower={data.leader_rating ?? null}
            playerRealmIndex={playerRealmIndex ?? 0}
            playerPower={playerCombatRating}
            lang={lang}
          />
        )}

        {data.player_is_member && thienXuStrengthRatio !== null && <ThienXuOutmatchedBanner strengthRatio={thienXuStrengthRatio} lang={lang} />}

        <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 5 }}>
          {data.player_is_member && (
          <>
          <span style={{ display: "inline-flex" }} {...tipProps("ui:sect:challenge", trSect(lang, "Challenge Head", "Khiêu chiến Tông Chủ", "挑战宗主"), formatClaimGateTip(challengeGate.reason, "challenge"))}>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={disabledAll || !challengeGate.allowed} data-testid="btn-sect-challenge-head" onClick={() => setArmedPolitic({ kind: "challenge" })}>
              {trSect(lang, "Challenge Head", "Khiêu chiến Tông Chủ", "挑战宗主")}
            </button>
          </span>
          <span style={{ display: "inline-flex" }} {...tipProps("ui:sect:claim", trSect(lang, "Claim Succession", "Nhận vị Tông Chủ", "请立宗主"), formatClaimGateTip(claimGate.reason, "claim"))}>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={disabledAll || !claimGate.allowed} data-testid="btn-sect-claim-succession" onClick={() => setArmedPolitic({ kind: "claim" })}>
              {trSect(lang, "Claim Succession", "Nhận vị Tông Chủ", "请立宗主")}
            </button>
          </span>
          <select className="ttd-input" style={{ flex: "none", width: 150, fontSize: "var(--ttd-text-xs)", padding: "2px 4px" }} value={activeAggressorId} disabled={disabledAll || isThienXu || aggressorCandidates.length === 0} aria-label={trSect(lang, "Aggressor sect for Thiên Xu petition", "Tông môn bị thỉnh cầu", "被请愿弹劾宗门")} data-testid="sect-petition-aggressor-select" onChange={(ev) => setSelectedAggressorId(ev.currentTarget.value)}>
            {aggressorCandidates.length === 0 ? (
              <option value="">{isThienXu ? trSect(lang, "Your sect presides", "Tông ta chủ trì", "本宗主持") : trSect(lang, "No rival sects", "Không có đối thủ", "无敌对宗门")}</option>
            ) : (
              aggressorCandidates.map((rel) => <option key={rel.sect_id} value={rel.sect_id}>{rel.sect_name}</option>)
            )}
          </select>
          <span style={{ display: "inline-flex" }} {...tipProps("ui:sect:petition", trSect(lang, "Petition Thiên Xu", "Thỉnh cầu Thiên Xu", "请愿天枢"), petitionTip)}>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={disabledAll || !canPetition} data-testid="btn-sect-petition-thien-xu" onClick={() => setArmedPolitic({ kind: "petition", targetId: activeAggressorId, label: activeAggressor?.sect_name ?? activeAggressorId })}>
              {trSect(lang, "Petition Thiên Xu", "Thỉnh cầu Thiên Xu", "请愿天枢")}
            </button>
          </span>
          </>
          )}
          {!data.player_is_member && (
            <span style={{ display: "inline-flex" }} {...tipProps("ui:sect:atone", trSect(lang, "Atone Expulsion", "Chuộc tội hồi tông", "赎罪归宗"), !resolvedExpelled ? trSect(lang, "You are not expelled from this sect.", "Bạn không bị trục xuất khỏi tông môn này.", "你未被此宗门逐出。") : !atSectSeat ? trSect(lang, "Travel to the sect seat or branch hall to atone for expulsion.", "Hãy tới sơn môn hoặc phân đường để chuộc tội.", "须前往宗门总坛或分堂方可赎罪。") : trSect(lang, "Atone for expulsion to seek reinstatement.", "Chuộc tội trục xuất để xin quay lại.", "赎罪以申请重返宗门。"))}>
              <button type="button" className="ttd-btn ttd-btn-compact" disabled={disabledAll || !resolvedExpelled || !atSectSeat} data-testid="btn-sect-atone-expulsion" onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "atone_sect_expulsion", sect_id: data.sect_id }))}>
                {trSect(lang, "Atone Expulsion", "Chuộc tội hồi tông", "赎罪归宗")}
              </button>
            </span>
          )}
        </div>

        {armedPolitic !== null && (
          <div role="alertdialog" data-testid="sect-politic-confirm-bar" style={{ display: "flex", alignItems: "center", justifyContent: "space-between", flexWrap: "wrap", gap: 6, padding: "6px 8px", borderRadius: 2, border: "1px solid var(--ttd-delta-neg)", backgroundColor: "var(--ttd-delta-bad-bg)", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}>
            <span>
              {armedPolitic.kind === "challenge"
                ? trSect(lang, "Challenge incumbent Sect Head? Risks severe injury, enmity, and standing penalty on defeat.", "Khiêu chiến Tông Chủ đương nhiệm? Có nguy cơ trọng thương, kết thù và bị trừ uy tín nếu thua.", "挑战现任宗主？落败将面临重伤、结怨及声望受损。")
                : armedPolitic.kind === "claim"
                  ? trSect(lang, `Claim vacant Sect Head seat? Requires ${SECT_HEAD_CLAIM_MIN_STANDING} standing & ${SECT_HEAD_CLAIM_MIN_CONTRIB} contribution.`, `Nhận vị Tông Chủ đang trống? Cần ${SECT_HEAD_CLAIM_MIN_STANDING} uy tín & ${SECT_HEAD_CLAIM_MIN_CONTRIB} cống hiến.`, `请立宗主之位？须 ${SECT_HEAD_CLAIM_MIN_STANDING} 声望与 ${SECT_HEAD_CLAIM_MIN_CONTRIB} 贡献。`)
                  : armedPolitic.kind === "rally"
                    ? trSect(lang, `Rally War Banner against ${armedPolitic.label ?? "rival"}? Escalates active war commitment and sect tension.`, `Cổ vũ chiến kỳ chống ${armedPolitic.label ?? "đối thủ"}? Làm tăng căng thẳng chiến sự của tông môn.`, `对${armedPolitic.label ?? "敌宗"}鼓舞战旗？将加剧战事消耗与宗门紧张度。`)
                    : trSect(lang, `Petition Thiên Xu against ${armedPolitic.label ?? "rival"}? Expends diplomatic leverage and harms rival relations.`, `Thỉnh cầu Thiên Xu đàn hặc ${armedPolitic.label ?? "đối thủ"}? Tiêu hao ảnh hưởng ngoại giao và gây thù oán.`, `向天枢宗请愿弹劾${armedPolitic.label ?? "敌宗"}？将消耗外交筹码并恶化关系。`)}
            </span>
            <div style={{ display: "flex", gap: 4 }}>
              <button type="button" className="ttd-btn ttd-btn-compact" autoFocus onClick={() => setArmedPolitic(null)}>
                {trSect(lang, "Cancel", "Hủy", "取消")}
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={disabledAll}
                data-testid="btn-sect-politic-confirm"
                onClick={() => {
                  const act = armedPolitic;
                  setArmedPolitic(null);
                  if (act.kind === "challenge") void onRunAction(() => dispatchWindowCommand({ kind: "challenge_sect_head", sect_id: data.sect_id }), playSectRankBellSfx);
                  else if (act.kind === "claim") void onRunAction(() => dispatchWindowCommand({ kind: "claim_sect_succession", sect_id: data.sect_id }), playSectRankBellSfx);
                  else if (act.kind === "rally" && act.targetId) void onRunAction(() => dispatchWindowCommand(attachTreasuryCopay({ kind: "sect_diplomacy", target_sect_id: act.targetId!, action: "war" }, treasuryCoPay)));
                  else if (act.kind === "petition" && act.targetId) void onRunAction(() => dispatchWindowCommand(attachTreasuryCopay({ kind: "world_misc_op", op: "use_sect_lever_petition_thien_xu", target_id: data.sect_id, aux_id: act.targetId!, flag: null }, treasuryCoPay)));
                }}
              >
                {trSect(lang, "Confirm", "Xác nhận", "确认")}
              </button>
            </div>
          </div>
        )}
      </section>
      )}
    </div>
  );
}
