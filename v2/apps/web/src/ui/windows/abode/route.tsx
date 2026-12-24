/**
 * Auto-registered `abode` full-screen view backed by live `ViewReq::AbodeDetail`.
 *
 * Surfaces Cave Abode grade, Tu Linh array density, unpaid upkeep, herb garden plots
 * with plant/harvest actions, abode works/formations, and retreat sleep controls.
 */

import { useState, type CSSProperties } from "react";
import type { AbodeDetailView } from "@ttd/bridge-types";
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
  PlaceholderArt,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  STAT_GRID_STYLE,
  SUBTLE_LABEL_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatLt,
  formatNum,
  humanizeSlug,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "abode",
  surface: "full_screen",
  hotkey: "a",
  titleKey: "ui.abode.title",
};

const SCREEN_STYLE: CSSProperties = {
  height: "100%",
  overflowY: "auto",
  padding: 14,
  display: "flex",
  flexDirection: "column",
  gap: 12,
  backgroundColor: "var(--ttd-rosewood)",
};

const TWO_COL_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "minmax(0, 1.15fr) minmax(0, 0.85fr)",
  gap: 12,
  alignItems: "start",
};

const PLOT_GRID_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "repeat(auto-fill, minmax(210px, 1fr))",
  gap: 8,
};

const CARD_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 6,
  padding: "8px 10px",
  border: "1px solid var(--ttd-tile-edge)",
  borderRadius: 4,
  backgroundColor: "var(--ttd-recess)",
  fontSize: "var(--ttd-text-compact)",
};

const BAR_TRACK_STYLE: CSSProperties = {
  height: 6,
  borderRadius: 3,
  backgroundColor: "var(--ttd-rosewood)",
  border: "1px solid var(--ttd-tile-edge)",
  overflow: "hidden",
};

