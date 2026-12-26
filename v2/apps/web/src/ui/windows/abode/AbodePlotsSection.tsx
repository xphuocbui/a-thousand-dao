/**
 * Herb garden plot grid for Cave Abode (`abode/`).
 *
 * Uses real painted `herb_*.png` icons, `ttd-kit-bar-trough` ripeness gauges,
 * Plant Plan selector, `plant`, `harvest_and_replant`, and `RetreatUntilRipe`.
 */

import type { AbodeDetailView } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  humanizeSlug,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { dispatchWindowCommand } from "../../components/index.js";
import {
  ABODE_CARD_STYLE,
  ABODE_ICON_SOCKET_STYLE,
  ABODE_PLOT_GRID_STYLE,
  resolveAbodeHerbIcon,
} from "./abode_helpers.js";

export interface AbodePlotsSectionProps {
  readonly data: AbodeDetailView;
  readonly lang: UiLang;
  readonly activeHerb: string;
  readonly onSelectHerb: (herbId: string) => void;
  readonly recipeIds: readonly string[];
  readonly activeRecipe: string;
  readonly onSelectRecipe: (recipeId: string) => void;
  readonly busyCmd: boolean;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "harvest" | "abode_heal",
    sfxCue?: "sfx_field_plant" | "sfx_field_harvest",
  ) => Promise<void>;
}

