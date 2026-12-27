/**
 * Herb garden plot stacked rows + Spirit Field Plant Plan inset for Cave Abode (`abode/`).
 *
 * Renders full-width v1 horizontal plot rows, `seal_jade.png` ripe badges, compact `46px`
 * empty soil rows, `Harvest All Ripe` / `Plant All` sequential batch actions, bottom
 * `Plant Seed` CTA, and the `Spirit Field · Plant Plan` inset below to eliminate lower-left void.
 */

import type { AbodeDetailView } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  ABODE_ICON_SOCKET_STYLE,
  ABODE_PLOT_GRID_STYLE,
  ABODE_SEAL_JADE_URL,
  formatAbodeElementLabel,
  formatAbodeHerbOrRecipeName,
  resolveAbodeHerbIcon,
  type AbodeHerbMeta,
  type AbodeRecipeMeta,
} from "./abode_helpers.js";
import { formatAccentedSlug } from "../character/character_helpers.js";

function formatAbodeSlug(slug: string): string {
  const named = formatAbodeHerbOrRecipeName(slug);
  return named !== slug ? named : formatAccentedSlug(slug);
}

export interface AbodePlotsSectionProps {
  readonly data: AbodeDetailView;
  readonly lang: UiLang;
  readonly activeHerb: string;
  readonly onSelectHerb: (herbId: string) => void;
  readonly recipeIds: readonly string[];
  readonly activeRecipe: string;
  readonly onSelectRecipe: (recipeId: string) => void;
  readonly herbMetaMap?: ReadonlyMap<string, AbodeHerbMeta>;
  readonly recipeMetaMap?: ReadonlyMap<string, AbodeRecipeMeta>;
  readonly busyCmd: boolean;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "harvest" | "abode_heal",
    sfxCue?: "sfx_field_plant" | "sfx_field_harvest",
  ) => Promise<void>;
}