function AbodeScreen(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [selectedHerb, setSelectedHerb] = useState<string>("");
  const [sleepSeasons, setSleepSeasons] = useState<number>(4);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<AbodeDetailView & { readonly kind: "abode_detail" }>(
    "abode_detail",
    { kind: "abode_detail" },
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
  const activeHerb =
    selectedHerb.length > 0 ? selectedHerb : (data?.known_herbs[0] ?? "");

  return (
    <div style={SCREEN_STYLE} data-testid="window-abode">
      <WindowTooltipPortal />

      {cmdStatus !== null && (
        <div
          style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={cmdStatus.ok ? "status" : "alert"}
          data-testid="abode-command-status"
        >
          {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
          {cmdStatus.message}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Loading Cave Abode...", "Đang tải Động Phủ...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {query.error}
        </div>
      )}

      {data !== null && (
        <>
          <section style={SECTION_STYLE}>
            <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 12 }}>
              <PlaceholderArt
                width={64}
                height={64}
                label="ABODE"
                title={uiText(lang, "Cave Abode illustration placeholder", "Ảnh Động Phủ")}
              />
              <div style={{ flex: 1, minWidth: 200 }}>
                <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
                  <h2
                    style={{
                      margin: 0,
                      fontFamily: "var(--ttd-font-heading)",
                      fontSize: "var(--ttd-text-title)",
                      color: "var(--ttd-brass)",
                    }}
                    data-testid="abode-place-name"
                  >
                    {data.place_name}
                  </h2>
                  <span style={PILL_BADGE_STYLE}>
                    {data.has_abode
                      ? `${uiText(lang, "Grade", "Bậc")} ${data.abode_grade}`
                      : uiText(lang, "Unclaimed", "Chưa khai phủ")}
                  </span>
                  {data.abode_slot !== null && (
                    <span style={PILL_BADGE_STYLE}>{humanizeSlug(data.abode_slot)}</span>
                  )}
                  {data.place_id !== null && (
                    <EntityLink
                      entityKey={data.place_id}
                      label={data.place_id}
                      targetKind="provinces"
                    />
                  )}
                </div>
                <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)", marginTop: 4 }}>
                  {uiText(
                    lang,
                    "Cultivate ambient spiritual qi, tend medicinal plots, and erect protective formations.",
                    "Tụ hội linh khí, chăm sóc dược viên và bố trí hộ phủ đại trận.",
                  )}
                </div>
              </div>
              <div style={FILTER_ROW_STYLE}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busyCmd}
                  data-testid="btn-abode-open"
                  onClick={() =>
                    void runAction(() =>
                      dispatchWindowCommand(
                        data.has_abode
                          ? {
                              kind: "abode_op",
                              op: "take_residence",
                              place_id: data.place_id,
                              work_id: null,
                              herb_id: null,
                              plot_index: null,
                              seasons: null,
                            }
                          : {
                              kind: "craft_action",
                              action: "claim_abode",
                              recipe_id: data.place_id ?? "",
                              qty: 1,
                              target_item_id: null,
                            },
                      ),
                    )
                  }
                >
                  {data.has_abode
                    ? uiText(lang, "Take Residence", "Nhập Trú")
                    : uiText(lang, "Claim Abode", "Khai Động Phủ")}
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busyCmd}
                  data-testid="btn-abode-raise"
                  onClick={() =>
                    void runAction(() =>
                      dispatchWindowCommand({
                        kind: "craft_action",
                        action: "raise_abode",
                        recipe_id: data.place_id ?? "",
                        qty: 1,
                        target_item_id: null,
                      }),
                    )
                  }
                >
                  {uiText(lang, "Raise Grade", "Nâng Bậc")}
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busyCmd}
                  data-testid="btn-abode-op-open"
                  onClick={() =>
                    void runAction(() =>
                      dispatchWindowCommand({
                        kind: "abode_op",
                        op: "open_abode",
                        place_id: data.place_id,
                        work_id: null,
                        herb_id: null,
                        plot_index: null,
                        seasons: null,
                      }),
                    )
                  }
                >
                  {uiText(lang, "Inspect Grounds", "Khảo Sát")}
                </button>
              </div>
            </div>

            <div style={{ ...STAT_GRID_STYLE, gridTemplateColumns: "repeat(4, minmax(0, 1fr))" }}>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Qi Density", "Mật độ linh khí")}</span>
                <span style={KPI_VALUE_STYLE} data-testid="abode-qi-density">
                  {formatNum(data.qi_density, 2)}x
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Tu Linh Array", "Tụ Linh Trận")}</span>
                <span style={KPI_VALUE_STYLE} data-testid="abode-array-level">
                  {uiText(lang, `Lv. ${data.array_level}`, `Cấp ${data.array_level}`)}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Unpaid Seasons", "Quý nợ thuê")}</span>
                <span
                  style={{
                    ...KPI_VALUE_STYLE,
                    color: data.unpaid_seasons > 0 ? "var(--ttd-cinnabar-light)" : "var(--ttd-jade)",
                  }}
                >
                  {data.unpaid_seasons}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Player Balance", "Linh thạch")}</span>
                <span style={KPI_VALUE_STYLE} data-testid="abode-balance">
                  {formatLt(data.player_balance)}
                </span>
              </div>
            </div>
          </section>

          <div style={TWO_COL_STYLE}>
            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Herb Garden Plots", "Dược Viên Linh Điền")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{data.plots.length}</span>
              </h3>

              {data.known_herbs.length > 0 && (
                <div style={{ ...FILTER_ROW_STYLE, justifyContent: "space-between" }}>
                  <label style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
                    <span style={{ color: "var(--ttd-bone-muted)" }}>
                      {uiText(lang, "Plant Plan Herb:", "Giống dược thảo:")}
                    </span>
                    <select
                      className="ttd-input"
                      value={activeHerb}
                      style={{ flex: "none", width: 170 }}
                      data-testid="abode-herb-select"
                      onChange={(ev) => setSelectedHerb(ev.target.value)}
                    >
                      {data.known_herbs.map((herbId) => (
                        <option key={herbId} value={herbId}>
                          {humanizeSlug(herbId)}
                        </option>
                      ))}
                    </select>
                  </label>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd || activeHerb.length === 0}
                    data-testid="btn-abode-apply-plan"
                    onClick={() =>
                      void runAction(() =>
                        dispatchWindowCommand({
                          kind: "abode_op",
                          op: "apply_plant_plan",
                          place_id: data.place_id,
                          work_id: null,
                          herb_id: activeHerb,
                          plot_index: null,
                          seasons: null,
                        }),
                      )
                    }
                  >
                    {uiText(lang, "Apply Plant Plan", "Áp Dụng Kế Hoạch")}
                  </button>
                </div>
              )}

              {data.plots.length === 0 ? (
                <div style={NOTICE_STYLE} data-testid="abode-plots-empty">
                  {uiText(
                    lang,
                    "No herb plots unlocked yet. Claim or raise your Cave Abode to expand spiritual soil.",
                    "Chưa mở khóa linh điền. Hãy khai hoặc nâng bậc Động Phủ để mở thêm ruộng thuốc.",
                  )}
                </div>
              ) : (
                <div style={PLOT_GRID_STYLE} data-testid="abode-plots-grid">
                  {data.plots.map((plot) => {
                    const pct = Math.max(0, Math.min(100, Math.round(plot.progress * 100)));
                    return (
                      <article key={plot.plot_index} style={CARD_STYLE} data-testid={`abode-plot-${plot.plot_index}`}>
                        <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                          <PlaceholderArt width={36} height={36} label="HERB" />
                          <div style={{ flex: 1, minWidth: 0 }}>
                            <strong style={{ color: plot.ripe ? "var(--ttd-jade)" : "var(--ttd-parchment)" }}>
                              #{plot.plot_index + 1} · {plot.herb_name}
                            </strong>
                            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                              {plot.herb_id === null
                                ? uiText(lang, "Fallow soil", "Đất trống")
                                : plot.ripe
                                  ? uiText(lang, "Ripe for harvest", "Đã chín, có thể thu")
                                  : uiText(lang, `${plot.seasons_left} seasons left`, `Còn ${plot.seasons_left} quý`)}
                            </div>
                          </div>
                        </div>
                        <div style={BAR_TRACK_STYLE}>
                          <div
                            style={{
                              height: "100%",
                              width: `${pct}%`,
                              backgroundColor: plot.ripe ? "var(--ttd-jade)" : "var(--ttd-amber-wood)",
                            }}
                          />
                        </div>
                        <div style={FILTER_ROW_STYLE}>
                          <button
                            type="button"
                            className="ttd-btn ttd-btn-compact"
                            disabled={busyCmd || activeHerb.length === 0}
                            onClick={() =>
                              void runAction(() =>
                                dispatchWindowCommand({
                                  kind: "craft_action",
                                  action: "plant",
                                  recipe_id: activeHerb,
                                  qty: 1,
                                  target_item_id: String(plot.plot_index),
                                }),
                              )
                            }
                          >
                            {uiText(lang, "Plant", "Gieo")}
                          </button>
                          <button
                            type="button"
                            className="ttd-btn ttd-btn-compact"
                            disabled={busyCmd}
                            onClick={() =>
                              void runAction(() =>
                                dispatchWindowCommand({
                                  kind: "abode_op",
                                  op: "harvest_and_replant",
                                  place_id: data.place_id,
                                  work_id: null,
                                  herb_id: activeHerb || null,
                                  plot_index: plot.plot_index,
                                  seasons: null,
                                }),
                              )
                            }
                          >
                            {uiText(lang, "Harvest & Replant", "Thu & Gieo Lại")}
                          </button>
                        </div>
                      </article>
                    );
                  })}
                </div>
              )}
            </section>

            <div style={LIST_STACK_STYLE}>
              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Abode Works & Formations", "Công Trình & Trận Pháp")}</span>
                  <span style={SUBTLE_LABEL_STYLE}>{data.works.length}</span>
                </h3>
                <div style={LIST_STACK_STYLE}>
                  {data.works.map((work) => {
                    const op = work.category === "formation" ? "formation_build" : work.category === "building" ? "fund_building" : "build_work";
                    const pct = work.cost_lt > 0 ? Math.min(100, Math.round((work.saved_lt / work.cost_lt) * 100)) : 0;
                    return (
                      <div key={work.work_id} style={CARD_STYLE} data-testid={`abode-work-${work.work_id}`}>
                        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
                          <div>
                            <strong style={{ color: work.built ? "var(--ttd-jade)" : "var(--ttd-parchment)" }}>
                              {work.name}
                            </strong>
                            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                              {humanizeSlug(work.category)} · {formatLt(work.saved_lt)} / {formatLt(work.cost_lt)}
                            </div>
                          </div>
                          <span style={PILL_BADGE_STYLE}>
                            {work.built
                              ? uiText(lang, "Active", "Đã dựng")
                              : uiText(lang, "Unbuilt", "Chưa dựng")}
                          </span>
                        </div>
                        {!work.built && work.cost_lt > 0 && (
                          <div style={BAR_TRACK_STYLE}>
                            <div style={{ height: "100%", width: `${pct}%`, backgroundColor: "var(--ttd-brass)" }} />
                          </div>
                        )}
                        <div style={FILTER_ROW_STYLE}>
                          <button
                            type="button"
                            className="ttd-btn ttd-btn-compact"
                            disabled={busyCmd}
                            onClick={() =>
                              void runAction(() =>
                                dispatchWindowCommand({
                                  kind: "abode_op",
                                  op,
                                  place_id: data.place_id,
                                  work_id: work.work_id,
                                  herb_id: null,
                                  plot_index: null,
                                  seasons: null,
                                }),
                              )
                            }
                          >
                            {work.built
                              ? uiText(lang, "Upgrade", "Nâng cấp")
                              : uiText(lang, "Construct", "Xây dựng")}
                          </button>
                        </div>
                      </div>
                    );
                  })}
                </div>
              </section>

              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Closed-Door Sleep / Retreat", "Bế Quan Nghỉ Ngơi")}</span>
                </h3>
                <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
                  <label style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
                    <span style={{ color: "var(--ttd-bone-muted)" }}>
                      {uiText(lang, "Seasons:", "Số quý:")}
                    </span>
                    <input
                      type="number"
                      min={1}
                      max={40}
                      value={sleepSeasons}
                      className="ttd-input"
                      style={{ flex: "none", width: 72 }}
                      data-testid="abode-sleep-seasons"
                      onChange={(ev) => setSleepSeasons(Math.max(1, Math.min(40, Number(ev.target.value) || 1)))}
                    />
                  </label>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busyCmd}
                    data-testid="btn-abode-sleep"
                    onClick={() =>
                      void runAction(() =>
                        dispatchWindowCommand({
                          kind: "abode_op",
                          op: "abode_sleep",
                          place_id: data.place_id,
                          work_id: null,
                          herb_id: null,
                          plot_index: null,
                          seasons: sleepSeasons,
                        }),
                      )
                    }
                  >
                    {uiText(lang, "Enter Retreat", "Bế Quan")}
                  </button>
                </div>
              </section>
            </div>
          </div>
        </>
      )}
    </div>
  );
}

export default AbodeScreen;
