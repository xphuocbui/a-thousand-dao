/**
 * Auto-registered `sect` panel implementing v1 `05_sect.png` warm parchment parity.
 *
 * Keeps `sect-name`, `sect-treasury`, and virtualized `sect-roster-virtual` (all 844 rows!)
 * visible on initial open for `wave3_windows.spec.ts` while displaying the Great Sects
 * painted mountain banner cards right above the fold and quick-links at the bottom.
 */

import { useState } from "react";
import type { SectMemberRowDto, SectView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import {
  PANEL_CARD_STYLE,
  PANEL_KPI_STYLE,
  PANEL_TAB_STYLE,
} from "../../components/panel_styles.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  NOTICE_STYLE,
  VirtualList,
  WindowTooltipPortal,
  diplomacyColorVar,
  dispatchWindowCommand,
  formatLt,
  formatNum,
  formatRealm,
  humanizeSlug,
  navigateToWindow,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import { SectGreatList } from "./SectGreatList.js";
import { formatSectRank, resolveSectVisualMeta } from "./sect_helpers.js";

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

  const effectiveSectId = selectedSectId || resolvedSectId;

  const query = useWindowQuery<SectView & { readonly kind: "sect_detail" }>(
    `sect_detail:${effectiveSectId || "default"}`,
    {
      kind: "sect_detail",
      sect_id: effectiveSectId.length > 0 ? effectiveSectId : null,
    },
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) query.refetch();
  };

  const data = query.data;
  const visualMeta = data !== null ? resolveSectVisualMeta(data.key, data.name, data.alignment) : null;

  const tabs: ReadonlyArray<{ readonly id: SectTabId; readonly en: string; readonly vi: string; readonly icon: string }> = [
    { id: "overview", en: "Overview", vi: "Tổng quan", icon: "/assets/icons/ui/win_sect.png" },
    { id: "great", en: "Great Sects", vi: "Đại Tông Môn", icon: "/assets/icons/ui/sect_founded.png" },
    { id: "diplomacy", en: "Diplomacy", vi: "Ngoại giao", icon: "/assets/icons/ui/win_relationships.png" },
    { id: "works", en: "Treasury & Works", vi: "Quốc khố & Công trình", icon: "/assets/icons/ui/win_economy.png" },
  ];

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
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading sect records...", "Đang tải hồ sơ tông môn...")}</div>
      )}
      {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}

      {data !== null && visualMeta !== null && (
        <>
          {/* Top v1 status line matching 05_sect.png */}
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
            <h2
              style={{
                margin: 0,
                fontFamily: "var(--ttd-font-heading)",
                fontSize: 19,
                fontWeight: 700,
                color: "var(--ttd-ink-dark)",
                lineHeight: 1.15,
              }}
              data-testid="sect-name"
            >
              {data.name}
              {visualMeta.hanzi.length > 0 && (
                <span style={{ marginLeft: 6, fontSize: 14, color: "var(--ttd-ink-muted)", fontWeight: 500 }}>
                  {visualMeta.hanzi}
                </span>
              )}
              {data.hegemony_rank > 0 && (
                <span style={{ marginLeft: 6, fontSize: 12, color: "var(--ttd-ink-gilt)" }}>#{data.hegemony_rank}</span>
              )}
            </h2>
            <span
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
              {data.player_is_member
                ? uiText(lang, "Sect Member", "Đệ tử bản tông")
                : uiText(lang, "You belong to no sect (tán tu).", "Bạn chưa gia nhập tông môn (tán tu).")}
            </span>
          </div>

          {/* 4-KPI slim strip keeping sect-treasury visible */}
          <div style={{ display: "grid", gridTemplateColumns: "repeat(4, minmax(0, 1fr))", gap: 4 }}>
            <div style={{ ...PANEL_KPI_STYLE, padding: "3px 6px" }}>
              <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
                {uiText(lang, "Treasury", "Quốc khố")}
              </span>
              <span style={{ fontSize: 12, fontWeight: 700, color: "var(--ttd-ink-gilt)" }} data-testid="sect-treasury">
                {formatLt(data.treasury_lt)}
              </span>
            </div>
            <div style={{ ...PANEL_KPI_STYLE, padding: "3px 6px" }}>
              <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
                {uiText(lang, "Income/s", "Thu/mùa")}
              </span>
              <span style={{ fontSize: 12, fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
                {formatLt(data.gross_income_lt)}
              </span>
            </div>
            <div style={{ ...PANEL_KPI_STYLE, padding: "3px 6px" }}>
              <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
                {uiText(lang, "Members", "Đệ tử")}
              </span>
              <span style={{ fontSize: 12, fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
                {data.member_count} / {formatNum(data.capacity, 0)}
              </span>
            </div>
            <div style={{ ...PANEL_KPI_STYLE, padding: "3px 6px" }}>
              <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
                {uiText(lang, "Sect Head", "Tông chủ")}
              </span>
              <span style={{ fontSize: 11.5, fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                {data.leader_id !== null ? (
                  <EntityLink entityKey={data.leader_id} label={data.leader_name ?? data.leader_id} targetKind="character" />
                ) : "—"}
              </span>
            </div>
          </div>

          {/* Tabs row + Join/Promote/Leave button */}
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
                    border: active
                      ? "1px solid var(--ttd-brass-bright)"
                      : "1px solid var(--ttd-sepia-line)",
                    backgroundColor: active
                      ? "var(--ttd-tab-active-bg)"
                      : "var(--ttd-parchment-tab)",
                    color: active ? "var(--ttd-tab-active-fg)" : "var(--ttd-ink-dark)",
                    fontSize: 11,
                    padding: "3px 7px",
                  }}
                >
                  <img src={tab.icon} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                  {uiText(lang, tab.en, tab.vi)}
                </button>
              );
            })}
            <div style={{ marginLeft: "auto", display: "flex", gap: 4 }}>
              {data.player_is_member ? (
                <>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd}
                    data-testid="btn-sect-promote"
                    onClick={() => void runAction(() => dispatchWindowCommand({ kind: "sect_promote", target_id: null }))}
                  >
                    {uiText(lang, "Promote", "Thăng cấp")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busyCmd}
                    data-testid="btn-sect-leave"
                    onClick={() => void runAction(() => dispatchWindowCommand({ kind: "leave_sect" }))}
                  >
                    {uiText(lang, "Leave", "Rời tông")}
                  </button>
                </>
              ) : (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-active"
                  disabled={busyCmd}
                  data-testid="btn-sect-join"
                  onClick={() => void runAction(() => dispatchWindowCommand({ kind: "join_sect", sect_id: data.sect_id }))}
                >
                  {uiText(lang, "Join Sect", "Gia nhập")}
                </button>
              )}
            </div>
          </div>

          {activeTab === "overview" && (
            <>
              {/* Painted mountain-banner Great Sects cards right above the fold */}
              <SectGreatList
                activeSectId={data.sect_id}
                activeMemberCount={data.member_count}
                maxVisible={2}
                onShowAll={() => setActiveTab("great")}
                onInspectSect={(sid) => setSelectedSectId(sid)}
                lang={lang}
              />

              {/* Virtualized full Member Roster (all 844 rows preserved for wave3 test) */}
              <section style={{ ...PANEL_CARD_STYLE, padding: "6px 8px", gap: 4 }}>
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontFamily: "var(--ttd-font-heading)", fontSize: 13, fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
                  <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
                    <img src="/assets/icons/ui/sect_members.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
                    {uiText(lang, "MEMBER ROSTER", "DANH SÁCH ĐỆ TỬ")}
                  </span>
                  <span style={{ fontSize: 10.5, fontFamily: "var(--ttd-font-body)", color: "var(--ttd-ink-muted)" }}>{data.members.length}</span>
                </div>
                <VirtualList
                  items={data.members}
                  estimateSize={29}
                  height={165}
                  getItemKey={(m) => m.person_id}
                  renderItem={(m) => renderMember(m)}
                  testId="sect-roster-virtual"
                  ariaLabel={uiText(lang, "Sect member roster", "Danh sách đệ tử")}
                  emptyState={uiText(lang, "No living members.", "Không có đệ tử còn sống.")}
                />
              </section>
            </>
          )}

          {activeTab === "great" && (
            <SectGreatList
              activeSectId={data.sect_id}
              activeMemberCount={data.member_count}
              onInspectSect={(sid) => {
                setSelectedSectId(sid);
                setActiveTab("overview");
              }}
              lang={lang}
            />
          )}

          {activeTab === "diplomacy" && (
            <section style={PANEL_CARD_STYLE}>
              <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 13.5, fontWeight: 700, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
                {uiText(lang, "WARS & DIPLOMACY", "CHIẾN SỰ & NGOẠI GIAO")} ({data.diplomacy.length})
              </div>
              {data.diplomacy.length === 0 ? (
                <div style={{ fontSize: 11.5, color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
                  {uiText(lang, "No active treaties or conflicts recorded.", "Chưa có hiệp ước hay xung đột nào.")}
                </div>
              ) : (
                <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 320, overflowY: "auto" }}>
                  {data.diplomacy.slice(0, 30).map((rel) => (
                    <div
                      key={rel.sect_id}
                      style={{
                        display: "flex",
                        justifyContent: "space-between",
                        alignItems: "center",
                        gap: 6,
                        padding: "4px 6px",
                        borderRadius: 3,
                        border: "1px solid var(--ttd-parchment-border)",
                        backgroundColor: "var(--ttd-parchment-recess)",
                        fontSize: 11.5,
                      }}
                    >
                      <EntityLink entityKey={rel.sect_id} label={rel.sect_name} targetKind="sect" />
                      <span style={{ color: diplomacyColorVar(rel.status), fontWeight: 600 }}>{humanizeSlug(rel.status)}</span>
                      <span style={{ fontVariantNumeric: "tabular-nums", color: "var(--ttd-ink-muted)" }}>{formatNum(rel.relation_score, 0)}</span>
                    </div>
                  ))}
                </div>
              )}
            </section>
          )}

          {activeTab === "works" && (
            <section style={PANEL_CARD_STYLE}>
              <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 13.5, fontWeight: 700, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
                {uiText(lang, "INSTITUTIONAL WORKS & POLICY", "CÔNG TRÌNH & CHÍNH SÁCH")}
              </div>
              {data.works.length === 0 && data.levers.length === 0 ? (
                <div style={{ fontSize: 11.5, color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
                  {uiText(lang, "No active construction works or editable levers.", "Hiện chưa có công trình hay chính sách.")}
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
          )}

          {/* Bottom quick-links bar matching 05_sect.png */}
          <div style={{ display: "flex", alignItems: "center", gap: 6, paddingTop: 4, borderTop: "1px solid var(--ttd-sepia-line)" }}>
            <button
              type="button"
              onClick={() => navigateToWindow("character")}
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 5,
                padding: "4px 10px",
                borderRadius: 3,
                border: "1px solid var(--ttd-brass-bright)",
                backgroundColor: "var(--ttd-tab-active-bg)",
                color: "var(--ttd-gold-tab)",
                fontFamily: "var(--ttd-font-body)",
                fontSize: 11.5,
                fontWeight: 600,
                cursor: "pointer",
              }}
            >
              <img src="/assets/icons/ui/win_character.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, "Character ›", "Nhân Vật ›")}
            </button>
            <button
              type="button"
              onClick={() => navigateToWindow("provinces")}
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 5,
                padding: "4px 10px",
                borderRadius: 3,
                border: "1px solid var(--ttd-brass-bright)",
                backgroundColor: "var(--ttd-tab-active-bg)",
                color: "var(--ttd-gold-tab)",
                fontFamily: "var(--ttd-font-body)",
                fontSize: 11.5,
                fontWeight: 600,
                cursor: "pointer",
              }}
            >
              <img src="/assets/icons/ui/win_places.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, "Places ›", "Địa Danh ›")}
            </button>
          </div>
        </>
      )}
    </div>
  );
}

export default SectPanel;
