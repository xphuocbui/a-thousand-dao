/**
 * Auto-registered `sect` panel implementing full v1 `sect_window.gd` parity:
 * - Full-width illustrated hero banner, dark title plate, Tier/Path ribbon, heraldry seal, Head portrait, 4-stat grid & SeatFacilitiesRow (`SectHeroBanner`)
 * - "Your Place" rank ladder, yearly stipend, promotion gate checklist, Cancel-first promote confirm & Enforcement Hall (`SectYourPlaceSection`)
 * - Leave on Good Terms + Desert dialog, Diplomacy gauges/vassal bars/rival strength/outmatched banner (`SectActionDialogs`)
 * - Scripture Pavilion 64x64 thumbnails + Signature/Known badges + Beast Hall + Talisman Hall (`SectTreasuryShop`)
 * - Institutional Works, stance dial tooltips, Sovereign Priority + Clear Priority + 50/50 Treasury Co-Pay (`SectWorksSection`)
 */

import { useEffect, useState } from "react";
import type { CharacterView, SectView, WorldLegendsView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  dispatchWindowCommand,
  formatLt,
  formatUserCommandError,
  resolvePlaceArt,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
  warmImageUrls,
  type WindowCommandResult,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  SectDiplomacyTab,
  SectLeaveConfirmDialog,
  playSectRankBellSfx,
} from "./SectActionDialogs.js";
import { SectFooterBar } from "./SectFooterBar.js";
import { SectGreatList } from "./SectGreatList.js";
import { SectHeroBanner } from "./SectHeroBanner.js";
import { SectJoinReasonList } from "./SectJoinPanel.js";
import { SectRogueView } from "./SectRogueView.js";
import { SectRosterSection } from "./SectRosterSection.js";
import {
  SectTreasuryShop,
  type SectCongPhapManualLike,
  type SectShopItemLike,
} from "./SectTreasuryShop.js";
import { SectWorksSection } from "./SectWorksSection.js";
import { SectYourPlaceSection } from "./SectYourPlaceSection.js";
import {
  isSectDiplomacyRank,
  isSectHeadRank,
  isSectLeadRank,
  isSectRallyBannerRank,
  resolveSectVisualMeta,
  trSect,
} from "./sect_helpers.js";
import { useSectCatalogData } from "./use_sect_catalog.js";
import { resolveJoinGate, resolveServerStipend } from "./sect_contracts.js";
import { buildLeaveSectCommand } from "./sect_gates.js";
import { QueryErrorNotice } from "../../components/QueryErrorNotice.js";

export const route: WindowRouteMeta = {
  kind: "sect",
  surface: "panel",
  hotkey: "s",
  titleKey: "ui.sect.title",
};

type SectTabId = "overview" | "great" | "diplomacy" | "works";

type ExtendedCharacterView = CharacterView & {
  readonly sect_rank_id?: string | null;
  readonly known_diagrams?: readonly string[];
  readonly bought_sect_starter_companion?: boolean;
};
type ExtendedSectView = SectView & {
  readonly treasury_shop?: readonly SectShopItemLike[];
  readonly cong_phap_manuals?: readonly SectCongPhapManualLike[];
  readonly beast_hall_price_lt?: number;
  readonly beast_hall_min_standing?: number;
  readonly talisman_hall_level?: number;
};