/** Displays stacked horizontal Spirit Field plot rows and the Plant Plan inset below. */
export function AbodePlotsSection({
  data,
  lang,
  activeHerb,
  onSelectHerb,
  recipeIds,
  activeRecipe,
  onSelectRecipe,
  herbMetaMap,
  recipeMetaMap,
  busyCmd,
  onRunAction,
}: AbodePlotsSectionProps) {
  const activeRecipeMeta = recipeMetaMap?.get(activeRecipe);
  const unripePlots = data.plots.filter((p) => p.herb_id !== null && !p.ripe && p.seasons_left > 0);
  const nearestUnripePlot = unripePlots.reduce<(typeof unripePlots)[number] | null>(
    (best, cur) => (best === null || cur.seasons_left < best.seasons_left ? cur : best),
    null,
  );
  const nextRipeSeasons = nearestUnripePlot !== null ? nearestUnripePlot.seasons_left : null;
  const retreatTargetId = nearestUnripePlot?.herb_id ?? (activeRecipe || activeHerb);
  const ripePlots = data.plots.filter((p) => p.herb_id !== null && p.ripe);
  const emptyPlots = data.plots.filter((p) => p.herb_id === null);
  const plantedCount = data.plots.length - emptyPlots.length;
  const firstEmptyPlot = emptyPlots[0] ?? null;

  const handleHarvestAllRipe = (): void => {
    if (ripePlots.length === 0) return;
    void onRunAction(
      async () => {
        let lastRes: WindowCommandResult = { ok: true, message: "", errorCode: null };
        for (const p of ripePlots) {
          lastRes = await dispatchWindowCommand({
            kind: "craft_action",
            action: "harvest",
            recipe_id: p.herb_id ?? activeHerb,
            qty: 1,
            target_item_id: String(p.plot_index),
          });
          if (!lastRes.ok) return lastRes;
        }
        return lastRes;
      },
      "harvest",
      "sfx_field_harvest",
    );
  };

  const handlePlantAllEmpty = (): void => {
    if (emptyPlots.length === 0 || activeHerb.length === 0) return;
    void onRunAction(
      async () => {
        let lastRes: WindowCommandResult = { ok: true, message: "", errorCode: null };
        for (const p of emptyPlots) {
          lastRes = await dispatchWindowCommand({
            kind: "craft_action",
            action: "plant",
            recipe_id: activeHerb,
            qty: 1,
            target_item_id: String(p.plot_index),
          });
          if (!lastRes.ok) return lastRes;
        }
        return lastRes;
      },
      "abode_heal",
      "sfx_field_plant",
    );
  };

  return (
    <>
      <section id="abode-sec-field" className="ttd-abode-inset">
        <h3 className="ttd-abode-section-h3">
          <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img
              src="/assets/icons/buildings/spirit_fields.png"
              alt=""
              aria-hidden="true"
              width={18}
              height={18}
              style={{ objectFit: "contain" }}
            />
            {uiText(lang, "Spirit Field · Plots", "Linh Điền · Ruộng Thuốc", "灵田药圃")}
          </span>
          <span style={SUBTLE_LABEL_STYLE}>
            {uiText(
              lang,
              `Plots: ${plantedCount}/${data.plots.length} · Ripe: ${ripePlots.length}`,
              `Ô: ${plantedCount}/${data.plots.length} · Chín: ${ripePlots.length}`,
              `药田 ${plantedCount}/${data.plots.length} · 成熟 ${ripePlots.length}`,
            )}
          </span>
        </h3>
        <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />

        <div style={{ ...FILTER_ROW_STYLE, justifyContent: "space-between" }}>
          <div style={FILTER_ROW_STYLE}>
            <button
              type="button"
              className={ripePlots.length > 0 ? "ttd-btn ttd-btn-compact ttd-btn-commit" : "ttd-wood-btn"}
              disabled={busyCmd || ripePlots.length === 0}
              data-testid="btn-abode-harvest-all"
              onClick={handleHarvestAllRipe}
            >
              {uiText(lang, `Harvest All Ripe (${ripePlots.length})`, `Thu Tất Cả (${ripePlots.length})`, `全部采收 (${ripePlots.length})`)}
            </button>
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={busyCmd || emptyPlots.length === 0 || activeHerb.length === 0}
              data-testid="btn-abode-plant-all"
              onClick={handlePlantAllEmpty}
            >
              {uiText(lang, `Plant All (${emptyPlots.length})`, `Gieo Tất Cả (${emptyPlots.length})`, `全部播种 (${emptyPlots.length})`)}
            </button>
          </div>

          {nextRipeSeasons !== null && (
            <button
              type="button"
              className="ttd-wood-btn"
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
                `闭关待熟 (${nextRipeSeasons}季)`,
              )}
            </button>
          )}
        </div>

        {data.plots.length === 0 ? (
          <div style={NOTICE_STYLE} data-testid="abode-plots-empty">
            {uiText(
              lang,
              "No herb plots unlocked yet. Claim or raise your Cave Abode to expand spiritual soil.",
              "Chưa mở khóa linh điền. Hãy khai hoặc nâng bậc Động Phủ để mở thêm ruộng thuốc.",
              "尚未开辟灵田。请开辟或提升洞府阶位以扩展药圃。",
            )}
          </div>
        ) : (
          <div style={ABODE_PLOT_GRID_STYLE} data-testid="abode-plots-grid">
            {data.plots.map((plot) => {
              const pct = Math.max(0, Math.min(100, Math.round(plot.progress * 100)));
              const isEmpty = plot.herb_id === null;
              const herbIcon = isEmpty
                ? "/assets/icons/buildings/spirit_fields.png"
                : resolveAbodeHerbIcon(plot.herb_id);
              const herbMeta = plot.herb_id !== null ? herbMetaMap?.get(plot.herb_id) : undefined;
              const plotLabel = isEmpty
                ? uiText(lang, "Empty — Fallow soil", "Trống — Đất nghỉ", "空地")
                : plot.herb_name.trim() && plot.herb_name !== plot.herb_id
                  ? plot.herb_name
                  : formatAbodeHerbOrRecipeName(plot.herb_id ?? "");
              const plotTip = createTooltipTriggerProps({
                entityKey: `ui:abode:plot:${plot.plot_index}`,
                inlineFallback: buildInlineTooltip(
                  `ui:abode:plot:${plot.plot_index}`,
                  uiText(lang, `Plot ${plot.plot_index + 1}: ${plotLabel}`, `Ô ${plot.plot_index + 1}: ${plotLabel}`, `药田 ${plot.plot_index + 1}：${plotLabel}`),
                  isEmpty
                    ? uiText(lang, "Empty soil ready to sow an herb seed.", "Đất trống sẵn sàng gieo hạt dược thảo.", "空地可播种灵药。")
                    : uiText(
                        lang,
                        `${herbMeta ? `${formatAbodeElementLabel(herbMeta.element, lang)} · matures in ~${herbMeta.matureYears}y · base value ${herbMeta.baseValue} LT. ` : ""}${plot.ripe ? "Ready to harvest." : `${plot.seasons_left} season(s) remaining (${pct}% grown).`}`,
                        `${herbMeta ? `${formatAbodeElementLabel(herbMeta.element, lang)} · chín sau ~${herbMeta.matureYears} năm · giá gốc ${herbMeta.baseValue} LT. ` : ""}${plot.ripe ? "Đã chín, sẵn sàng thu hoạch." : `Còn ${plot.seasons_left} quý (${pct}%).`}`,
                        `${herbMeta ? `${formatAbodeElementLabel(herbMeta.element, lang)} · 约${herbMeta.matureYears}年成熟 · 基准值 ${herbMeta.baseValue} 灵石。` : ""}${plot.ripe ? "已成熟，可采收。" : `剩余 ${plot.seasons_left} 季（${pct}%）。`}`,
                      ),
                ),
              });
              const plantTip = createTooltipTriggerProps({
                entityKey: `ui:abode:plant:${plot.plot_index}`,
                inlineFallback: buildInlineTooltip(
                  `ui:abode:plant:${plot.plot_index}`,
                  uiText(lang, "Plant Herb", "Gieo Dược Thảo", "种植灵药"),
                  plot.herb_id !== null
                    ? uiText(lang, "Plot is occupied; wait until ripe and harvest first.", "Ô đã có cây; chờ chín rồi thu hoạch trước.", "该药田已种植，请待成熟采收后再种。")
                    : uiText(lang, "Sow the selected herb seed into this fallow plot.", "Gieo giống dược thảo đang chọn vào ô đất trống.", "将所选灵药播种至空药田。"),
                ),
              });
              const harvestReason = plot.herb_id === null
                ? uiText(lang, "Plant an herb before harvesting.", "Cần gieo dược thảo trước khi thu hoạch.", "请先播种灵药再采收。")
                : !plot.ripe
                  ? uiText(lang, "Crop is not mature yet.", "Dược thảo chưa chín.", "灵药尚未成熟。")
                  : uiText(lang, "Harvest this mature herb into your inventory.", "Thu hoạch dược thảo chín về hành trang.", "将成熟灵药收入行囊。");
              const harvestTip = createTooltipTriggerProps({
                entityKey: `ui:abode:harvest:${plot.plot_index}`,
                inlineFallback: buildInlineTooltip(`ui:abode:harvest:${plot.plot_index}`, uiText(lang, "Harvest Herb", "Thu Hoạch", "采收灵药"), harvestReason),
              });
              const replantTip = createTooltipTriggerProps({
                entityKey: `ui:abode:replant:${plot.plot_index}`,
                inlineFallback: buildInlineTooltip(`ui:abode:replant:${plot.plot_index}`, uiText(lang, "Harvest & Replant", "Thu & Gieo Lại", "采收并重种"), harvestReason),
              });
              return (
                <article
                  key={plot.plot_index}
                  tabIndex={0}
                  {...plotTip}
                  className={`ttd-abode-plot-row ${isEmpty ? "ttd-abode-plot-row-empty" : ""}`}
                  style={{ borderColor: plot.ripe ? "var(--ttd-jade)" : "var(--ttd-parchment-border)" }}
                  data-testid={`abode-plot-${plot.plot_index}`}
                >
                  <div style={{ ...ABODE_ICON_SOCKET_STYLE, borderColor: plot.ripe ? "var(--ttd-jade)" : "var(--ttd-sepia-line)" }}>
                    <img src={herbIcon} alt={plot.herb_name} width={30} height={30} decoding="sync" style={{ objectFit: "contain", opacity: isEmpty ? 0.72 : 1 }} />
                  </div>

                  <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
                    <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
                      <strong style={{ color: plot.ripe ? "var(--ttd-delta-pos)" : "var(--ttd-ink-dark)" }}>
                        {uiText(lang, `Plot ${plot.plot_index + 1}: ${plotLabel}`, `Ô ${plot.plot_index + 1}: ${plotLabel}`, `药田 ${plot.plot_index + 1}：${plotLabel}`)}
                      </strong>
                      {plot.ripe ? (
                        <span className="ttd-abode-ripe-pill">
                          <img src={ABODE_SEAL_JADE_URL} alt="" aria-hidden="true" width={15} height={15} decoding="sync" />
                          {uiText(lang, "Ripe", "Đã chín", "成熟")}
                        </span>
                      ) : !isEmpty ? (
                        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                          {uiText(lang, `${plot.seasons_left}q left · ${pct}%`, `Còn ${plot.seasons_left} quý · ${pct}%`, `剩 ${plot.seasons_left} 季 · ${pct}%`)}
                        </span>
                      ) : null}
                      {herbMeta !== undefined && (
                        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>
                          {formatAbodeElementLabel(herbMeta.element, lang)} · ~{herbMeta.matureYears}y
                        </span>
                      )}
                    </div>

                    {!isEmpty && (
                      <div className="ttd-kit-bar-trough" style={{ height: 7, minHeight: 7 }}>
                        <div style={{ height: "100%", width: `${pct}%`, backgroundColor: plot.ripe ? "var(--ttd-cult-bar-fill)" : "var(--ttd-brass-bright)", borderRadius: 2 }} />
                      </div>
                    )}
                  </div>

                  <div style={{ ...FILTER_ROW_STYLE, flexShrink: 0 }}>
                    <span style={{ display: "inline-flex" }} {...plantTip}>
                      <button
                        type="button"
                        className="ttd-wood-btn"
                        disabled={busyCmd || activeHerb.length === 0 || plot.herb_id !== null}
                        onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "craft_action", action: "plant", recipe_id: activeHerb, qty: 1, target_item_id: String(plot.plot_index) }), "abode_heal", "sfx_field_plant")}
                      >
                        {uiText(lang, "Plant", "Gieo", "种植")}
                      </button>
                    </span>
                    <span style={{ display: "inline-flex" }} {...harvestTip}>
                      <button
                        type="button"
                        className="ttd-wood-btn"
                        disabled={busyCmd || plot.herb_id === null || !plot.ripe}
                        data-testid={`btn-abode-harvest-${plot.plot_index}`}
                        onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "craft_action", action: "harvest", recipe_id: plot.herb_id ?? activeHerb, qty: 1, target_item_id: String(plot.plot_index) }), "harvest", "sfx_field_harvest")}
                      >
                        {uiText(lang, "Harvest", "Thu hoạch", "采收")}
                      </button>
                    </span>
                    <span style={{ display: "inline-flex" }} {...replantTip}>
                      <button
                        type="button"
                        className="ttd-wood-btn"
                        disabled={busyCmd || plot.herb_id === null || !plot.ripe}
                        onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "abode_op", op: "harvest_and_replant", place_id: data.place_id, work_id: null, herb_id: activeHerb || null, plot_index: plot.plot_index, seasons: null }), "harvest", "sfx_field_harvest")}
                      >
                        {uiText(lang, "Replant", "Gieo Lại", "重种")}
                      </button>
                    </span>
                  </div>
                </article>
              );
            })}
          </div>
        )}

        {data.known_herbs.length > 0 && (
          <div
            style={{
              ...FILTER_ROW_STYLE,
              justifyContent: "space-between",
              padding: "6px 8px",
              borderRadius: 2,
              border: "1px solid var(--ttd-parchment-border)",
              backgroundColor: "var(--ttd-parchment-base)",
            }}
          >
            <div style={{ display: "flex", alignItems: "center", gap: 8, flex: 1, minWidth: 180 }}>
              <span style={{ ...ABODE_ICON_SOCKET_STYLE, width: 28, height: 28 }}>
                <img
                  src={resolveAbodeHerbIcon(activeHerb)}
                  alt=""
                  aria-hidden="true"
                  width={22}
                  height={22}
                  style={{ objectFit: "contain" }}
                />
              </span>
              <select
                className="ttd-input"
                value={activeHerb}
                style={{ flex: 1, minWidth: 140 }}
                aria-label={uiText(lang, "Seed to plant", "Giống gieo trồng", "待种灵药")}
                data-testid="abode-herb-select"
                onChange={(ev) => onSelectHerb(ev.target.value)}
              >
                {data.known_herbs.map((herbId) => (
                  <option key={herbId} value={herbId}>
                    {formatAbodeSlug(herbId)}
                  </option>
                ))}
              </select>
            </div>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              style={{ flex: "0 0 auto", width: "auto" }}
              disabled={busyCmd || activeHerb.length === 0 || firstEmptyPlot === null}
              data-testid="btn-abode-plant-seed"
              onClick={() => {
                if (firstEmptyPlot === null) return;
                void onRunAction(
                  () =>
                    dispatchWindowCommand({
                      kind: "craft_action",
                      action: "plant",
                      recipe_id: activeHerb,
                      qty: 1,
                      target_item_id: String(firstEmptyPlot.plot_index),
                    }),
                  "abode_heal",
                  "sfx_field_plant",
                );
              }}
            >
              {uiText(lang, "Plant Seed", "Gieo Hạt", "播种")}
            </button>
          </div>
        )}
      </section>

      <section id="abode-sec-plan" className="ttd-abode-inset" data-testid="abode-plant-plan-section">
        <h3 className="ttd-abode-section-h3">
          <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img
              src="/assets/icons/buildings/alchemy_hall.png"
              alt=""
              aria-hidden="true"
              width={18}
              height={18}
              style={{ objectFit: "contain" }}
            />
            {uiText(lang, "Spirit Field · Plant Plan", "Linh Điền · Kế Hoạch Gieo Trồng", "灵田种植方案")}
          </span>
          {activeRecipe.length > 0 && (
            <span style={SUBTLE_LABEL_STYLE}>{formatAbodeSlug(activeRecipe)}</span>
          )}
        </h3>
        <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />
        <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
          {uiText(
            lang,
            "Assign a breakthrough pill recipe so fallow plots automatically sow its required main herbs.",
            "Chọn đan phương đột phá để tự động gieo các vị linh dược chính trên những ô đất trống.",
            "指定突破丹方后，空药田将自动播种所需主药。",
          )}
        </p>
        {activeRecipeMeta !== undefined && activeRecipeMeta.mainHerb !== null && (
          <div
            style={{
              display: "flex",
              flexWrap: "wrap",
              alignItems: "center",
              gap: 8,
              padding: "6px 8px",
              borderRadius: 2,
              border: "1px solid var(--ttd-parchment-border)",
              backgroundColor: "var(--ttd-parchment-base)",
              fontSize: "var(--ttd-text-xs)",
            }}
            data-testid="abode-plant-plan-projection"
          >
            <img
              src={resolveAbodeHerbIcon(activeRecipeMeta.mainHerb)}
              alt=""
              aria-hidden="true"
              width={20}
              height={20}
              decoding="sync"
              style={{ objectFit: "contain" }}
            />
            <span style={{ color: "var(--ttd-ink-dark)" }}>
              <strong>{uiText(lang, "Main Herb:", "Chủ dược:", "主药：")}</strong>{" "}
              {formatAbodeHerbOrRecipeName(activeRecipeMeta.mainHerb)} ×{activeRecipeMeta.mainQty}
              {activeRecipeMeta.minAge > 0
                ? uiText(lang, ` (min ${activeRecipeMeta.minAge}y)`, ` (tối thiểu ${activeRecipeMeta.minAge} năm)`, `（需${activeRecipeMeta.minAge}年）`)
                : ""}
            </span>
            <span style={{ color: "var(--ttd-ink-gilt)" }}>
              {uiText(
                lang,
                `Yield: ${activeRecipeMeta.yieldQty} pill(s) · ${emptyPlots.length} fallow plot(s) ready`,
                `Sản lượng: ${activeRecipeMeta.yieldQty} viên · ${emptyPlots.length} ô trống`,
                `产出 ${activeRecipeMeta.yieldQty} 枚 · 空地 ${emptyPlots.length} 块`,
              )}
            </span>
          </div>
        )}
        <div style={FILTER_ROW_STYLE}>
          {recipeIds.length > 0 && (
            <label style={{ display: "flex", alignItems: "center", gap: 6, flex: 1, minWidth: 180, fontSize: "var(--ttd-text-compact)" }}>
              <span style={{ color: "var(--ttd-ink-muted)" }}>
                {uiText(lang, "Recipe:", "Đan phương:", "丹方：")}
              </span>
              <select
                className="ttd-input"
                value={activeRecipe}
                style={{ flex: 1 }}
                data-testid="abode-recipe-select"
                onChange={(ev) => onSelectRecipe(ev.target.value)}
              >
                {recipeIds.map((rid) => (
                  <option key={rid} value={rid}>
                    {formatAbodeSlug(rid)}
                  </option>
                ))}
              </select>
            </label>
          )}
          <button
            type="button"
            className="ttd-wood-btn"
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
            {uiText(lang, "Apply Plant Plan", "Áp Dụng Kế Hoạch", "应用方案")}
          </button>
        </div>
      </section>
    </>
  );
}