/** Displays all herb garden plots with painted art, ripeness meters, and plant/harvest controls. */
export function AbodePlotsSection({
  data,
  lang,
  activeHerb,
  onSelectHerb,
  recipeIds,
  activeRecipe,
  onSelectRecipe,
  busyCmd,
  onRunAction,
}: AbodePlotsSectionProps) {
  const unripePlots = data.plots.filter((p) => p.herb_id !== null && !p.ripe && p.seasons_left > 0);
  const nearestUnripePlot = unripePlots.reduce<(typeof unripePlots)[number] | null>(
    (best, cur) => (best === null || cur.seasons_left < best.seasons_left ? cur : best),
    null,
  );
  const nextRipeSeasons = nearestUnripePlot !== null ? nearestUnripePlot.seasons_left : null;
  const retreatTargetId = nearestUnripePlot?.herb_id ?? (activeRecipe || activeHerb);
  const ripeCount = data.plots.filter((p) => p.ripe).length;

  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img
            src="/assets/icons/buildings/spirit_fields.png"
            alt=""
            aria-hidden="true"
            width={18}
            height={18}
            style={{ objectFit: "contain" }}
          />
          {uiText(lang, "Herb Garden Plots", "Dược Viên Linh Điền")}
        </span>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          {ripeCount > 0 && (
            <span
              style={{
                ...PILL_BADGE_STYLE,
                borderColor: "var(--ttd-jade)",
                color: "var(--ttd-jade)",
              }}
            >
              {uiText(lang, `${ripeCount} ripe`, `${ripeCount} chín`)}
            </span>
          )}
          <span style={SUBTLE_LABEL_STYLE}>{data.plots.length}</span>
        </span>
      </h3>

      {data.known_herbs.length > 0 && (
        <div
          style={{
            ...FILTER_ROW_STYLE,
            justifyContent: "space-between",
            padding: "6px 8px",
            borderRadius: 3,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-recess)",
          }}
        >
          <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
            <span style={{ ...ABODE_ICON_SOCKET_STYLE, width: 28, height: 28 }}>
              <img
                src={resolveAbodeHerbIcon(activeHerb)}
                alt=""
                aria-hidden="true"
                width={24}
                height={24}
                style={{ objectFit: "contain" }}
              />
            </span>
            <label
              style={{
                display: "flex",
                alignItems: "center",
                gap: 6,
                fontSize: "var(--ttd-text-compact)",
              }}
            >
              <span style={{ color: "var(--ttd-surface-muted)" }}>
                {uiText(lang, "Single-Plot Herb:", "Giống gieo từng ô:", "单块药草：")}
              </span>
              <select
                className="ttd-input"
                value={activeHerb}
                style={{ flex: "none", width: 170 }}
                data-testid="abode-herb-select"
                onChange={(ev) => onSelectHerb(ev.target.value)}
              >
                {data.known_herbs.map((herbId) => (
                  <option key={herbId} value={herbId}>
                    {humanizeSlug(herbId)}
                  </option>
                ))}
              </select>
            </label>
          </div>
          <div style={FILTER_ROW_STYLE}>
            {recipeIds.length > 0 && (
              <label style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
                <span style={{ color: "var(--ttd-surface-muted)" }}>
                  {uiText(lang, "Recipe:", "Đan phương:")}
                </span>
                <select
                  className="ttd-input"
                  value={activeRecipe}
                  style={{ flex: "none", width: 170 }}
                  data-testid="abode-recipe-select"
                  onChange={(ev) => onSelectRecipe(ev.target.value)}
                >
                  {recipeIds.map((rid) => (
                    <option key={rid} value={rid}>
                      {humanizeSlug(rid)}
                    </option>
                  ))}
                </select>
              </label>
            )}
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={busyCmd || activeRecipe.length === 0}
              data-testid="btn-abode-apply-plan"
              onClick={() =>
                void onRunAction(
                  () =>
                    dispatchWindowCommand({
                      kind: "abode_op",
                      op: "apply_plant_plan",
                      place_id: data.place_id,
                      work_id: activeRecipe,
                      herb_id: null,
                      plot_index: null,
                      seasons: null,
                    }),
                  "abode_heal",
                  "sfx_field_plant",
                )
              }
            >
              {uiText(lang, "Apply Plant Plan", "Áp Dụng Kế Hoạch")}
            </button>
          </div>
        </div>
      )}

      {nextRipeSeasons !== null && (
        <div style={{ ...FILTER_ROW_STYLE, justifyContent: "flex-end" }}>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={busyCmd || retreatTargetId.length === 0}
            data-testid="btn-abode-retreat-ripe"
            onClick={() =>
              void onRunAction(
                () =>
                  dispatchWindowCommand({
                    kind: "run_turn_verb",
                    verb: { kind: "retreat_until_ripe" },
                    count: nextRipeSeasons,
                    target_id: retreatTargetId,
                  }),
                "harvest",
                "sfx_field_harvest",
              )
            }
          >
            {uiText(
              lang,
              `Retreat Until Ripe (${nextRipeSeasons}q)`,
              `Bế Quan Chờ Chín (${nextRipeSeasons}q)`,
            )}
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
        <div style={ABODE_PLOT_GRID_STYLE} data-testid="abode-plots-grid">
          {data.plots.map((plot) => {
            const pct = Math.max(0, Math.min(100, Math.round(plot.progress * 100)));
            const herbIcon = resolveAbodeHerbIcon(plot.herb_id ?? activeHerb);
            return (
              <article
                key={plot.plot_index}
                style={{
                  ...ABODE_CARD_STYLE,
                  borderColor: plot.ripe ? "var(--ttd-jade)" : "var(--ttd-parchment-border)",
                }}
                data-testid={`abode-plot-${plot.plot_index}`}
              >
                <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                  <div
                    style={{
                      ...ABODE_ICON_SOCKET_STYLE,
                      borderColor: plot.ripe ? "var(--ttd-jade)" : "var(--ttd-sepia-line)",
                    }}
                  >
                    <img
                      src={herbIcon}
                      alt={plot.herb_name}
                      width={34}
                      height={34}
                      style={{
                        objectFit: "contain",
                        opacity: plot.herb_id === null ? 0.35 : 1,
                      }}
                    />
                  </div>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <strong
                      style={{
                        color: plot.ripe ? "var(--ttd-jade)" : "var(--ttd-ink-dark)",
                        display: "block",
                        overflow: "hidden",
                        textOverflow: "ellipsis",
                        whiteSpace: "nowrap",
                      }}
                    >
                      #{plot.plot_index + 1} · {plot.herb_id === null ? uiText(lang, "Empty Plot", "Ô Trống", "空药田") : plot.herb_name}
                    </strong>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      {plot.herb_id === null
                        ? uiText(lang, "Fallow soil", "Đất trống")
                        : plot.ripe
                          ? uiText(lang, "Ripe for harvest", "Đã chín, có thể thu")
                          : uiText(
                              lang,
                              `${plot.seasons_left} seasons left`,
                              `Còn ${plot.seasons_left} quý`,
                            )}
                    </div>
                  </div>
                  <span
                    style={{
                      ...PILL_BADGE_STYLE,
                      borderColor: plot.ripe ? "var(--ttd-jade)" : "var(--ttd-parchment-border)",
                      color: plot.ripe ? "var(--ttd-jade)" : "var(--ttd-ink-muted)",
                    }}
                  >
                    {pct}%
                  </span>
                </div>

                <div className="ttd-kit-bar-trough" style={{ height: 10 }}>
                  <div
                    style={{
                      height: "100%",
                      width: `${pct}%`,
                      backgroundColor: plot.ripe
                        ? "var(--ttd-cult-bar-fill)"
                        : "var(--ttd-brass-bright)",
                      borderRadius: 2,
                    }}
                  />
                </div>

                <div style={FILTER_ROW_STYLE}>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd || activeHerb.length === 0 || plot.herb_id !== null}
                    title={
                      plot.herb_id !== null
                        ? uiText(lang, "Plot is occupied; wait until ripe and harvest first.", "Ô đã có cây; chờ chín rồi thu hoạch trước.")
                        : undefined
                    }
                    onClick={() =>
                      void onRunAction(
                        () =>
                          dispatchWindowCommand({
                            kind: "craft_action",
                            action: "plant",
                            recipe_id: activeHerb,
                            qty: 1,
                            target_item_id: String(plot.plot_index),
                          }),
                        "abode_heal",
                        "sfx_field_plant",
                      )
                    }
                  >
                    {uiText(lang, "Plant", "Gieo")}
                  </button>
                  <button
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${plot.ripe ? "ttd-btn-commit" : ""}`}
                    disabled={busyCmd || plot.herb_id === null || !plot.ripe}
                    data-testid={`btn-abode-harvest-${plot.plot_index}`}
                    title={
                      plot.herb_id === null
                        ? uiText(lang, "Plant an herb before harvesting.", "Cần gieo dược thảo trước khi thu hoạch.")
                        : !plot.ripe
                          ? uiText(lang, "Crop is not mature yet.", "Dược thảo chưa chín.")
                          : undefined
                    }
                    onClick={() =>
                      void onRunAction(
                        () =>
                          dispatchWindowCommand({
                            kind: "craft_action",
                            action: "harvest",
                            recipe_id: plot.herb_id ?? activeHerb,
                            qty: 1,
                            target_item_id: String(plot.plot_index),
                          }),
                        "harvest",
                        "sfx_field_harvest",
                      )
                    }
                  >
                    {uiText(lang, "Harvest", "Thu hoạch")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd || plot.herb_id === null || !plot.ripe}
                    title={
                      plot.herb_id === null
                        ? uiText(lang, "Plant an herb before harvesting.", "Cần gieo dược thảo trước khi thu hoạch.")
                        : !plot.ripe
                          ? uiText(lang, "Crop is not mature yet.", "Dược thảo chưa chín.")
                          : undefined
                    }
                    onClick={() =>
                      void onRunAction(
                        () =>
                          dispatchWindowCommand({
                            kind: "abode_op",
                            op: "harvest_and_replant",
                            place_id: data.place_id,
                            work_id: null,
                            herb_id: activeHerb || null,
                            plot_index: plot.plot_index,
                            seasons: null,
                          }),
                        "harvest",
                        "sfx_field_harvest",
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
  );
}
