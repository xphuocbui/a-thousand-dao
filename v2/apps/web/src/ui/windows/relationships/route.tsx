/**
 * Auto-registered `relationships` panel backed by live `ViewReq::Relationships`.
 *
 * Fixes RC08-P1-39 (resolved header `person_name`, `Soft / Debts` tab, 4 contextual v1
 * actions: `co_reside_dao_lu`, `call_sworn_sibling_help`, `dispatch_disciple_errand`,
 * `adopt_disciple`), RC08-P1-47 (hotkey `"r"`, honors `locked`), RC08-P2-04 (`zh_CN`),
 * and RC08-P3-09 (ARIA `tablist`/`tab` + removed redundant tooltip portal).
 */

import { useEffect, useState } from "react";
import type { CharacterView, RelationshipsView } from "@ttd/bridge-types";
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
  dispatchWindowCommand,
  formatUserCommandError,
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
import { RELATIONSHIP_FILTERS, TieCard, matchesTieFilter, type ExtendedTieRowDto } from "./TieCard.js";

export const route: WindowRouteMeta = {
  kind: "relationships",
  surface: "panel",
  hotkey: "r",
  titleKey: "ui.relationships.title",
};

function RelationshipsPanel({ subject, locked }: WindowRouteProps) {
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
  const playerCharQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    "character_detail:rel_player",
    { kind: "character_detail", person_id: null },
  );
  const subjectCharQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    `character_detail:rel_hdr:${resolvedPersonId || "player"}`,
    { kind: "character_detail", person_id: resolvedPersonId.length > 0 ? resolvedPersonId : null },
  );

  const runTieAction = async (
    tie: ExtendedTieRowDto,
    fn: () => Promise<WindowCommandResult>,
  ): Promise<void> => {
    setBusyTieId(tie.tie_id);
    setCmdStatus(null);
    const res = await fn();
    setBusyTieId(null);
    setCmdStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) query.refetch();
  };

  const data = query.data;
  const playerId = playerCharQuery.data?.person_id ?? null;
  const isSelfSubject = playerId !== null && data !== null && data.person_id === playerId;
  const headerName =
    data?.person_name?.trim() ||
    subjectCharQuery.data?.name?.trim() ||
    data?.person_id ||
    "";
  const filteredTies = data === null ? [] : data.ties.filter((t) => matchesTieFilter(t, filter));

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-relationships">
      <header
        className="ttd-kit-header-ribbon"
        style={{ display: "flex", alignItems: "center", gap: 10, padding: "6px 10px" }}
      >
        <span className="ttd-kit-crest-socket" style={{ width: 38, height: 38, flexShrink: 0 }}>
          <img src="/assets/icons/ui/win_relationships.png" alt="" aria-hidden="true" width={24} height={24} style={{ objectFit: "contain" }} />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", fontWeight: 600, color: "var(--ttd-gold-text)" }}>
            {uiText(lang, "Bonds & Social Web", "Nhân Duyên & Kết Giao", "人情羁绊")}
          </div>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {uiText(lang, "Sworn siblings, dao companions, masters, kin & rivalries", "Kết nghĩa, đạo lữ, sư đồ, gia tộc và thù oán", "结义、道侣、师徒、亲族与仇怨")}
          </div>
        </div>
        {headerName.length > 0 && (
          <span
            data-testid="relationships-subject-name"
            style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-deep)", color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-brass-bright)" }}
          >
            {headerName}
          </span>
        )}
      </header>

      <section style={PANEL_SECTION_STYLE}>
        {data !== null && (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }}>
            <div style={PANEL_KPI_STYLE}>
              <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 4 }}>
                <img src="/assets/icons/ui/status_star.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
                {uiText(lang, "Pinned Ties", "Định Mệnh (Ghim)", "命定羁绊")}
              </span>
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }} data-testid="ties-pinned-cap">
                {data.pinned_count} / {data.pinned_cap}
              </strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 4 }}>
                <img src="/assets/icons/ui/bubble_people.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
                {uiText(lang, "Soft Ties", "Giao Tình", "泛交人情")}
              </span>
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }} data-testid="ties-soft-cap">
                {data.soft_count} / {data.soft_cap}
              </strong>
            </div>
          </div>
        )}

        <div role="tablist" aria-label={uiText(lang, "Relationship filters", "Lọc nhân duyên", "羁绊分类")} style={FILTER_ROW_STYLE}>
          {RELATIONSHIP_FILTERS.map((f) => (
            <button
              key={f.id}
              type="button"
              role="tab"
              aria-selected={filter === f.id}
              style={filter === f.id ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
              data-testid={`ties-filter-${f.id}`}
              onClick={() => {
                setFilter(f.id);
                playUiCue("tab_switch");
              }}
            >
              <img src={f.iconUrl} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, f.en, f.vi, f.zh)}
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
          {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading ties...", "Đang tải nhân duyên...", "正在载入羁绊...")}</div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
        </div>
      )}

      {data !== null && (
        <div style={LIST_STACK_STYLE}>
          {filteredTies.length === 0 ? (
            <div style={NOTICE_STYLE}>{uiText(lang, "No ties in this filter.", "Không có nhân duyên phù hợp.", "此分类暂无羁绊。")}</div>
          ) : (
            filteredTies.map((tie) => (
              <TieCard
                key={tie.tie_id}
                tie={tie}
                playerId={playerId}
                isSelfSubject={isSelfSubject}
                subjectRealmIndex={subjectCharQuery.data?.realm_index ?? null}
                subjectAge={subjectCharQuery.data?.age ?? null}
                subjectSectId={subjectCharQuery.data?.sect_id ?? null}
                lang={lang}
                busy={locked || busyTieId !== null}
                onVerb={(t, v) =>
                  void runTieAction(t, () =>
                    dispatchWindowCommand({
                      kind: "interact_npc",
                      target_id: t.target_id,
                      verb: v,
                      note: null,
                    }),
                  )
                }
                onCommand={(t, cmd) => void runTieAction(t, () => dispatchWindowCommand(cmd))}
              />
            ))
          )}
        </div>
      )}
    </div>
  );
}

export default RelationshipsPanel;
