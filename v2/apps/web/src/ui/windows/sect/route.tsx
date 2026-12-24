/**
 * Auto-registered `sect` panel backed by live `ViewReq::SectDetail`.
 *
 * Displays sect overview, `MoneyLedger` treasury, diplomacy/wars, virtualized
 * member roster (`VirtualList`), works progress, and live `JoinSect` / `LeaveSect` /
 * `SectPromote` / `SectLever` command controls.
 */

import { useState } from "react";
import type { SectMemberRowDto, SectView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  FILTER_ROW_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  STAT_GRID_STYLE,
  SUBTLE_LABEL_STYLE,
  VirtualList,
  WindowTooltipPortal,
  diplomacyColorVar,
  dispatchWindowCommand,
  formatLt,
  formatNum,
  formatRealm,
  humanizeSlug,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";

import {
  formatSectRank,
  resolveSectVisualMeta,
  type SectVisualMeta,
} from "./sect_helpers.js";

export const route: WindowRouteMeta = {
  kind: "sect",
  surface: "panel",
  hotkey: "s",
  titleKey: "ui.sect.title",
};

function SectCrestEmblem({ meta }: { readonly meta: SectVisualMeta }) {
  return (
    <div
      style={{
        position: "relative",
        width: 50,
        height: 50,
        flexShrink: 0,
        display: "flex",
        alignItems: "center",
        justifyContent: "center",
      }}
      aria-hidden="true"
    >
      <svg width={50} height={50} viewBox="0 0 50 50">
        <circle cx={25} cy={25} r={23} fill="var(--ttd-recess)" stroke={meta.accentVar} strokeWidth={2} />
        <circle cx={25} cy={25} r={18.5} fill="var(--ttd-rosewood-elevated)" stroke="var(--ttd-gilt)" strokeWidth={1} />
        <path
          d="M25 5 L28 11 L25 9 L22 11 Z M25 45 L28 39 L25 41 L22 39 Z M5 25 L11 22 L9 25 L11 28 Z M45 25 L39 22 L41 25 L39 28 Z"
          fill={meta.accentVar}
        />
      </svg>
      <span
        style={{
          position: "absolute",
          fontFamily: "var(--ttd-font-heading)",
          fontSize: 20,
          fontWeight: 700,
          color: meta.accentVar,
          lineHeight: 1,
        }}
      >
        {meta.sealGlyph}
      </span>
    </div>
  );
}

function SectPanel({ subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const resolvedSectId = useResolvedSubject("sect", subject);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<SectView & { readonly kind: "sect_detail" }>(
    `sect_detail:${resolvedSectId || "default"}`,
    {
      kind: "sect_detail",
      sect_id: resolvedSectId.length > 0 ? resolvedSectId : null,
    },
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      query.refetch();
    }
  };

  const data = query.data;
  const visualMeta =
    data !== null ? resolveSectVisualMeta(data.key, data.name, data.alignment) : null;

  const renderMember = (m: SectMemberRowDto) => {
    const rankLabel = formatSectRank(m.rank);
    const isSenior = rankLabel === "Tông Chủ" || rankLabel === "Đại Trưởng Lão" || rankLabel === "Trưởng Lão";
    return (
      <div
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 6,
          padding: "5px 8px",
          borderBottom: "1px solid var(--ttd-tile-edge)",
          fontSize: "var(--ttd-text-compact)",
          fontVariantNumeric: "tabular-nums",
        }}
      >
        <div style={{ flex: 1, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
          <EntityLink
            entityKey={m.person_id}
            label={m.name}
            targetKind="character"
          />
        </div>
        <span
          style={{
            ...PILL_BADGE_STYLE,
            padding: "0 5px",
            borderColor: isSenior ? "var(--ttd-brass)" : "var(--ttd-gilt)",
            color: rankLabel === "Tông Chủ" ? "var(--ttd-amber-wood)" : isSenior ? "var(--ttd-parchment)" : "var(--ttd-bone-muted)",
          }}
        >
          {rankLabel}
        </span>
        <span style={{ color: "var(--ttd-parchment)", fontSize: "var(--ttd-text-xs)" }}>
          {formatRealm(m.realm_index, lang)}
        </span>
        <span style={{ color: "var(--ttd-amber-wood)", fontSize: "var(--ttd-text-xs)" }}>
          {formatNum(m.age, 0)}y
        </span>
      </div>
    );
  };

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-sect">
      <WindowTooltipPortal />

      {cmdStatus !== null && (
        <div
          style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={cmdStatus.ok ? "status" : "alert"}
          data-testid="sect-command-status"
        >
          {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
          {cmdStatus.message}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Loading sect records...", "Đang tải hồ sơ tông môn...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {query.error}
        </div>
      )}

      {data !== null && visualMeta !== null && (
        <>
          <section style={SECTION_STYLE}>
            <div
              style={{
                position: "relative",
                display: "flex",
                alignItems: "center",
                gap: 10,
                padding: "10px 10px",
                borderRadius: 4,
                overflow: "hidden",
                border: `1px solid ${visualMeta.accentVar}`,
                backgroundColor: "var(--ttd-recess)",
                backgroundImage: `linear-gradient(90deg, var(--ttd-recess-translucent) 45%, var(--ttd-backdrop) 100%), url("${visualMeta.bannerUrl}")`,
                backgroundSize: "cover",
                backgroundPosition: "center",
              }}
            >
              <SectCrestEmblem meta={visualMeta} />
              <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 3 }}>
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", gap: 8 }}>
                  <h2
                    style={{
                      margin: 0,
                      fontFamily: "var(--ttd-font-heading)",
                      fontSize: "var(--ttd-text-heading)",
                      color: "var(--ttd-brass)",
                      textShadow: "0 1px 4px var(--ttd-recess)",
                      lineHeight: 1.1,
                    }}
                    data-testid="sect-name"
                  >
                    {data.name}
                    {visualMeta.hanzi.length > 0 && (
                      <span
                        style={{
                          marginLeft: 6,
                          fontSize: "var(--ttd-text-small)",
                          color: "var(--ttd-bone-muted)",
                          fontWeight: 500,
                        }}
                      >
                        {visualMeta.hanzi}
                      </span>
                    )}
                  </h2>
                  {data.hegemony_rank > 0 && (
                    <span style={{ ...PILL_BADGE_STYLE, borderColor: visualMeta.accentVar, color: visualMeta.accentVar }}>
                      #{data.hegemony_rank}
                    </span>
                  )}
                </div>
                <div style={FILTER_ROW_STYLE}>
                  <span style={PILL_BADGE_STYLE}>{humanizeSlug(data.sect_kind)}</span>
                  <span style={PILL_BADGE_STYLE}>{visualMeta.alignmentLabel}</span>
                  <span
                    style={{
                      ...PILL_BADGE_STYLE,
                      color: data.status === "active" ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
                    }}
                  >
                    {humanizeSlug(data.status)}
                  </span>
                </div>
              </div>
            </div>

            <div style={STAT_GRID_STYLE}>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Treasury (Ledger)", "Quốc khố")}</span>
                <span style={KPI_VALUE_STYLE} data-testid="sect-treasury">
                  {formatLt(data.treasury_lt)}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Seasonal Income", "Thu nhập / mùa")}</span>
                <span style={KPI_VALUE_STYLE}>{formatLt(data.gross_income_lt)}</span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Members", "Đệ tử")}</span>
                <span style={KPI_VALUE_STYLE}>
                  {data.member_count} / {formatNum(data.capacity, 0)}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Sect Head", "Tông chủ")}</span>
                <span style={KPI_VALUE_STYLE}>
                  {data.leader_id !== null ? (
                    <EntityLink
                      entityKey={data.leader_id}
                      label={data.leader_name ?? data.leader_id}
                      targetKind="character"
                    />
                  ) : (
                    "—"
                  )}
                </span>
              </div>
            </div>

            <div style={FILTER_ROW_STYLE}>
              {data.player_is_member ? (
                <>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd}
                    data-testid="btn-sect-promote"
                    onClick={() =>
                      void runAction(() =>
                        dispatchWindowCommand({ kind: "sect_promote", target_id: null }),
                      )
                    }
                  >
                    {uiText(lang, "Request Promotion", "Xin thăng cấp")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busyCmd}
                    data-testid="btn-sect-leave"
                    onClick={() =>
                      void runAction(() => dispatchWindowCommand({ kind: "leave_sect" }))
                    }
                  >
                    {uiText(lang, "Leave Sect", "Rời tông")}
                  </button>
                </>
              ) : (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busyCmd}
                  data-testid="btn-sect-join"
                  onClick={() =>
                    void runAction(() =>
                      dispatchWindowCommand({ kind: "join_sect", sect_id: data.sect_id }),
                    )
                  }
                >
                  {uiText(lang, "Join Sect", "Gia nhập tông")}
                </button>
              )}
            </div>
          </section>

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Member Roster", "Danh Sách Đệ Tử")}</span>
              <span style={SUBTLE_LABEL_STYLE}>{data.members.length}</span>
            </h3>
            <VirtualList
              items={data.members}
              estimateSize={32}
              height={240}
              getItemKey={(m) => m.person_id}
              renderItem={(m) => renderMember(m)}
              testId="sect-roster-virtual"
              ariaLabel={uiText(lang, "Sect member roster", "Danh sách đệ tử")}
              emptyState={uiText(lang, "No living members.", "Không có đệ tử còn sống.")}
            />
          </section>

          {data.diplomacy.length > 0 && (
            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Wars & Diplomacy", "Chiến Sự & Ngoại Giao")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{data.diplomacy.length}</span>
              </h3>
              <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                {data.diplomacy.slice(0, 20).map((rel) => (
                  <div
                    key={rel.sect_id}
                    style={{
                      display: "flex",
                      justifyContent: "space-between",
                      alignItems: "center",
                      gap: 6,
                      fontSize: "var(--ttd-text-compact)",
                    }}
                  >
                    <EntityLink
                      entityKey={rel.sect_id}
                      label={rel.sect_name}
                      targetKind="sect"
                    />
                    <span style={{ color: diplomacyColorVar(rel.status) }}>
                      {humanizeSlug(rel.status)}
                    </span>
                    <span style={{ color: "var(--ttd-bone-muted)", fontVariantNumeric: "tabular-nums" }}>
                      {formatNum(rel.relation_score, 0)}
                    </span>
                  </div>
                ))}
              </div>
            </section>
          )}

          {data.works.length > 0 && (
            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Institutional Works", "Công Trình Tông Môn")}</span>
              </h3>
              {data.works.map((work) => {
                const pct = work.due_lt > 0 ? Math.min(100, (work.saved_lt / work.due_lt) * 100) : 0;
                return (
                  <div key={work.id} style={{ display: "flex", flexDirection: "column", gap: 3 }}>
                    <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-compact)" }}>
                      <span>{work.label}</span>
                      <span style={{ color: "var(--ttd-amber-wood)" }}>
                        {formatLt(work.saved_lt)} / {formatLt(work.due_lt)}
                      </span>
                    </div>
                    <div style={{ height: 5, backgroundColor: "var(--ttd-recess)", borderRadius: 2, overflow: "hidden" }}>
                      <div style={{ width: `${pct}%`, height: "100%", backgroundColor: "var(--ttd-brass)" }} />
                    </div>
                  </div>
                );
              })}
            </section>
          )}

          {data.levers.length > 0 && (
            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Policy Levers", "Chính Sách")}</span>
              </h3>
              {data.levers.map((lever) => (
                <div
                  key={lever.id}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    justifyContent: "space-between",
                    gap: 8,
                    fontSize: "var(--ttd-text-compact)",
                  }}
                >
                  <span>{lever.label}</span>
                  <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busyCmd}
                      onClick={() =>
                        void runAction(() =>
                          dispatchWindowCommand({
                            kind: "sect_lever",
                            lever_id: lever.id,
                            value: Math.max(lever.min, Number((lever.value - 0.1).toFixed(2))),
                          }),
                        )
                      }
                    >
                      −
                    </button>
                    <span style={{ minWidth: 34, textAlign: "center", color: "var(--ttd-amber-wood)" }}>
                      {formatNum(lever.value, 2)}
                    </span>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busyCmd}
                      onClick={() =>
                        void runAction(() =>
                          dispatchWindowCommand({
                            kind: "sect_lever",
                            lever_id: lever.id,
                            value: Math.min(lever.max, Number((lever.value + 0.1).toFixed(2))),
                          }),
                        )
                      }
                    >
                      +
                    </button>
                  </div>
                </div>
              ))}
            </section>
          )}
        </>
      )}
    </div>
  );
}

export default SectPanel;