function SectPanel({ subject, locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const { revision } = useWindowRuntimeEpoch();
  const resolvedSectId = useResolvedSubject("sect", subject);
  const [selectedSectId, setSelectedSectId] = useState("");
  const [activeTab, setActiveTab] = useState<SectTabId>("overview");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  // Confirms remember the sect they were opened on, so one can never act on a sect inspected later.
  const [leaveConfirmSectId, setLeaveConfirmSectId] = useState<string | null>(null);
  const [joinConfirmSectId, setJoinConfirmSectId] = useState<string | null>(null);
  const [treasuryCoPay, setTreasuryCoPay] = useState(false);

  useEffect(() => {
    setSelectedSectId("");
  }, [resolvedSectId]);

  const effectiveSectId = selectedSectId || resolvedSectId;

  const query = useWindowQuery<ExtendedSectView & { readonly kind: "sect_detail" }>(
    `sect_detail:${effectiveSectId || "default"}`,
    { kind: "sect_detail", sect_id: effectiveSectId.length > 0 ? effectiveSectId : null },
  );
  const playerQuery = useWindowQuery<ExtendedCharacterView & { readonly kind: "character_detail" }>(
    "character_detail:sect_player",
    { kind: "character_detail", person_id: null },
  );
  const legendsQuery = useWindowQuery<WorldLegendsView & { readonly kind: "world_legends" }>(
    "world_legends:sect_catalog",
    { kind: "world_legends" },
  );

  const player = playerQuery.data;
  const rawPlayerLocationId = player?.location_id?.trim() ?? "";
  const playerLocationId = rawPlayerLocationId.length > 0 ? rawPlayerLocationId : null;
  const data = query.data;
  // Only navigation clears the notice: joining from the rogue view also changes `data.sect_id`.
  useEffect(() => { setCmdStatus(null); }, [effectiveSectId]);
  useEffect(() => {
    setJoinConfirmSectId(null);
    setLeaveConfirmSectId(null);
    setTreasuryCoPay(false);
  }, [effectiveSectId, data?.sect_id]);
  const rawPlayerSectId = player?.sect_id?.trim() ?? "";
  const playerSectId = rawPlayerSectId.length > 0 ? rawPlayerSectId : null;
  const isRoguePlayer = data !== null && !data.player_is_member && playerSectId === null;
  const isRogueOverview = isRoguePlayer && effectiveSectId.length === 0;

  const { dynamicCatalog, liveSects, presetLeversBySect } = useSectCatalogData(
    legendsQuery.data?.great_powers,
    data,
    activeTab,
    revision,
    isRoguePlayer || activeTab === "great",
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>, onSuccessSfx?: () => boolean): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      if (onSuccessSfx === undefined || !onSuccessSfx()) playUiCue("button_click");
    } else {
      playUiCue("refusal");
    }
  };

  const canLeadSect = data !== null && data.player_is_member && isSectLeadRank(player?.sect_rank, player?.sect_rank_id);
  const canDiplomacy = data !== null && data.player_is_member && isSectDiplomacyRank(player?.sect_rank, player?.sect_rank_id);
  const canRallyBanner = data !== null && data.player_is_member && isSectRallyBannerRank(player?.sect_rank, player?.sect_rank_id);
  const isSectHead = data !== null && data.player_is_member && isSectHeadRank(player?.sect_rank, player?.sect_rank_id);
  const playerFormationSkill = player?.stats.find((s) => s.key === "tran_phap" || s.key === "formation")?.total ?? null;

  const displayedLevers = (() => {
    if (data === null) return [];
    if (data.levers.length >= 5 || (data.player_is_member && data.levers.length > 0)) return data.levers;
    const saved = presetLeversBySect[data.sect_id];
    if (saved === undefined || data.levers.length >= saved.length) return data.levers;
    const liveMap = new Map(data.levers.map((l) => [l.id, l]));
    return saved.map((p) => liveMap.get(p.id) ?? p);
  })();

  const rawPlayerSectName = player?.sect_name?.trim() ?? "";
  const playerSectName = rawPlayerSectName.length > 0 ? rawPlayerSectName : playerSectId;
  const rawHqPlaceId = data?.hq_place_id?.trim() ?? "";
  const hqPlaceId = rawHqPlaceId.length > 0 ? rawHqPlaceId : null;
  const atSectHq = data !== null && hqPlaceId !== null && playerLocationId !== null && hqPlaceId === playerLocationId;
  // Server verdicts (`T-066`): the seat check also covers branch halls, and joins honour every F11 gate.
  const atSectSeat = data?.join_eligibility?.at_seat_or_hall ?? atSectHq;
  const joinGate =
    data === null || data.player_is_member
      ? null
      : resolveJoinGate(data, playerSectName, lang);
  const canJoin = joinGate !== null && joinGate.canJoin;
  const visualMeta = data !== null ? resolveSectVisualMeta(data.key, data.name, data.alignment) : null;
  const disabledAll = busyCmd || locked;
  const seatedSectId = data?.seated_at_player_loc_sect_id ?? null;
  const seatedQuery = useWindowQuery<SectView & { readonly kind: "sect_detail" }>(
    `sect_detail:seated:${seatedSectId ?? "none"}`,
    { kind: "sect_detail", sect_id: seatedSectId },
    isRogueOverview && seatedSectId !== null,
  );
  const seatedSect = seatedSectId !== null && seatedQuery.data?.sect_id === seatedSectId ? seatedQuery.data : null;
  const localSectName = data?.seated_at_player_loc_sect_name ?? null;
  const otherLocalSectNames =
    playerLocationId !== null
      ? Object.values(liveSects).filter((s) => s.hq_place_id === playerLocationId && s.sect_id !== seatedSectId).map((s) => s.name)
      : [];
  const heroArtUrl =
    hqPlaceId !== null && hqPlaceId.length > 0
      ? resolvePlaceArt(hqPlaceId)
      : (visualMeta?.bannerUrl ?? "/assets/art/ui_banners/event_sect.png");

  useEffect(() => {
    if (!isRogueOverview && heroArtUrl.length > 0) {
      warmImageUrls([heroArtUrl, "/assets/art/ui_banners/event_sect.png", "/assets/ui/ornaments/seal_jade.png", "/assets/ui/ornaments/seal_vermilion.png"]);
    }
  }, [heroArtUrl, isRogueOverview]);

  const joinReasonText = joinGate?.reasons.map((r) => r.text).join(" ") ?? "";
  const joinTipKey = `ui:sect:join:${data?.sect_id ?? "none"}`;
  const joinBtnTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: joinTipKey,
    disabled: joinReasonText.length === 0,
    placement: "top-left",
    inlineFallback:
      joinReasonText.length > 0
        ? buildInlineTooltip(joinTipKey, trSect(lang, "Cannot Join Sect", "Chưa thể gia nhập", "暂不可拜入"), joinReasonText)
        : undefined,
  });

  const tabs: ReadonlyArray<{ readonly id: SectTabId; readonly en: string; readonly vi: string; readonly zh: string; readonly icon: string }> = [
    { id: "overview", en: "Overview", vi: "Tổng quan", zh: "总览", icon: "/assets/icons/ui/win_sect.png" },
    { id: "great", en: "Great Sects", vi: "Đại Tông Môn", zh: "大宗门", icon: "/assets/icons/ui/sect_founded.png" },
    { id: "diplomacy", en: "Diplomacy", vi: "Ngoại giao", zh: "外交", icon: "/assets/icons/ui/win_relationships.png" },
    { id: "works", en: "Treasury & Works", vi: "Quốc khố & Công trình", zh: "国库与营造", icon: "/assets/icons/ui/win_economy.png" },
  ];

  const joinSect = (sectId: string): void => {
    void runAction(() => dispatchWindowCommand({ kind: "join_sect", sect_id: sectId }), playSectRankBellSfx);
  };

  const handleTravelToSeat = (targetPlaceId: string, sectName: string): void => {
    void runAction(() =>
      dispatchWindowCommand({ kind: "run_turn_verb", verb: { kind: "travel" }, count: 1, target_id: targetPlaceId }).then((res) =>
        res.ok
          ? { ...res, message: trSect(lang, `Traveled to ${sectName} seat`, `Đã tới sơn môn ${sectName}`, `已前往${sectName}总坛`) }
          : res,
      ),
    );
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6, color: "var(--ttd-ink-dark)" }} data-testid="window-sect">
      {cmdStatus !== null && (
        <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="sect-command-status">
          {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>{trSect(lang, "Loading sect records...", "Đang tải hồ sơ tông môn...", "正在载入宗门档案...")}</div>
      )}
      <QueryErrorNotice query={query} lang={lang} />

      {data !== null && visualMeta !== null && isRogueOverview && (
        <SectRogueView
          activeSectId={data.sect_id}
          activeMemberCount={data.member_count}
          liveSects={liveSects}
          catalog={dynamicCatalog}
          playerLocationId={playerLocationId}
          localSectName={localSectName}
          otherLocalSectNames={otherLocalSectNames}
          seatedSect={seatedSect}
          onJoinSeatedSect={joinSect}
          busy={busyCmd}
          locked={locked}
          lang={lang}
          onInspectSect={(sid) => { setSelectedSectId(sid); setActiveTab("overview"); }}
          onTravelToSeat={handleTravelToSeat}
        />
      )}

      {data !== null && visualMeta !== null && !isRogueOverview && (
        <>
          <div data-testid="sect-detail-hero">
            <SectHeroBanner
              data={data}
              visualMeta={visualMeta}
              heroArtUrl={heroArtUrl}
              isRoguePlayer={isRoguePlayer}
              playerSectId={playerSectId}
              playerSectName={playerSectName}
              playerRank={player?.sect_rank ?? null}
              playerRankId={player?.sect_rank_id ?? null}
              lang={lang}
              onBackToRogue={() => setSelectedSectId("")}
              onOpenWorksTab={() => setActiveTab("works")}
            />
            <span className="ttd-sr-only" data-testid="sect-income-sr">
              {trSect(lang, "Income/season", "Thu/mùa", "季入")}: {formatLt(data.gross_income_lt, lang)}
            </span>
          </div>

          <div role="tablist" aria-label={trSect(lang, "Sect tabs", "Mục tông môn", "宗门分页")} className="ttd-tab-bar" style={{ alignItems: "center" }}>
            {tabs.map((tab) => {
              const active = activeTab === tab.id;
              return (
                <button key={tab.id} type="button" role="tab" aria-selected={active} onClick={() => { playUiCue("tab_switch"); setActiveTab(tab.id); }} data-testid={`sect-tab-${tab.id}`} className={active ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"}>
                  <img src={tab.icon} alt="" width={15} height={15} style={{ objectFit: "contain" }} />
                  {trSect(lang, tab.en, tab.vi, tab.zh)}
                </button>
              );
            })}
            <div style={{ marginLeft: "auto", display: "flex", alignItems: "center", gap: 4 }}>
              {data.player_is_member ? (
                <>
                  <button type="button" className="ttd-wood-btn" disabled={disabledAll} data-testid="btn-sect-promote" onClick={() => setActiveTab("overview")}>
                    {trSect(lang, "Promote", "Thăng cấp", "晋升")}
                  </button>
                  <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={disabledAll} data-testid="btn-sect-leave" onClick={() => setLeaveConfirmSectId(data.sect_id)}>
                    {trSect(lang, "Leave", "Rời tông", "离开宗门")}
                  </button>
                </>
              ) : (
                <span style={{ display: "inline-flex" }} {...joinBtnTip}>
                  <button type="button" className="ttd-wood-btn" disabled={disabledAll || !canJoin} data-testid="btn-sect-join" onClick={() => setJoinConfirmSectId(data.sect_id)}>
                    {trSect(lang, "Join Sect", "Gia nhập", "拜入宗门")}
                  </button>
                </span>
              )}
            </div>
          </div>

          {joinConfirmSectId === data.sect_id && canJoin && (
            <div
              role="alertdialog"
              data-testid="sect-join-confirm-row"
              style={{
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
                gap: 8,
                flexWrap: "wrap",
                padding: "6px 9px",
                borderRadius: 2,
                border: "1px solid var(--ttd-brass-bright)",
                backgroundColor: "var(--ttd-row-paper-sel)",
                fontSize: "var(--ttd-text-xs)",
              }}
            >
              <span>{trSect(lang, `Swear allegiance and join ${data.name}?`, `Bái nhập và gia nhập ${data.name}?`, `确认拜入${data.name}？`)}</span>
              <div style={{ display: "flex", gap: 6 }}>
                <button type="button" className="ttd-wood-btn" autoFocus data-testid="btn-sect-join-cancel" onClick={() => setJoinConfirmSectId(null)}>
                  {trSect(lang, "Cancel", "Hủy", "取消")}
                </button>
                <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={disabledAll} data-testid="btn-sect-join-confirm" onClick={() => { setJoinConfirmSectId(null); joinSect(data.sect_id); }}>
                  {trSect(lang, "Confirm Join", "Xác nhận gia nhập", "确认拜入")}
                </button>
              </div>
            </div>
          )}

          {joinGate !== null && !joinGate.canJoin && (
            <div data-testid="sect-join-reason">
              <SectJoinReasonList gate={joinGate} />
            </div>
          )}

          {leaveConfirmSectId === data.sect_id && data.player_is_member && (
            <SectLeaveConfirmDialog
              sectName={data.name}
              currentStanding={data.player_standing ?? 0}
              busy={disabledAll}
              lang={lang}
              onCancel={() => setLeaveConfirmSectId(null)}
              onConfirm={(desert) => {
                setLeaveConfirmSectId(null);
                void runAction(() => dispatchWindowCommand(buildLeaveSectCommand(desert)));
              }}
            />
          )}

          {/* Per-sect children remount on a sect switch; siblings need distinct key prefixes. */}
          {activeTab === "overview" && (
            <div style={{ display: "flex", flexDirection: "column", gap: 7 }}>
              <SectYourPlaceSection
                key={`place:${data.sect_id}`}
                sectId={data.sect_id}
                isMember={data.player_is_member}
                playerRank={player?.sect_rank ?? null}
                playerRankId={player?.sect_rank_id ?? null}
                playerRealmIndex={player?.realm_index ?? 0}
                playerContribution={data.player_contribution ?? 0}
                playerStanding={data.player_standing ?? 0}
                playerExpelled={data.player_expelled}
                atSectSeat={atSectSeat}
                stipend={resolveServerStipend(data)}
                {...(data.enforcement_warning !== undefined ? { enforcementWarning: data.enforcement_warning } : {})}
                {...(data.enforcement_warning_count !== undefined ? { enforcementWarningCount: data.enforcement_warning_count } : {})}
                {...(data.atonement_cooldown_left !== undefined ? { atonementCooldownLeft: data.atonement_cooldown_left } : {})}
                {...(data.atonement_stone_cost !== undefined ? { atonementStoneCost: data.atonement_stone_cost } : {})}
                disabledAll={disabledAll}
                lang={lang}
                onPromoteSelf={() => void runAction(() => dispatchWindowCommand({ kind: "sect_promote", target_id: null }), playSectRankBellSfx)}
                onAtoneExpulsion={() => void runAction(() => dispatchWindowCommand({ kind: "atone_sect_expulsion", sect_id: data.sect_id }))}
              />
              <SectRosterSection
                key={`roster:${data.sect_id}`}
                sectId={data.sect_id}
                sectName={data.name}
                members={data.members}
                isSectHead={isSectHead}
                playerIsMember={data.player_is_member}
                playerPersonId={player?.person_id ?? null}
                disabledAll={disabledAll}
                lang={lang}
                onPromoteMember={(personId) => void runAction(() => dispatchWindowCommand({ kind: "sect_promote", target_id: personId }), playSectRankBellSfx)}
              />
            </div>
          )}

          {activeTab === "great" && (
            <SectGreatList
              activeSectId={data.sect_id}
              activeMemberCount={data.member_count}
              liveSects={liveSects}
              catalog={dynamicCatalog}
              playerLocationId={playerLocationId}
              busy={busyCmd}
              locked={locked}
              onInspectSect={(sid) => { setSelectedSectId(sid); setActiveTab("overview"); }}
              onTravelToSeat={handleTravelToSeat}
              lang={lang}
            />
          )}

          {activeTab === "diplomacy" && (
            <SectDiplomacyTab
              key={`diplomacy:${data.sect_id}`}
              data={data}
              playerPersonId={player?.person_id ?? null}
              playerRealmIndex={player?.realm_index ?? null}
              playerCombatRating={player?.combat_rating ?? null}
              playerRank={player?.sect_rank ?? null}
              playerRankId={player?.sect_rank_id ?? null}
              playerStanding={data.player_standing ?? null}
              playerContrib={data.player_contribution ?? null}
              playerExpelled={data.player_expelled}
              atSectSeat={atSectSeat}
              atHeadOrHq={hqPlaceId === null ? true : atSectHq}
              canDiplomacy={canDiplomacy}
              canRallyBanner={canRallyBanner}
              canLeadSect={canLeadSect}
              treasuryCoPay={treasuryCoPay}
              busy={busyCmd}
              locked={locked}
              lang={lang}
              onRunAction={runAction}
            />
          )}

          {activeTab === "works" && (
            <div style={{ display: "flex", flexDirection: "column", gap: 7 }}>
              <SectTreasuryShop
                key={`shop:${data.sect_id}`}
                sectId={data.sect_id}
                sectKey={data.key}
                isMember={data.player_is_member}
                atSectHq={atSectHq}
                playerRank={player?.sect_rank ?? null}
                playerRankId={player?.sect_rank_id ?? null}
                playerContrib={data.player_contribution ?? null}
                playerStanding={data.player_standing ?? null}
                playerRealmIndex={player?.realm_index ?? null}
                playerFormationSkill={playerFormationSkill}
                playerBalanceLt={player?.balance_lt ?? null}
                knownManualIds={(player?.known_manuals ?? []).map((m) => m.tech_id ?? m.name)}
                knownDiagramIds={player?.known_diagrams ?? []}
                starterPriceLt={data.beast_hall_price_lt ?? 144}
                starterMinStanding={data.beast_hall_min_standing ?? 10}
                starterAlreadyClaimed={player?.bought_sect_starter_companion === true}
                talismanHallLevel={data.talisman_hall_level ?? 1}
                busy={busyCmd}
                locked={locked}
                lang={lang}
                {...(data.treasury_shop !== undefined ? { treasuryShop: data.treasury_shop } : {})}
                {...(data.cong_phap_manuals !== undefined ? { congPhapManuals: data.cong_phap_manuals } : {})}
                onRunAction={runAction}
              />
              <SectWorksSection
                key={`works:${data.sect_id}`}
                sectId={data.sect_id}
                sectKey={data.key}
                treasuryLt={data.treasury_lt}
                works={data.works}
                levers={displayedLevers}
                pinnableWonders={data.pinnable_wonders}
                pinnedWonderId={data.pinned_wonder_id ?? null}
                pinnedWorkKey={data.pinned_work_key ?? null}
                canLeadSect={canLeadSect}
                canAdjustLevers={canDiplomacy}
                isSectHead={isSectHead}
                treasuryCoPay={treasuryCoPay}
                onChangeTreasuryCoPay={setTreasuryCoPay}
                {...(data.treasury_copay_eligible !== undefined ? { treasuryCopayEligible: data.treasury_copay_eligible } : {})}
                {...(data.treasury_copay_used !== undefined ? { treasuryCopayUsed: data.treasury_copay_used } : {})}
                {...(data.treasury_copay_floor_lt !== undefined ? { treasuryCopayFloorLt: data.treasury_copay_floor_lt } : {})}
                {...(data.treasury_copay_share !== undefined ? { treasuryCopayShare: data.treasury_copay_share } : {})}
                {...(data.treasury_copay_max_lt !== undefined ? { treasuryCopayMaxLt: data.treasury_copay_max_lt } : {})}
                {...(data.lever_stone_cost !== undefined ? { leverStoneCost: data.lever_stone_cost } : {})}
                {...(data.lever_contrib_cost !== undefined ? { leverContribCost: data.lever_contrib_cost } : {})}
                disabledAll={disabledAll}
                lang={lang}
                onRunAction={runAction}
              />
            </div>
          )}
        </>
      )}

      <SectFooterBar placesTargetId={hqPlaceId ?? playerLocationId ?? ""} lang={lang} />
    </div>
  );
}

export default SectPanel;
