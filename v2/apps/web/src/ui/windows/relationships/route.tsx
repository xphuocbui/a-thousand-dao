/**
 * Auto-registered `relationships` panel backed by live `ViewReq::Relationships`.
 *
 * Shows the 6/16 pinned/soft tie caps, family/sworn/dao-lu/enmity filters,
 * affinity hover tooltips via `TooltipChain`, and live `InteractNpc` verb buttons.
 */

import { useState, type MouseEvent } from "react";
import type { RelationshipsView, TieRowDto, TooltipView } from "@ttd/bridge-types";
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
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatLt,
  formatNum,
  formatRealm,
  hoverWindowTooltip,
  humanizeSlug,
  leaveWindowTooltip,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "relationships",
  surface: "panel",
  hotkey: "l",
  titleKey: "ui.relationships.title",
};

const FILTERS = [
  { id: "all", en: "All", vi: "Tất cả" },
  { id: "pinned", en: "Pinned", vi: "Ghim" },
  { id: "family", en: "Family", vi: "Gia tộc" },
  { id: "sworn", en: "Sworn", vi: "Kết nghĩa" },
  { id: "dao_lu", en: "Dao Lu", vi: "Đạo lữ" },
  { id: "enmity", en: "Enmity", vi: "Thù oán" },
] as const;

function makeAffinityTooltip(tie: TieRowDto): TooltipView {
  return {
    key: tie.target_id,
    title: tie.target_name,
    subtitle: `${humanizeSlug(tie.category)} · ${humanizeSlug(tie.label)}`,
    body_markup: `Affinity ${formatNum(tie.affinity, 1)} · Feud ${formatNum(tie.feud_score, 1)} · Debt ${formatLt(tie.debt_lt)} · [[${tie.target_id}|Inspect]]`,
    breakdown: null,
    wiki_slug: `person/${tie.target_id}`,
  };
}

