/**
 * Auto-registered `sect` panel implementing v1 `05_sect.png` warm parchment parity.
 *
 * - P0-2: 2-step Leave confirmation defaulting to penalty-free voluntary leave (never 1-click expulsion).
 * - Live member counts across all 7 Great Sects via `fetchWindowView`.
 * - Honest player sect membership display + seat check gate on Join Sect.
 * - Real travel wiring for "Visit the seat...", plus `sect_diplomacy`, `sect_buy_item`, `sect_learn_manual`.
 */

import { useEffect, useState } from "react";
import type { CharacterView, SectMemberRowDto, SectView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { PANEL_CARD_STYLE, PANEL_KPI_STYLE, PANEL_TAB_STYLE } from "../../components/panel_styles.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  NOTICE_STYLE,
  VirtualList,
  WindowTooltipPortal,
  dispatchWindowCommand,
  fetchWindowView,
  formatLt,
  formatNum,
  formatRealm,
  navigateToWindow,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import { SectDiplomacyTab, SectLeaveConfirmDialog } from "./SectActionDialogs.js";
import { SectGreatList } from "./SectGreatList.js";
import { SectTreasuryShop } from "./SectTreasuryShop.js";
import {
  GREAT_SECTS_CATALOG,
  formatSectRank,
  resolveSectVisualMeta,
  trSect,
} from "./sect_helpers.js";

export const route: WindowRouteMeta = {
  kind: "sect",
  surface: "panel",
  hotkey: "s",
  titleKey: "ui.sect.title",
};

type SectTabId = "overview" | "great" | "diplomacy" | "works";

function SectPanel({ subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const resolvedSectId = useResolvedSubject("sect", subject);
  const [selectedSectId, setSelectedSectId] = useState("");
  const [activeTab, setActiveTab] = useState<SectTabId>("overview");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  const [leaveConfirmOpen, setLeaveConfirmOpen] = useState(false);
  const [leaveMode, setLeaveMode] = useState<"amicable" | "desert">("amicable");
  const [liveSects, setLiveSects] = useState<Record<string, SectView>>({});

  const effectiveSectId = selectedSectId || resolvedSectId;

  const query = useWindowQuery<SectView & { readonly kind: "sect_detail" }>(
    `sect_detail:${effectiveSectId || "default"}`,
    { kind: "sect_detail", sect_id: effectiveSectId.length > 0 ? effectiveSectId : null },
  );
  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    "character_detail:sect_player",
    { kind: "character_detail", person_id: null },
  );

  // Hydrate live member counts, alignments, and HQ seat IDs for all 7 Great Sects.
  useEffect(() => {
    let cancelled = false;
    void Promise.all(
      GREAT_SECTS_CATALOG.map((entry) =>
        fetchWindowView<SectView & { readonly kind: "sect_detail" }>({
          kind: "sect_detail",
          sect_id: entry.sectId,
        }).catch(() => null),
      ),
    ).then((results) => {
      if (cancelled) return;
      const map: Record<string, SectView> = {};
      for (const r of results) {
        if (r !== null) map[r.sect_id] = r;
      }
      setLiveSects(map);
    });
    return () => {
      cancelled = true;
    };
  }, [query.data?.member_count]);

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      query.refetch();
      playerQuery.refetch();
    }
  };

  const data = query.data;
  const player = playerQuery.data;
  const rawPlayerSectId = player?.sect_id?.trim() ?? "";
  const playerSectId = rawPlayerSectId.length > 0 ? rawPlayerSectId : null;
  const rawPlayerSectName = player?.sect_name?.trim() ?? "";
  const playerSectName = rawPlayerSectName.length > 0 ? rawPlayerSectName : playerSectId;
  const rawPlayerLocationId = player?.location_id?.trim() ?? "";
  const playerLocationId = rawPlayerLocationId.length > 0 ? rawPlayerLocationId : null;
  const rawHqPlaceId = data?.hq_place_id?.trim() ?? "";
  const hqPlaceId = rawHqPlaceId.length > 0 ? rawHqPlaceId : null;
  const atSectSeat =
    data !== null &&
    hqPlaceId !== null &&
    playerLocationId !== null &&
    hqPlaceId === playerLocationId;
  const canJoin = data !== null && !data.player_is_member && playerSectId === null && atSectSeat;
  const joinBlockedReason =
    data === null || data.player_is_member
      ? null
      : playerSectId !== null
        ? trSect(lang, `Already a member of ${playerSectName ?? playerSectId}`, `Đã thuộc ${playerSectName ?? playerSectId}`, `已隶属${playerSectName ?? playerSectId}`)
        : !atSectSeat
          ? trSect(lang, "Travel to sect seat to join", "Hãy đến sơn môn để gia nhập", "须前往宗门总坛方可拜入")
          : null;

  const visualMeta = data !== null ? resolveSectVisualMeta(data.key, data.name, data.alignment) : null;

  const tabs: ReadonlyArray<{ readonly id: SectTabId; readonly en: string; readonly vi: string; readonly zh: string; readonly icon: string }> = [
    { id: "overview", en: "Overview", vi: "Tổng quan", zh: "总览", icon: "/assets/icons/ui/win_sect.png" },
    { id: "great", en: "Great Sects", vi: "Đại Tông Môn", zh: "大宗门", icon: "/assets/icons/ui/sect_founded.png" },
    { id: "diplomacy", en: "Diplomacy", vi: "Ngoại giao", zh: "外交", icon: "/assets/icons/ui/win_relationships.png" },
    { id: "works", en: "Treasury & Works", vi: "Quốc khố & Công trình", zh: "国库与营造", icon: "/assets/icons/ui/win_economy.png" },
  ];

  const handleTravelToSeat = (hqPlaceId: string, sectName: string): void => {
    void runAction(() =>
      dispatchWindowCommand({
        kind: "run_turn_verb",
        verb: { kind: "travel" },
        count: 1,
        target_id: hqPlaceId,
      }).then((res) =>
        res.ok
          ? { ...res, message: trSect(lang, `Traveled to ${sectName} seat`, `Đã tới sơn môn ${sectName}`, `已前往${sectName}总坛`) }
          : res,
      ),
    );
  };

  const renderMember = (m: SectMemberRowDto) => {
    const rankLabel = formatSectRank(m.rank);
    const isLeader = rankLabel === "Tông Chủ";
    const isSenior = isLeader || rankLabel === "Đại Trưởng Lão" || rankLabel === "Trưởng Lão";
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
          fontSize: 11.5,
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
            fontSize: 10,
            fontWeight: 600,
            whiteSpace: "nowrap",
          }}
        >
          {rankLabel}
        </span>
        <span style={{ fontSize: 10.5, color: "var(--ttd-ink-muted)", whiteSpace: "nowrap" }}>
          {formatRealm(m.realm_index, lang)}
        </span>
        <span style={{ fontSize: 10.5, fontWeight: 700, color: "var(--ttd-ink-gilt)", minWidth: 32, textAlign: "right" }}>
          {formatNum(m.age, 0)}y
        </span>
      </div>
    );
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6, color: "var(--ttd-ink-dark)" }} data-testid="window-sect">
      <WindowTooltipPortal />

      {cmdStatus !== null && (
        <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="sect-command-status">
          {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
          {cmdStatus.message}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>{trSect(lang, "Loading sect records...", "Đang tải hồ sơ tông môn...", "正在载入宗门档案...")}</div>
      )}
      {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}

      {data !== null && visualMeta !== null && (
        <>
          {/* Top v1 status line */}
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
            <h2
              style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: 19, fontWeight: 700, color: "var(--ttd-ink-dark)", lineHeight: 1.15 }}
              data-testid="sect-name"
            >
              {data.name}
              {visualMeta.hanzi.length > 0 && (
                <span style={{ marginLeft: 6, fontSize: 14, color: "var(--ttd-ink-muted)", fontWeight: 500 }}>{visualMeta.hanzi}</span>
              )}
              {data.hegemony_rank > 0 && (
                <span
                  style={{ marginLeft: 6, fontSize: 12, color: "var(--ttd-ink-gilt)" }}
                  title={trSect(lang, `Hegemony Rank #${data.hegemony_rank}`, `Hạng Bá Quyền #${data.hegemony_rank}`, `霸权排名 #${data.hegemony_rank}`)}
                >
                  #{data.hegemony_rank}
                </span>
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
                fontSize: 11,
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

          {/* 4-KPI slim strip */}
          <div style={{ display: "grid", gridTemplateColumns: "repeat(4, minmax(0, 1fr))", gap: 4 }}>
            <div style={{ ...PANEL_KPI_STYLE, padding: "3px 6px" }}>
              <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
                {trSect(lang, "Treasury", "Quốc khố", "国库")}
              </span>
              <span style={{ fontSize: 12, fontWeight: 700, color: "var(--ttd-ink-gilt)" }} data-testid="sect-treasury">
                {formatLt(data.treasury_lt)}
              </span>
            </div>
            <div style={{ ...PANEL_KPI_STYLE, padding: "3px 6px" }}>
              <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
                {trSect(lang, "Income/s", "Thu/mùa", "季入")}
              </span>
              <span style={{ fontSize: 12, fontWeight: 700, color: "var(--ttd-ink-dark)" }}>{formatLt(data.gross_income_lt)}</span>
            </div>
            <div style={{ ...PANEL_KPI_STYLE, padding: "3px 6px" }}>
              <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
                {trSect(lang, "Members", "Đệ tử", "弟子")}
              </span>
              <span style={{ fontSize: 12, fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
                {data.member_count} / {formatNum(data.capacity, 0)}
              </span>
            </div>
            <div style={{ ...PANEL_KPI_STYLE, padding: "3px 6px" }}>
              <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
                {trSect(lang, "Sect Head", "Tông chủ", "宗主")}
              </span>
              <span style={{ fontSize: 11.5, fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                {data.leader_id !== null && data.leader_id.trim().length > 0 ? (
                  <EntityLink entityKey={data.leader_id} label={(data.leader_name?.trim() || data.leader_id)} targetKind="character" />
                ) : "—"}
              </span>
            </div>
          </div>

          {/* Tabs + Join/Promote/Leave (with P0-2 confirmation!) */}
          <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 4 }}>
            {tabs.map((tab) => {
              const active = activeTab === tab.id;
              return (
                <button
                  key={tab.id}
                  type="button"
                  onClick={() => setActiveTab(tab.id)}
                  data-testid={`sect-tab-${tab.id}`}
                  style={{
                    ...PANEL_TAB_STYLE,
                    border: active ? "1px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-sepia-line)",
                    backgroundColor: active ? "var(--ttd-tab-active-bg)" : "var(--ttd-parchment-tab)",
                    color: active ? "var(--ttd-tab-active-fg)" : "var(--ttd-ink-dark)",
                    fontSize: 11,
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
                    disabled={busyCmd}
                    data-testid="btn-sect-promote"
                    onClick={() => void runAction(() => dispatchWindowCommand({ kind: "sect_promote", target_id: null }))}
                  >
                    {trSect(lang, "Promote", "Thăng cấp", "晋升")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busyCmd}
                    data-testid="btn-sect-leave"
                    onClick={() => {
                      setLeaveMode("amicable");
                      setLeaveConfirmOpen(true);
                    }}
                  >
                    {trSect(lang, "Leave", "Rời tông", "离开宗门")}
                  </button>
                </>
              ) : (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-active"
                  disabled={busyCmd || !canJoin}
                  title={joinBlockedReason ?? undefined}
                  data-testid="btn-sect-join"
                  onClick={() => void runAction(() => dispatchWindowCommand({ kind: "join_sect", sect_id: data.sect_id }))}
                >
                  {trSect(lang, "Join Sect", "Gia nhập", "拜入宗门")}
                </button>
              )}
            </div>
          </div>

          {/* Seat/membership gate note when Join is disabled */}
          {!data.player_is_member && joinBlockedReason !== null && (
            <div style={{ fontSize: 10.5, color: "var(--ttd-ink-muted)", fontStyle: "italic" }} data-testid="sect-join-reason">
              {joinBlockedReason}
            </div>
          )}

          {/* P0-2 Confirmation step for leaving a sect (never 1-click expulsion!) */}
          {leaveConfirmOpen && data.player_is_member && (
            <SectLeaveConfirmDialog
              sectName={data.name}
              leaveMode={leaveMode}
              busy={busyCmd}
              lang={lang}
              onChangeMode={setLeaveMode}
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
                busy={busyCmd}
                maxVisible={2}
                onShowAll={() => setActiveTab("great")}
                onInspectSect={(sid) => setSelectedSectId(sid)}
                onTravelToSeat={handleTravelToSeat}
                lang={lang}
              />

              <section style={{ ...PANEL_CARD_STYLE, padding: "6px 8px", gap: 4 }}>
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontFamily: "var(--ttd-font-heading)", fontSize: 13, fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
                  <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
                    <img src="/assets/icons/ui/sect_members.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
                    {trSect(lang, "MEMBER ROSTER", "DANH SÁCH ĐỆ TỬ", "门人名册")}
                  </span>
                  <span style={{ fontSize: 10.5, fontFamily: "var(--ttd-font-body)", color: "var(--ttd-ink-muted)" }}>{data.members.length}</span>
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
              busy={busyCmd}
              onInspectSect={(sid) => {
                setSelectedSectId(sid);
                setActiveTab("overview");
              }}
              onTravelToSeat={handleTravelToSeat}
              lang={lang}
            />
          )}

          {activeTab === "diplomacy" && (
            <SectDiplomacyTab data={data} busy={busyCmd} lang={lang} onRunAction={runAction} />
          )}

          {activeTab === "works" && (
            <div style={{ display: "flex", flexDirection: "column", gap: 7 }}>
              <SectTreasuryShop
                sectKey={data.key}
                isMember={data.player_is_member}
                busy={busyCmd}
                lang={lang}
                onRunAction={runAction}
              />
              <section style={PANEL_CARD_STYLE}>
                <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 13.5, fontWeight: 700, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
                  {trSect(lang, "INSTITUTIONAL WORKS & POLICY", "CÔNG TRÌNH & CHÍNH SÁCH", "宗门营造与政令")}
                </div>
                {data.works.length === 0 && data.levers.length === 0 ? (
                  <div style={{ fontSize: 11.5, color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
                    {trSect(lang, "No active construction works or editable levers.", "Hiện chưa có công trình hay chính sách.", "暂无在建工程或政令。")}
                  </div>
                ) : (
                  <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
                    {data.works.map((work) => {
                      const pct = work.due_lt > 0 ? Math.min(100, (work.saved_lt / work.due_lt) * 100) : 0;
                      return (
                        <div key={work.id} style={{ display: "flex", flexDirection: "column", gap: 3 }}>
                          <div style={{ display: "flex", justifyContent: "space-between", fontSize: 11.5 }}>
                            <strong>{work.label}</strong>
                            <span style={{ color: "var(--ttd-ink-gilt)" }}>{formatLt(work.saved_lt)} / {formatLt(work.due_lt)}</span>
                          </div>
                          <div style={{ height: 6, backgroundColor: "var(--ttd-lacquer-deep)", borderRadius: 2, overflow: "hidden" }}>
                            <div style={{ width: `${pct}%`, height: "100%", backgroundColor: "var(--ttd-cult-bar-fill)" }} />
                          </div>
                        </div>
                      );
                    })}
                    {data.levers.map((lever) => (
                      <div key={lever.id} style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, fontSize: 11.5 }}>
                        <span>{lever.label}</span>
                        <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
                          <button
                            type="button"
                            className="ttd-btn ttd-btn-compact"
                            disabled={busyCmd}
                            onClick={() => void runAction(() => dispatchWindowCommand({ kind: "sect_lever", lever_id: lever.id, value: Math.max(lever.min, Number((lever.value - 0.1).toFixed(2))) }))}
                          >
                            −
                          </button>
                          <span style={{ minWidth: 34, textAlign: "center", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>{formatNum(lever.value, 2)}</span>
                          <button
                            type="button"
                            className="ttd-btn ttd-btn-compact"
                            disabled={busyCmd}
                            onClick={() => void runAction(() => dispatchWindowCommand({ kind: "sect_lever", lever_id: lever.id, value: Math.min(lever.max, Number((lever.value + 0.1).toFixed(2))) }))}
                          >
                            +
                          </button>
                        </div>
                      </div>
                    ))}
                  </div>
                )}
              </section>
            </div>
          )}

          {/* Bottom quick-links bar */}
          <div style={{ display: "flex", alignItems: "center", gap: 6, paddingTop: 4, borderTop: "1px solid var(--ttd-sepia-line)", flexShrink: 0 }}>
            <button
              type="button"
              onClick={() => navigateToWindow("character")}
              style={{ display: "inline-flex", alignItems: "center", gap: 5, padding: "4px 10px", borderRadius: 3, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-tab-active-bg)", color: "var(--ttd-gold-tab)", fontFamily: "var(--ttd-font-body)", fontSize: 11.5, fontWeight: 600, cursor: "pointer" }}
            >
              <img src="/assets/icons/ui/win_character.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
              {trSect(lang, "Character ›", "Nhân Vật ›", "人物 ›")}
            </button>
            <button
              type="button"
              onClick={() => navigateToWindow("provinces")}
              style={{ display: "inline-flex", alignItems: "center", gap: 5, padding: "4px 10px", borderRadius: 3, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-tab-active-bg)", color: "var(--ttd-gold-tab)", fontFamily: "var(--ttd-font-body)", fontSize: 11.5, fontWeight: 600, cursor: "pointer" }}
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
