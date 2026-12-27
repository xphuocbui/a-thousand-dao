/**
 * Auto-registered `sect` panel implementing v1 `08_sect.png` warm parchment parity (`V11`).
 *
 * Clean rogue-cultivator view (`SectRogueView` + pinned `SectFooterBar` via `<WindowHostFooter>`)
 * hides stray inline `MEMBER ROSTER`, 4-KPI bar, and joined-sect header when rogue, while
 * clicking any Great Sect title link transitions seamlessly into the full sect detail view.
 */

import { useEffect, useState } from "react";
import type { CharacterView, PlaceDetailView, SectView, WorldLegendsView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { PANEL_KPI_STYLE } from "../../components/panel_styles.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  NOTICE_STYLE,
  dispatchWindowCommand,
  formatLt,
  formatNum,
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
import { SectRogueView } from "./SectRogueView.js";
import { SectRosterSection } from "./SectRosterSection.js";
import {
  SectTreasuryShop,
  type SectCongPhapManualLike,
  type SectShopItemLike,
} from "./SectTreasuryShop.js";
import { SectWorksSection } from "./SectWorksSection.js";
import {
  formatSectAlignment,
  formatSectRank,
  isSectDiplomacyRank,
  isSectHeadRank,
  isSectLeadRank,
  isSectRallyBannerRank,
  resolveSectVisualMeta,
  trSect,
} from "./sect_helpers.js";
import { useSectCatalogData } from "./use_sect_catalog.js";

export const route: WindowRouteMeta = {
  kind: "sect",
  surface: "panel",
  hotkey: "s",
  titleKey: "ui.sect.title",
};

type SectTabId = "overview" | "great" | "diplomacy" | "works";

type ExtendedCharacterView = CharacterView & { readonly sect_rank_id?: string | null };
type ExtendedPlaceDetailView = PlaceDetailView & { readonly hall_of?: string | null };
type ExtendedSectView = SectView & {
  readonly treasury_shop?: readonly SectShopItemLike[];
  readonly cong_phap_manuals?: readonly SectCongPhapManualLike[];
};

function SectPanel({ subject, locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const { revision } = useWindowRuntimeEpoch();
  const resolvedSectId = useResolvedSubject("sect", subject);
  const [selectedSectId, setSelectedSectId] = useState("");
  const [activeTab, setActiveTab] = useState<SectTabId>("overview");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  const [leaveConfirmOpen, setLeaveConfirmOpen] = useState(false);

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
  const placeQuery = useWindowQuery<ExtendedPlaceDetailView & { readonly kind: "place_detail" }>(
    `place_detail:sect_loc:${playerLocationId ?? "none"}`,
    { kind: "place_detail", place_id: playerLocationId ?? "" },
    playerLocationId !== null,
  );

  const data = query.data;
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
      query.refetch();
      playerQuery.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  const canLeadSect = data !== null && data.player_is_member && isSectLeadRank(player?.sect_rank, player?.sect_rank_id);
  const canDiplomacy = data !== null && data.player_is_member && isSectDiplomacyRank(player?.sect_rank, player?.sect_rank_id);
  const canRallyBanner = data !== null && data.player_is_member && isSectRallyBannerRank(player?.sect_rank, player?.sect_rank_id);
  const isSectHead = data !== null && data.player_is_member && isSectHeadRank(player?.sect_rank, player?.sect_rank_id);
  const playerFormationSkill =
    player?.stats.find((s) => s.key === "tran_phap" || s.key === "formation")?.total ?? null;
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
  const atBranchHall =
    data !== null &&
    ((typeof placeQuery.data?.hall_of === "string" &&
      (placeQuery.data.hall_of === data.sect_id || placeQuery.data.hall_of === data.key)) ||
      (placeQuery.data?.place_kind === "sect_hall" &&
        placeQuery.data?.owner_sect_id === data.sect_id));
  const atSectHq =
    data !== null && hqPlaceId !== null && playerLocationId !== null && hqPlaceId === playerLocationId;
  const atSectSeat = atSectHq || atBranchHall;
  const canJoin = data !== null && !data.player_is_member && playerSectId === null && atSectSeat;
  const joinBlockedReason =
    data === null || data.player_is_member
      ? null
      : playerSectId !== null
        ? trSect(lang, `Already a member of ${playerSectName ?? playerSectId}`, `Đã thuộc ${playerSectName ?? playerSectId}`, `已隶属${playerSectName ?? playerSectId}`)
        : !atSectSeat
          ? trSect(lang, "Travel to sect seat or branch hall to join", "Hãy đến sơn môn hoặc phân đường để gia nhập", "须前往宗门总坛或分堂方可拜入")
          : null;

  const visualMeta = data !== null ? resolveSectVisualMeta(data.key, data.name, data.alignment) : null;
  const disabledAll = busyCmd || locked;
  const localOwnerSectId = placeQuery.data?.owner_sect_id?.trim() ?? "";
  const localSectName =
    localOwnerSectId.length > 0
      ? (liveSects[localOwnerSectId]?.name ??
          dynamicCatalog.find((c) => c.sectId === localOwnerSectId)?.name ??
          localOwnerSectId)
      : null;
  const otherLocalSectNames =
    playerLocationId !== null
      ? Object.values(liveSects)
          .filter((s) => s.hq_place_id === playerLocationId && s.sect_id !== localOwnerSectId)
          .map((s) => s.name)
      : [];
  const heroArtUrl =
    hqPlaceId !== null && hqPlaceId.length > 0
      ? resolvePlaceArt(hqPlaceId)
      : (visualMeta?.bannerUrl ?? "/assets/art/ui_banners/event_sect.png");

  useEffect(() => {
    if (!isRogueOverview && heroArtUrl.length > 0) {
      warmImageUrls([heroArtUrl, "/assets/art/ui_banners/event_sect.png"]);
    }
  }, [heroArtUrl, isRogueOverview]);

  const joinBtnTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: `ui:sect:join:${data?.sect_id ?? "none"}`,
    disabled: joinBlockedReason === null,
    placement: "top-left",
    inlineFallback:
      joinBlockedReason !== null
        ? buildInlineTooltip(
            `ui:sect:join:${data?.sect_id ?? "none"}`,
            trSect(lang, "Cannot Join Sect", "Chưa thể gia nhập", "暂不可拜入"),
            joinBlockedReason,
          )
        : undefined,
  });
  const kpiTip = (key: string, title: string, body: string) =>
    createTooltipTriggerProps<HTMLDivElement>({
      entityKey: key,
      placement: "bottom-left",
      inlineFallback: buildInlineTooltip(key, title, body),
    });

  const tabs: ReadonlyArray<{ readonly id: SectTabId; readonly en: string; readonly vi: string; readonly zh: string; readonly icon: string }> = [
    { id: "overview", en: "Overview", vi: "Tổng quan", zh: "总览", icon: "/assets/icons/ui/win_sect.png" },
    { id: "great", en: "Great Sects", vi: "Đại Tông Môn", zh: "大宗门", icon: "/assets/icons/ui/sect_founded.png" },
    { id: "diplomacy", en: "Diplomacy", vi: "Ngoại giao", zh: "外交", icon: "/assets/icons/ui/win_relationships.png" },
    { id: "works", en: "Treasury & Works", vi: "Quốc khố & Công trình", zh: "国库与营造", icon: "/assets/icons/ui/win_economy.png" },
  ];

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
      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
        </div>
      )}

      {data !== null && visualMeta !== null && isRogueOverview && (
        <SectRogueView
          activeSectId={data.sect_id}
          activeMemberCount={data.member_count}
          liveSects={liveSects}
          catalog={dynamicCatalog}
          playerLocationId={playerLocationId}
          localSectName={localSectName}
          otherLocalSectNames={otherLocalSectNames}
          busy={busyCmd}
          locked={locked}
          lang={lang}
          onInspectSect={(sid) => {
            setSelectedSectId(sid);
            setActiveTab("overview");
          }}
          onTravelToSeat={handleTravelToSeat}
        />
      )}

      {data !== null && visualMeta !== null && !isRogueOverview && (
        <>
          <div
            data-testid="sect-detail-hero"
            style={{
              display: "flex",
              alignItems: "center",
              gap: 10,
              padding: "6px 8px",
              borderRadius: 2,
              border: "1px solid var(--ttd-sepia-line)",
              backgroundColor: "var(--ttd-parchment-card)",
              flexWrap: "wrap",
            }}
          >
            <div
              style={{
                width: 224,
                height: 126,
                flexShrink: 0,
                padding: 2,
                borderRadius: 2,
                overflow: "hidden",
                border: "2px solid var(--ttd-brass-bright)",
                backgroundColor: "var(--ttd-lacquer-deep)",
              }}
            >
              <img
                src={heroArtUrl}
                alt={data.name}
                width={220}
                height={122}
                decoding="sync"
                style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 38%", display: "block" }}
              />
            </div>

            <div style={{ flex: 1, minWidth: 200, display: "flex", flexDirection: "column", gap: 6 }}>
              <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
                <div style={{ display: "flex", alignItems: "center", gap: 8, minWidth: 0, flexWrap: "wrap" }}>
                  {isRoguePlayer && (
                    <button type="button" className="ttd-wood-btn" data-testid="btn-sect-back-rogue" onClick={() => setSelectedSectId("")}>
                      ← {trSect(lang, "All Great Sects", "Đại Tông Môn", "大宗门")}
                    </button>
                  )}
                  <h2
                    style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", fontWeight: 700, color: "var(--ttd-ink-dark)", lineHeight: 1.15 }}
                    data-testid="sect-name"
                  >
                    {data.name}
                    {visualMeta.hanzi.length > 0 && (
                      <span style={{ marginLeft: 6, fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", fontWeight: 500 }}>{visualMeta.hanzi}</span>
                    )}
                    {data.hegemony_rank > 0 && (
                      <span style={{ marginLeft: 6, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-gilt)" }}>#{data.hegemony_rank}</span>
                    )}
                  </h2>
                </div>
                <span
                  data-testid="sect-alignment-badge"
                  style={{
                    padding: "2px 8px",
                    borderRadius: 2,
                    border: "1px solid var(--ttd-brass-dim)",
                    backgroundColor: "var(--ttd-parchment-well)",
                    fontSize: "var(--ttd-text-xs)",
                    fontWeight: 700,
                    color: visualMeta.accentVar,
                  }}
                >
                  {formatSectAlignment(data.alignment, lang)}
                </span>
              </div>

              <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 6 }}>
                <span
                  data-testid="sect-membership-badge"
                  style={{
                    display: "inline-flex",
                    alignItems: "center",
                    gap: 4,
                    padding: "2px 8px",
                    borderRadius: 2,
                    border: "1px solid var(--ttd-sepia-line)",
                    backgroundColor: "var(--ttd-parchment-well)",
                    fontSize: "var(--ttd-text-xs)",
                    color: "var(--ttd-ink-dark)",
                  }}
                >
                  <img src="/assets/icons/hud/res_sect.png" alt="" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                  {data.player_is_member ? (
                    trSect(lang, "Sect Member", "Đệ tử bản tông", "本宗弟子")
                  ) : playerSectId !== null ? (
                    <span>
                      {trSect(lang, "Member of ", "Thuộc ", "隶属 ")}
                      <EntityLink entityKey={playerSectId} label={playerSectName ?? playerSectId} targetKind="sect" />
                    </span>
                  ) : (
                    trSect(lang, "You belong to no sect (tán tu).", "Bạn là tán tu (chưa nhập tông).", "你尚未加入任何宗门（散修）。")
                  )}
                </span>
                {data.player_is_member && (
                  <div
                    data-testid="sect-member-status-strip"
                    style={{ display: "inline-flex", flexWrap: "wrap", gap: 6, fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}
                  >
                    <span style={{ padding: "2px 7px", borderRadius: 2, border: "1px solid var(--ttd-brass-dim)", backgroundColor: "var(--ttd-row-paper)" }}>
                      <strong>{trSect(lang, "Rank:", "Chức:", "职：")}</strong> {formatSectRank(player?.sect_rank_id ?? player?.sect_rank, lang)}
                    </span>
                    <span style={{ padding: "2px 7px", borderRadius: 2, border: "1px solid var(--ttd-brass-dim)", backgroundColor: "var(--ttd-row-paper)" }}>
                      <strong>{trSect(lang, "Contribution:", "Cống hiến:", "贡献：")}</strong> {formatNum(data.player_contribution ?? 0, 0)}
                    </span>
                    <span style={{ padding: "2px 7px", borderRadius: 2, border: "1px solid var(--ttd-brass-dim)", backgroundColor: "var(--ttd-row-paper)" }}>
                      <strong>{trSect(lang, "Standing:", "Uy tín:", "声望：")}</strong> {formatNum(data.player_standing ?? 0, 0)}
                    </span>
                  </div>
                )}
              </div>
            </div>
          </div>

          <div style={{ display: "grid", gridTemplateColumns: "repeat(4, minmax(0, 1fr))", gap: 4 }}>
            <div {...kpiTip("ui:sect:kpi:treasury", trSect(lang, "Treasury", "Quốc khố", "国库"), trSect(lang, "Liquid Spirit Stones held by this sect's treasury.", "Linh thạch hiện có trong quốc khố tông môn.", "宗门国库当前可用灵石。"))} style={{ ...PANEL_KPI_STYLE, padding: "4px 7px" }}>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>{trSect(lang, "Treasury", "Quốc khố", "国库")}</span>
              <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }} data-testid="sect-treasury">{formatLt(data.treasury_lt)}</span>
            </div>
            <div {...kpiTip("ui:sect:kpi:income", trSect(lang, "Income/season", "Thu/mùa", "季入"), trSect(lang, "Gross Spirit Stone income collected each season.", "Tổng linh thạch thu được mỗi mùa.", "宗门每季总灵石收入。"))} style={{ ...PANEL_KPI_STYLE, padding: "4px 7px" }}>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>{trSect(lang, "Income/season", "Thu/mùa", "季入")}</span>
              <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-dark)" }}>{formatLt(data.gross_income_lt)}</span>
            </div>
            <div {...kpiTip("ui:sect:kpi:members", trSect(lang, "Members", "Đệ tử", "弟子"), trSect(lang, "Living disciples compared to sect capacity.", "Số đệ tử còn sống so với sức chứa tông môn.", "在世弟子数与宗门容量。"))} style={{ ...PANEL_KPI_STYLE, padding: "4px 7px" }}>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>{trSect(lang, "Members", "Đệ tử", "弟子")}</span>
              <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-dark)" }}>{data.member_count} / {formatNum(data.capacity, 0)}</span>
            </div>
            <div {...kpiTip("ui:sect:kpi:head", trSect(lang, "Sect Head", "Tông chủ", "宗主"), trSect(lang, "Current leader overseeing sect decrees and succession.", "Tông chủ đương nhiệm nắm giữ quyền điều hành tông môn.", "现任宗主，执掌宗门政令与传承。"))} style={{ ...PANEL_KPI_STYLE, padding: "4px 7px" }}>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>{trSect(lang, "Sect Head", "Tông chủ", "宗主")}</span>
              <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                {data.leader_id !== null && data.leader_id.trim().length > 0 ? (
                  <EntityLink entityKey={data.leader_id} label={data.leader_name?.trim() || data.leader_id} targetKind="character" />
                ) : "—"}
              </span>
            </div>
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
                  <button type="button" className="ttd-wood-btn" disabled={disabledAll} data-testid="btn-sect-promote" onClick={() => void runAction(() => dispatchWindowCommand({ kind: "sect_promote", target_id: null }), playSectRankBellSfx)}>
                    {trSect(lang, "Promote", "Thăng cấp", "晋升")}
                  </button>
                  <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={disabledAll} data-testid="btn-sect-leave" onClick={() => setLeaveConfirmOpen(true)}>
                    {trSect(lang, "Leave", "Rời tông", "离开宗门")}
                  </button>
                </>
              ) : (
                <span style={{ display: "inline-flex" }} {...joinBtnTip}>
                  <button type="button" className="ttd-wood-btn" disabled={disabledAll || !canJoin} data-testid="btn-sect-join" onClick={() => void runAction(() => dispatchWindowCommand({ kind: "join_sect", sect_id: data.sect_id }))}>
                    {trSect(lang, "Join Sect", "Gia nhập", "拜入宗门")}
                  </button>
                </span>
              )}
            </div>
          </div>

          {!data.player_is_member && joinBlockedReason !== null && (
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }} data-testid="sect-join-reason">
              {joinBlockedReason}
            </div>
          )}

          {leaveConfirmOpen && data.player_is_member && (
            <SectLeaveConfirmDialog
              sectName={data.name}
              busy={disabledAll}
              lang={lang}
              onCancel={() => setLeaveConfirmOpen(false)}
              onConfirm={() => {
                setLeaveConfirmOpen(false);
                void runAction(() => dispatchWindowCommand({ kind: "leave_sect" }));
              }}
            />
          )}

          {activeTab === "overview" && (
            <SectRosterSection
              members={data.members}
              isSectHead={isSectHead}
              playerIsMember={data.player_is_member}
              playerPersonId={player?.person_id ?? null}
              disabledAll={disabledAll}
              lang={lang}
              onPromoteMember={(personId) =>
                void runAction(
                  () => dispatchWindowCommand({ kind: "sect_promote", target_id: personId }),
                  playSectRankBellSfx,
                )
              }
            />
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
              onInspectSect={(sid) => {
                setSelectedSectId(sid);
                setActiveTab("overview");
              }}
              onTravelToSeat={handleTravelToSeat}
              lang={lang}
            />
          )}

          {activeTab === "diplomacy" && (
            <SectDiplomacyTab
              data={data}
              playerPersonId={player?.person_id ?? null}
              playerRealmIndex={player?.realm_index ?? null}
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
              busy={busyCmd}
              locked={locked}
              lang={lang}
              onRunAction={runAction}
            />
          )}

          {activeTab === "works" && (
            <div style={{ display: "flex", flexDirection: "column", gap: 7 }}>
              <SectTreasuryShop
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
                busy={busyCmd}
                locked={locked}
                lang={lang}
                {...(data.treasury_shop !== undefined ? { treasuryShop: data.treasury_shop } : {})}
                {...(data.cong_phap_manuals !== undefined ? { congPhapManuals: data.cong_phap_manuals } : {})}
                onRunAction={runAction}
              />
              <SectWorksSection
                sectId={data.sect_id}
                works={data.works}
                levers={displayedLevers}
                pinnableWonders={data.pinnable_wonders}
                pinnedWonderId={data.pinned_wonder_id ?? null}
                pinnedWorkKey={data.pinned_work_key ?? null}
                canLeadSect={canLeadSect}
                canAdjustLevers={canDiplomacy}
                isSectHead={isSectHead}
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
