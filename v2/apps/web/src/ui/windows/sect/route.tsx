/**
 * Auto-registered `sect` panel implementing v1 `05_sect.png` warm parchment parity.
 *
 * Fixes RC08-P0-16 (`canLeadSect`/`canDiplomacy`/`canPullLevers` canonical + localized matching),
 * RC08-P0-17 (real `sects_teaching.json` + `crafting_diagrams.json` treasury shop),
 * RC08-P1-44 (revision-keyed hydration, branch-hall seat check, `places` nav, localized ranks),
 * RC08-P1-47 (`locked`), RC08-P3-09 (ARIA `tablist`/`tab` + removed redundant tooltip portal),
 * and RC08-P3-10 (dynamic Great Sects catalog merged from `world_legends`).
 */

import { useEffect, useState } from "react";
import type { CharacterView, PlaceDetailView, SectMemberRowDto, SectView, WorldLegendsView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { PANEL_CARD_STYLE, PANEL_KPI_STYLE, PANEL_TAB_STYLE } from "../../components/panel_styles.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  NOTICE_STYLE,
  VirtualList,
  dispatchWindowCommand,
  formatLt,
  formatNum,
  formatRealm,
  formatUserCommandError,
  navigateToWindow,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
  type WindowCommandResult,
} from "../../components/index.js";
import { SectDiplomacyTab, SectLeaveConfirmDialog } from "./SectActionDialogs.js";
import { SectGreatList } from "./SectGreatList.js";
import {
  SectTreasuryShop,
  type SectCongPhapManualLike,
  type SectShopItemLike,
} from "./SectTreasuryShop.js";
import { SectWorksSection } from "./SectWorksSection.js";
import {
  formatSectRank,
  isSectDiplomacyRank,
  isSectHeadRank,
  isSectLeadRank,
  isSectRallyBannerRank,
  normalizeSectRankId,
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
  const { dynamicCatalog, liveSects, presetLeversBySect } = useSectCatalogData(
    legendsQuery.data?.great_powers,
    data,
    activeTab,
    revision,
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) {
      query.refetch();
      playerQuery.refetch();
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
  const rawPlayerSectId = player?.sect_id?.trim() ?? "";
  const playerSectId = rawPlayerSectId.length > 0 ? rawPlayerSectId : null;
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

  const tabs: ReadonlyArray<{ readonly id: SectTabId; readonly en: string; readonly vi: string; readonly zh: string; readonly icon: string }> = [
    { id: "overview", en: "Overview", vi: "Tổng quan", zh: "总览", icon: "/assets/icons/ui/win_sect.png" },
    { id: "great", en: "Great Sects", vi: "Đại Tông Môn", zh: "大宗门", icon: "/assets/icons/ui/sect_founded.png" },
    { id: "diplomacy", en: "Diplomacy", vi: "Ngoại giao", zh: "外交", icon: "/assets/icons/ui/win_relationships.png" },
    { id: "works", en: "Treasury & Works", vi: "Quốc khố & Công trình", zh: "国库与营造", icon: "/assets/icons/ui/win_economy.png" },
  ];

  const handleTravelToSeat = (targetPlaceId: string, sectName: string): void => {
    void runAction(() =>
      dispatchWindowCommand({
        kind: "run_turn_verb",
        verb: { kind: "travel" },
        count: 1,
        target_id: targetPlaceId,
      }).then((res) =>
        res.ok
          ? { ...res, message: trSect(lang, `Traveled to ${sectName} seat`, `Đã tới sơn môn ${sectName}`, `已前往${sectName}总坛`) }
          : res,
      ),
    );
  };

  const renderMember = (m: SectMemberRowDto) => {
    const rankSlug = normalizeSectRankId(m.rank);
    const rankLabel = formatSectRank(m.rank, lang);
    const isLeader = rankSlug === "tong_chu";
    const isSenior = isLeader || rankSlug === "pho_tong_chu" || rankSlug === "dai_truong_lao" || rankSlug === "truong_lao" || rankSlug === "thai_thuong";
    return (
      <div
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 6,
          padding: "4px 8px",
          borderBottom: "1px solid var(--ttd-parchment-border)",
          backgroundColor: isLeader ? "var(--ttd-parchment-card)" : "var(--ttd-parchment-light)",
          fontSize: "var(--ttd-text-compact)",
          fontVariantNumeric: "tabular-nums",
          color: "var(--ttd-ink-dark)",
        }}
      >
        <div style={{ flex: 1, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
          <EntityLink entityKey={m.person_id} label={m.name} targetKind="character" />
        </div>
        <span
          style={{
            padding: "0 5px",
            borderRadius: 2,
            border: `1px solid ${isSenior ? "var(--ttd-sepia-line)" : "var(--ttd-parchment-border)"}`,
            backgroundColor: isLeader ? "var(--ttd-tab-active-bg)" : "var(--ttd-parchment-tab)",
            color: isLeader ? "var(--ttd-gold-tab)" : "var(--ttd-ink-dark)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 600,
            whiteSpace: "nowrap",
          }}
        >
          {rankLabel}
        </span>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", whiteSpace: "nowrap" }}>
          {formatRealm(m.realm_index, lang)}
        </span>
        <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", minWidth: 32, textAlign: "right" }}>
          {formatNum(m.age, 0)}y
        </span>
      </div>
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

      {data !== null && visualMeta !== null && (
        <>
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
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
            <span
              data-testid="sect-membership-badge"
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 4,
                padding: "2px 8px",
                borderRadius: 3,
                border: "1px solid var(--ttd-sepia-line)",
                backgroundColor: "var(--ttd-parchment-card)",
                fontSize: "var(--ttd-text-xs)",
                color: "var(--ttd-ink-dark)",
              }}
            >
              <img src="/assets/icons/hud/res_sect.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
              {data.player_is_member ? (
                trSect(lang, "Sect Member", "Đệ tử bản tông", "本宗弟子")
              ) : playerSectId !== null ? (
                <span>
                  {trSect(lang, "Member of ", "Thuộc ", "隶属 ")}
                  <EntityLink entityKey={playerSectId} label={playerSectName ?? playerSectId} targetKind="sect" />
                </span>
              ) : (
                trSect(lang, "You belong to no sect.", "Bạn chưa gia nhập tông môn.", "你尚未加入任何宗门。")
              )}
            </span>
          </div>

          <div style={{ display: "grid", gridTemplateColumns: "repeat(4, minmax(0, 1fr))", gap: 4 }}>
            <div style={{ ...PANEL_KPI_STYLE, padding: "3px 6px" }}>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
                {trSect(lang, "Treasury", "Quốc khố", "国库")}
              </span>
              <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }} data-testid="sect-treasury">
                {formatLt(data.treasury_lt)}
              </span>
            </div>
            <div style={{ ...PANEL_KPI_STYLE, padding: "3px 6px" }}>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
                {trSect(lang, "Income/s", "Thu/mùa", "季入")}
              </span>
              <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-dark)" }}>{formatLt(data.gross_income_lt)}</span>
            </div>
            <div style={{ ...PANEL_KPI_STYLE, padding: "3px 6px" }}>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
                {trSect(lang, "Members", "Đệ tử", "弟子")}
              </span>
              <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
                {data.member_count} / {formatNum(data.capacity, 0)}
              </span>
            </div>
            <div style={{ ...PANEL_KPI_STYLE, padding: "3px 6px" }}>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
                {trSect(lang, "Sect Head", "Tông chủ", "宗主")}
              </span>
              <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                {data.leader_id !== null && data.leader_id.trim().length > 0 ? (
                  <EntityLink entityKey={data.leader_id} label={data.leader_name?.trim() || data.leader_id} targetKind="character" />
                ) : "—"}
              </span>
            </div>
          </div>

          <div role="tablist" aria-label={trSect(lang, "Sect tabs", "Mục tông môn", "宗门分页")} style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 4 }}>
            {tabs.map((tab) => {
              const active = activeTab === tab.id;
              return (
                <button
                  key={tab.id}
                  type="button"
                  role="tab"
                  aria-selected={active}
                  onClick={() => {
                    playUiCue("tab_switch");
                    setActiveTab(tab.id);
                  }}
                  data-testid={`sect-tab-${tab.id}`}
                  style={{
                    ...PANEL_TAB_STYLE,
                    border: active ? "1px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-sepia-line)",
                    backgroundColor: active ? "var(--ttd-tab-active-bg)" : "var(--ttd-parchment-tab)",
                    color: active ? "var(--ttd-tab-active-fg)" : "var(--ttd-ink-dark)",
                    fontSize: "var(--ttd-text-xs)",
                    padding: "3px 7px",
                  }}
                >
                  <img src={tab.icon} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                  {trSect(lang, tab.en, tab.vi, tab.zh)}
                </button>
              );
            })}
            <div style={{ marginLeft: "auto", display: "flex", alignItems: "center", gap: 4 }}>
              {data.player_is_member ? (
                <>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={disabledAll}
                    data-testid="btn-sect-promote"
                    onClick={() => void runAction(() => dispatchWindowCommand({ kind: "sect_promote", target_id: null }))}
                  >
                    {trSect(lang, "Promote", "Thăng cấp", "晋升")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={disabledAll}
                    data-testid="btn-sect-leave"
                    onClick={() => setLeaveConfirmOpen(true)}
                  >
                    {trSect(lang, "Leave", "Rời tông", "离开宗门")}
                  </button>
                </>
              ) : (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-active"
                  disabled={disabledAll || !canJoin}
                  title={joinBlockedReason ?? undefined}
                  data-testid="btn-sect-join"
                  onClick={() => void runAction(() => dispatchWindowCommand({ kind: "join_sect", sect_id: data.sect_id }))}
                >
                  {trSect(lang, "Join Sect", "Gia nhập", "拜入宗门")}
                </button>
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
            <>
              <SectGreatList
                activeSectId={data.sect_id}
                activeMemberCount={data.member_count}
                liveSects={liveSects}
                catalog={dynamicCatalog}
                playerLocationId={playerLocationId}
                busy={busyCmd}
                locked={locked}
                maxVisible={2}
                onShowAll={() => setActiveTab("great")}
                onInspectSect={(sid) => setSelectedSectId(sid)}
                onTravelToSeat={handleTravelToSeat}
                lang={lang}
              />

              <section style={{ ...PANEL_CARD_STYLE, padding: "6px 8px", gap: 4 }}>
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
                  <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
                    <img src="/assets/icons/ui/sect_members.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
                    {trSect(lang, "MEMBER ROSTER", "DANH SÁCH ĐỆ TỬ", "门人名册")}
                  </span>
                  <span style={{ fontSize: "var(--ttd-text-xs)", fontFamily: "var(--ttd-font-body)", color: "var(--ttd-ink-muted)" }}>{data.members.length}</span>
                </div>
                <VirtualList
                  items={data.members}
                  estimateSize={29}
                  height={210}
                  getItemKey={(m) => m.person_id}
                  renderItem={(m) => renderMember(m)}
                  testId="sect-roster-virtual"
                  ariaLabel={trSect(lang, "Sect member roster", "Danh sách đệ tử", "门人名册")}
                  emptyState={trSect(lang, "No living members.", "Không có đệ tử còn sống.", "暂无在世弟子。")}
                />
              </section>
            </>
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
              playerExpelled={data.player_expelled}
              atSectSeat={atSectSeat}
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
                canLeadSect={canLeadSect}
                isSectHead={isSectHead}
                disabledAll={disabledAll}
                lang={lang}
                onRunAction={runAction}
              />
            </div>
          )}

          <div style={{ display: "flex", alignItems: "center", gap: 6, paddingTop: 4, borderTop: "1px solid var(--ttd-sepia-line)", flexShrink: 0 }}>
            <button
              type="button"
              onClick={() => navigateToWindow("character")}
              style={{ display: "inline-flex", alignItems: "center", gap: 5, padding: "4px 10px", borderRadius: 3, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-tab-active-bg)", color: "var(--ttd-gold-tab)", fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-compact)", fontWeight: 600, cursor: "pointer" }}
            >
              <img src="/assets/icons/ui/win_character.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
              {trSect(lang, "Character ›", "Nhân Vật ›", "人物 ›")}
            </button>
            <button
              type="button"
              onClick={() => navigateToWindow("places", hqPlaceId ?? "")}
              style={{ display: "inline-flex", alignItems: "center", gap: 5, padding: "4px 10px", borderRadius: 3, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-tab-active-bg)", color: "var(--ttd-gold-tab)", fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-compact)", fontWeight: 600, cursor: "pointer" }}
            >
              <img src="/assets/icons/ui/win_places.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
              {trSect(lang, "Places ›", "Địa Danh ›", "地点 ›")}
            </button>
          </div>
        </>
      )}
    </div>
  );
}

export default SectPanel;
