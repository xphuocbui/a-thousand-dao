/**
 * Buildings & Great Projects sub-tabs for the Song-Ming Provinces panel.
 *
 * Uses all 21 real painted `/assets/icons/buildings/*.png` via `resolveBuildingIcon`
 * and all 55 real `/assets/illustrations/great_projects/*.png` stage plates via
 * `resolveGreatProjectArt`, wired to `abode_op` (`fund_building`) and `great_project_action`.
 */

import type { ProvinceDetailView } from "@ttd/bridge-types";
import {
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatLt,
  humanizeSlug,
  resolveBuildingIcon,
  resolveGreatProjectArt,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { PANEL_CARD_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";

export interface ProvinceBuildingsTabProps {
  readonly province: ProvinceDetailView;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly canFund: boolean;
  readonly fundDisabledReason: string | null;
  readonly onFundBuilding: (buildingId: string) => void;
}

/** Provincial buildings grid with painted building icons and live `fund_building` triggers. */
export function ProvinceBuildingsTab({
  province,
  lang,
  busy,
  canFund,
  fundDisabledReason,
  onFundBuilding,
}: ProvinceBuildingsTabProps) {
  return (
    <section style={PANEL_SECTION_STYLE} data-testid="province-buildings-tab">
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/buildings/scripture_pavilion.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          {uiText(lang, "Provincial Buildings", "Kiến Trúc Châu Quận")}
        </strong>
        <span style={SUBTLE_LABEL_STYLE}>{province.buildings.length}</span>
      </div>
      {!canFund && fundDisabledReason !== null && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }} data-testid="province-fund-guard">
          {fundDisabledReason}
        </div>
      )}

      {province.buildings.length === 0 ? (
        <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "No constructed works recorded in this province.", "Chưa có kiến trúc nào tại châu quận này.")}
        </div>
      ) : (
        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
          {province.buildings.map((b) => (
            <article key={b.id} style={PANEL_CARD_STYLE} data-testid={`province-building-${b.id}`}>
              <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                <div
                  style={{
                    width: 40,
                    height: 40,
                    borderRadius: 4,
                    flexShrink: 0,
                    border: "1px solid var(--ttd-brass-line)",
                    backgroundColor: "var(--ttd-lacquer-deep)",
                    display: "inline-flex",
                    alignItems: "center",
                    justifyContent: "center",
                    overflow: "hidden",
                  }}
                >
                  <img
                    src={resolveBuildingIcon(b.id)}
                    alt={b.name}
                    width={34}
                    height={34}
                    style={{ width: 34, height: 34, objectFit: "contain" }}
                  />
                </div>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontWeight: 600, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                    {b.name}
                  </div>
                  <span style={{ ...PILL_BADGE_STYLE, marginTop: 2 }}>
                    {uiText(lang, `Lv.${b.level}`, `Cấp ${b.level}`)}
                  </span>
                </div>
              </div>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy || !canFund}
                title={!canFund && fundDisabledReason !== null ? fundDisabledReason : undefined}
                onClick={() => onFundBuilding(b.id)}
              >
                <img src="/assets/icons/hud/res_linh_thach.png" alt="" aria-hidden="true" width={11} height={11} style={{ objectFit: "contain", marginRight: 3 }} />
                {uiText(lang, "Fund Work", "Góp vốn")}
              </button>
            </article>
          ))}
        </div>
      )}
    </section>
  );
}

export interface ProvinceProjectsTabProps {
  readonly province: ProvinceDetailView;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onProjectAction: (projectId: string, action: "pledge" | "fund" | "repair", amountLt: number) => void;
}

/** Great Projects tab featuring painted stage illustrations and live funding verbs. */
export function ProvinceProjectsTab({
  province,
  lang,
  busy,
  onProjectAction,
}: ProvinceProjectsTabProps) {
  return (
    <section style={PANEL_SECTION_STYLE} data-testid="province-projects-tab">
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/ui/bubble_work.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          {uiText(lang, "Great Projects", "Đại Công Trình")}
        </strong>
        <span style={SUBTLE_LABEL_STYLE}>{province.great_projects.length}</span>
      </div>

      {province.great_projects.length === 0 ? (
        <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "No great monuments stand in this province.", "Châu quận này chưa có đại công trình.")}
        </div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          {province.great_projects.map((gp) => {
            const pct = gp.target_cost_lt > 0 ? Math.min(100, (gp.pool_lt / gp.target_cost_lt) * 100) : 0;
            const artUrl = resolveGreatProjectArt(gp.kind || gp.id, gp.stage);
            return (
              <article key={gp.id} style={PANEL_CARD_STYLE} data-testid={`province-gp-${gp.id}`}>
                <div
                  style={{
                    position: "relative",
                    height: 112,
                    borderRadius: 3,
                    overflow: "hidden",
                    border: "1.5px solid var(--ttd-brass-line)",
                    backgroundColor: "var(--ttd-lacquer-deep)",
                  }}
                >
                  <img
                    src={artUrl}
                    alt={`${gp.name} Stage ${gp.stage}`}
                    style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
                  />
                  <span
                    style={{
                      ...PILL_BADGE_STYLE,
                      position: "absolute",
                      top: 6,
                      right: 6,
                      backgroundColor: "var(--ttd-lacquer-translucent)",
                      color: "var(--ttd-gold-text)",
                      borderColor: "var(--ttd-brass-bright)",
                    }}
                  >
                    {uiText(lang, `Stage ${gp.stage}`, `Giai đoạn ${gp.stage}`)}
                  </span>
                </div>

                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", gap: 8 }}>
                  <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)" }}>
                    {gp.name}
                  </strong>
                  <span style={PILL_BADGE_STYLE}>{humanizeSlug(gp.standing_state)}</span>
                </div>

                <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
                  <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Treasury Pool", "Quỹ công trình")}</span>
                  <strong style={{ color: "var(--ttd-ink-gilt)" }}>
                    {formatLt(gp.pool_lt)} / {formatLt(gp.target_cost_lt)} ({pct.toFixed(0)}%)
                  </strong>
                </div>
                <div className="ttd-kit-bar-trough" style={{ height: 10 }}>
                  <div style={{ width: `${pct}%`, height: "100%", backgroundColor: "var(--ttd-jade)" }} />
                </div>

                <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }}>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busy}
                    onClick={() => onProjectAction(gp.id, "fund", 100)}
                  >
                    {uiText(lang, "Fund 100 LT", "Góp 100 LT")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busy}
                    onClick={() => onProjectAction(gp.id, "pledge", 250)}
                  >
                    {uiText(lang, "Pledge 250 LT", "Cam kết 250 LT")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busy}
                    onClick={() => onProjectAction(gp.id, "repair", 50)}
                  >
                    {uiText(lang, "Repair", "Tu sửa")}
                  </button>
                </div>
              </article>
            );
          })}
        </div>
      )}
    </section>
  );
}