function RelationshipsPanel({ subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const resolvedPersonId = useResolvedSubject("relationships", subject);
  const [filter, setFilter] = useState<string>("all");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyTieId, setBusyTieId] = useState<string | null>(null);

  const query = useWindowQuery<RelationshipsView & { readonly kind: "relationships" }>(
    `relationships:${resolvedPersonId || "player"}`,
    {
      kind: "relationships",
      person_id: resolvedPersonId.length > 0 ? resolvedPersonId : null,
    },
  );

  const runVerb = async (tie: TieRowDto, verb: string): Promise<void> => {
    setBusyTieId(tie.tie_id);
    setCmdStatus(null);
    const res = await dispatchWindowCommand({
      kind: "interact_npc",
      target_id: tie.target_id,
      verb,
      note: null,
    });
    setBusyTieId(null);
    setCmdStatus(res);
    if (res.ok) {
      query.refetch();
    }
  };

  const data = query.data;
  const filteredTies =
    data === null
      ? []
      : data.ties.filter((tie) => {
          if (filter === "all") return true;
          if (filter === "pinned") return tie.pinned;
          return tie.category === filter;
        });

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-relationships">
      <WindowTooltipPortal />

      <section style={SECTION_STYLE}>
        <h3 style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "Bonds & Ties", "Nhân Duyên & Kết Giao")}</span>
          {data !== null && <span style={PILL_BADGE_STYLE}>{data.person_id}</span>}
        </h3>

        {data !== null && (
          <div style={STAT_GRID_STYLE}>
            <div style={KPI_BOX_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Pinned Ties", "Định Mệnh (Ghim)")}</span>
              <span style={KPI_VALUE_STYLE} data-testid="ties-pinned-cap">
                {data.pinned_count} / {data.pinned_cap}
              </span>
            </div>
            <div style={KPI_BOX_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Soft Ties", "Giao Tình")}</span>
              <span style={KPI_VALUE_STYLE} data-testid="ties-soft-cap">
                {data.soft_count} / {data.soft_cap}
              </span>
            </div>
          </div>
        )}

        <div style={FILTER_ROW_STYLE}>
          {FILTERS.map((f) => (
            <button
              key={f.id}
              type="button"
              className={`ttd-btn ttd-btn-compact ${filter === f.id ? "ttd-btn-active" : ""}`}
              data-testid={`ties-filter-${f.id}`}
              onClick={() => setFilter(f.id)}
            >
              {uiText(lang, f.en, f.vi)}
            </button>
          ))}
        </div>
      </section>

      {cmdStatus !== null && (
        <div
          style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={cmdStatus.ok ? "status" : "alert"}
          data-testid="ties-command-status"
        >
          {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
          {cmdStatus.message}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Loading ties...", "Đang tải nhân duyên...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {query.error}
        </div>
      )}

      {data !== null && (
        <div style={LIST_STACK_STYLE}>
          {filteredTies.length === 0 ? (
            <div style={NOTICE_STYLE}>
              {uiText(lang, "No ties in this filter.", "Không có nhân duyên phù hợp.")}
            </div>
          ) : (
            filteredTies.map((tie) => (
              <article
                key={tie.tie_id}
                style={{
                  display: "flex",
                  flexDirection: "column",
                  gap: 5,
                  padding: "7px 8px",
                  border: `1px solid ${tie.pinned ? "var(--ttd-brass)" : "var(--ttd-tile-edge)"}`,
                  borderRadius: 4,
                  backgroundColor: "var(--ttd-rosewood-elevated)",
                  fontSize: "var(--ttd-text-compact)",
                }}
                onMouseEnter={(ev: MouseEvent<HTMLElement>) => {
                  const rect = ev.currentTarget.getBoundingClientRect();
                  hoverWindowTooltip(tie.target_id, rect.left, rect.top, makeAffinityTooltip(tie));
                }}
                onMouseLeave={leaveWindowTooltip}
              >
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
                  <EntityLink
                    entityKey={tie.target_id}
                    label={tie.target_name}
                    targetKind="character"
                  />
                  <div style={{ display: "flex", gap: 4 }}>
                    {tie.pinned && (
                      <span style={{ ...PILL_BADGE_STYLE, color: "var(--ttd-amber-wood)" }}>
                        {uiText(lang, "Pinned", "Ghim")}
                      </span>
                    )}
                    <span style={PILL_BADGE_STYLE}>{humanizeSlug(tie.label)}</span>
                  </div>
                </div>
                <div style={{ display: "flex", gap: 10, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", fontVariantNumeric: "tabular-nums" }}>
                  <span>{formatRealm(tie.target_realm_index, lang)}</span>
                  <span>
                    {uiText(lang, "Affinity", "Thiện cảm")}:{" "}
                    <strong style={{ color: "var(--ttd-jade)" }}>{formatNum(tie.affinity, 0)}</strong>
                  </span>
                  {tie.feud_score > 0 && (
                    <span>
                      {uiText(lang, "Feud", "Thù")}:{" "}
                      <strong style={{ color: "var(--ttd-cinnabar-light)" }}>
                        {formatNum(tie.feud_score, 0)}
                      </strong>
                    </span>
                  )}
                  {!tie.alive && (
                    <span style={{ color: "var(--ttd-cinnabar-light)" }}>
                      {uiText(lang, "Deceased", "Đã mất")}
                    </span>
                  )}
                </div>
                <div style={FILTER_ROW_STYLE}>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyTieId === tie.tie_id || !tie.alive}
                    onClick={() => void runVerb(tie, "talk")}
                  >
                    {uiText(lang, "Talk", "Đàm đạo")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyTieId === tie.tie_id || !tie.alive}
                    onClick={() => void runVerb(tie, "gift")}
                  >
                    {uiText(lang, "Gift", "Tặng lễ")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyTieId === tie.tie_id || !tie.alive}
                    onClick={() => void runVerb(tie, "spar")}
                  >
                    {uiText(lang, "Spar", "Luận bàn")}
                  </button>
                </div>
              </article>
            ))
          )}
        </div>
      )}
    </div>
  );
}

export default RelationshipsPanel;
