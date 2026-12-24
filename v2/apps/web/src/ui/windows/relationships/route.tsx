/**
 * Auto-registered `relationships` panel backed by live `ViewReq::Relationships`.
 *
 * Song-Ming Social Web displaying pinned/soft tie caps, real painted portraits
 * (`resolvePortraitUrl`), all 11 painted tie icons (`resolveTieIcon`), affinity
 * `bar_trough` meters, filter tabs (Sworn, Family/Dao Lu, Master/Disciple, Rivals,
 * Friends), and live `InteractNpc` quick-verbs.
 */

import { useEffect, useState } from "react";
import type { RelationshipsView, TieRowDto } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { loadPortraitManifest } from "../character/portrait_resolver.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  PANEL_KPI_STYLE,
  PANEL_SECTION_STYLE,
  PANEL_TAB_ACTIVE_STYLE,
  PANEL_TAB_STYLE,
} from "../../components/panel_styles.js";
import { RELATIONSHIP_FILTERS, TieCard, matchesTieFilter } from "./TieCard.js";

export const route: WindowRouteMeta = {
  kind: "relationships",
  surface: "panel",
  hotkey: "l",
  titleKey: "ui.relationships.title",
};

function RelationshipsPanel({ subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const resolvedPersonId = useResolvedSubject("relationships", subject);
  const [filter, setFilter] = useState<string>("all");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyTieId, setBusyTieId] = useState<string | null>(null);
  const [, setManifestReady] = useState(0);

  useEffect(() => {
    void loadPortraitManifest().then(() => setManifestReady((v) => v + 1));
  }, []);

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
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) query.refetch();
  };

  const data = query.data;
  const filteredTies = data === null ? [] : data.ties.filter((t) => matchesTieFilter(t, filter));

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-relationships">
      <WindowTooltipPortal />

      <header
        className="ttd-kit-header-ribbon"
        style={{ display: "flex", alignItems: "center", gap: 10, padding: "6px 10px" }}
      >
        <span className="ttd-kit-crest-socket" style={{ width: 38, height: 38, flexShrink: 0 }}>
          <img src="/assets/icons/ui/win_relationships.png" alt="" aria-hidden="true" width={24} height={24} style={{ objectFit: "contain" }} />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", fontWeight: 600, color: "var(--ttd-gold-text)" }}>
            {uiText(lang, "Bonds & Social Web", "Nhân Duyên & Kết Giao")}
          </div>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {uiText(lang, "Sworn siblings, dao companions, masters, kin & rivalries", "Kết nghĩa, đạo lữ, sư đồ, gia tộc và thù oán")}
          </div>
        </div>
        {data !== null && (
          <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-deep)", color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-brass-bright)" }}>
            {data.person_id}
          </span>
        )}
      </header>

      <section style={PANEL_SECTION_STYLE}>
        {data !== null && (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }}>
            <div style={PANEL_KPI_STYLE}>
              <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 4 }}>
                <img src="/assets/icons/ui/status_star.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
                {uiText(lang, "Pinned Ties", "Định Mệnh (Ghim)")}
              </span>
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }} data-testid="ties-pinned-cap">
                {data.pinned_count} / {data.pinned_cap}
              </strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 4 }}>
                <img src="/assets/icons/ui/bubble_people.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
                {uiText(lang, "Soft Ties", "Giao Tình")}
              </span>
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }} data-testid="ties-soft-cap">
                {data.soft_count} / {data.soft_cap}
              </strong>
            </div>
          </div>
        )}

        <div style={FILTER_ROW_STYLE}>
          {RELATIONSHIP_FILTERS.map((f) => (
            <button
              key={f.id}
              type="button"
              style={filter === f.id ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
              data-testid={`ties-filter-${f.id}`}
              onClick={() => {
                setFilter(f.id);
                playUiCue("tab_switch");
              }}
            >
              <img src={f.iconUrl} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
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
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading ties...", "Đang tải nhân duyên...")}</div>
      )}

      {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}

      {data !== null && (
        <div style={LIST_STACK_STYLE}>
          {filteredTies.length === 0 ? (
            <div style={NOTICE_STYLE}>{uiText(lang, "No ties in this filter.", "Không có nhân duyên phù hợp.")}</div>
          ) : (
            filteredTies.map((tie) => (
              <TieCard
                key={tie.tie_id}
                tie={tie}
                lang={lang}
                busy={busyTieId === tie.tie_id}
                onVerb={(t, v) => void runVerb(t, v)}
              />
            ))
          )}
        </div>
      )}
    </div>
  );
}

export default RelationshipsPanel;
