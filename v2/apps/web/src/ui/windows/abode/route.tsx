/**
 * Auto-registered `abode` full-screen warm-parchment Cave Abode sanctuary backed by
 * live `ViewReq::AbodeDetail`.
 *
 * Uses real painted `bubble_abode.png`, `resolvePlaceArt`, `herb_*.png`,
 * `resolveBuildingIcon`, `ho_thanh_dai_tran.png`, `BuildPreflightStrip`,
 * `IllustratedFrame`, `ttd-kit-bar-trough` Qi meters, `NonCombatFxController`
 * (`abode_heal` / `harvest` flipbooks + `spirit_array` backdrop), and audio cues.
 */

import { useCallback, useEffect, useRef, useState } from "react";
import type { AbodeDetailView, SettingsView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { NonCombatFxController } from "../../../render/fx/non_combat_fx.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { BuildPreflightStrip, type PreflightBadgeItem } from "../../components/BuildPreflightStrip.js";
import { IllustratedFrame } from "../../components/IllustratedFrame.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatLt,
  formatNum,
  formatUserCommandError,
  humanizeSlug,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import { useEffectiveReducedMotion } from "../fight/reduced_motion.js";
import {
  ABODE_EMBLEM_URL,
  ABODE_HUD_LT_URL,
  ABODE_HUD_QI_URL,
  ABODE_HUD_SECT_URL,
  ABODE_SCREEN_STYLE,
  ABODE_SCROLL_STYLE,
  ABODE_TWO_COL_STYLE,
  resolveAbodePlacePlate,
} from "./abode_helpers.js";
import { AbodeHeaderActions } from "./AbodeHeaderActions.js";
import { AbodePlotsSection } from "./AbodePlotsSection.js";
import { AbodeWorksSection } from "./AbodeWorksSection.js";

export const route: WindowRouteMeta = {
  kind: "abode",
  surface: "full_screen",
  hotkey: "a",
  titleKey: "ui.abode.title",
};

function AbodeScreen(props: WindowRouteProps) {
  const lang = useWindowLocale();
  const fxStageRef = useRef<HTMLDivElement | null>(null);
  const fxRef = useRef<NonCombatFxController | null>(null);
  const [selectedHerb, setSelectedHerb] = useState<string>("");
  const [selectedRecipe, setSelectedRecipe] = useState<string>("");
  const [recipeIds, setRecipeIds] = useState<readonly string[]>([]);
  const [recipeLoadError, setRecipeLoadError] = useState<string | null>(null);
  const [recipeRetryTick, setRecipeRetryTick] = useState<number>(0);
  const [sleepSeasons, setSleepSeasons] = useState<number>(4);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<AbodeDetailView & { readonly kind: "abode_detail" }>(
    "abode_detail",
    { kind: "abode_detail" },
  );
  const settingsQuery = useWindowQuery<SettingsView & { readonly kind: "settings" }>(
    "settings",
    { kind: "settings" },
  );
  const reducedMotion = useEffectiveReducedMotion(settingsQuery.data?.reduced_motion);

  const data = query.data;
  const isRented = data?.is_rented === true;

  const reloadRecipes = useCallback(() => {
    setRecipeRetryTick((n) => n + 1);
  }, []);

  useEffect(() => {
    let cancelled = false;
    setRecipeLoadError(null);
    void fetch("/assets/data/items_recipes.json")
      .then((res) => {
        if (!res.ok) throw new Error(`HTTP ${res.status}`);
        return res.json() as Promise<unknown>;
      })
      .then((raw) => {
        if (cancelled || typeof raw !== "object" || raw === null) return;
        const recs = (raw as { readonly recipes?: unknown }).recipes;
        const ids: string[] = [];
        if (Array.isArray(recs)) {
          for (const item of recs) {
            if (typeof item === "object" && item !== null && typeof (item as { id?: unknown }).id === "string") {
              ids.push((item as { id: string }).id);
            }
          }
        } else if (typeof recs === "object" && recs !== null) {
          ids.push(...Object.keys(recs));
        }
        if (ids.length > 0) setRecipeIds(ids);
      })
      .catch((err: unknown) => {
        if (!cancelled) {
          setRecipeLoadError(err instanceof Error ? err.message : String(err));
        }
      });
    return () => {
      cancelled = true;
    };
  }, [recipeRetryTick]);

  useEffect(() => {
    const controller = new NonCombatFxController(reducedMotion);
    fxRef.current = controller;
    if (fxStageRef.current !== null) {
      controller.attachOverlay(fxStageRef.current);
      controller.attachSpiritArrayLayer(1);
    }
    return () => {
      controller.dispose();
      fxRef.current = null;
    };
  }, []);

  useEffect(() => {
    fxRef.current?.setReducedMotion(reducedMotion);
  }, [reducedMotion]);

  useEffect(() => {
    if (data === null || fxRef.current === null) return;
    fxRef.current.attachSpiritArrayLayer(Math.max(1, data.array_level));
  }, [data?.array_level]);

  const runAction = async (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "harvest" | "abode_heal",
    sfxCue?: "sfx_field_plant" | "sfx_field_harvest",
  ): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      if (sfxCue !== undefined) playGameSfx(sfxCue);
      else playUiCue("button_click");
      if (fxCue !== undefined && fxRef.current !== null) {
        fxRef.current.trigger(fxCue, { intensity: 0.78, durationSec: 1.1 });
      }
      query.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  const activeHerb =
    selectedHerb.length > 0 && (data?.known_herbs.includes(selectedHerb) ?? false)
      ? selectedHerb
      : (data?.known_herbs[0] ?? "");
  const activeRecipe =
    selectedRecipe.length > 0 && recipeIds.includes(selectedRecipe)
      ? selectedRecipe
      : (recipeIds[0] ?? "");
  const busyOrLocked = busyCmd || props.locked;
  const qiPct = data !== null ? Math.max(0, Math.min(100, (data.qi_density / 4.0) * 100)) : 0;

  const preflightItems: PreflightBadgeItem[] = [];
  if (data !== null) {
    preflightItems.push({
      id: "abode_status",
      label: data.has_abode
        ? uiText(lang, `Grade ${data.abode_grade} Sanctuary`, `Động Phủ Bậc ${data.abode_grade}`, `${data.abode_grade}阶洞府`)
        : uiText(lang, "Unclaimed Grounds", "Chưa Khai Phủ", "尚未开辟"),
      tone: data.has_abode ? "ok" : "warn",
      icon: data.has_abode ? "ok" : "warn",
    });
    preflightItems.push({
      id: "upkeep",
      label:
        data.unpaid_seasons > 0
          ? uiText(lang, `${data.unpaid_seasons} Unpaid Seasons`, `Nợ ${data.unpaid_seasons} Quý`, `欠费 ${data.unpaid_seasons} 季`)
          : uiText(lang, "Upkeep Current", "Không Nợ Phí", "租金已清"),
      tone: data.unpaid_seasons > 0 ? "error" : "ok",
      icon: data.unpaid_seasons > 0 ? "lock" : "ok",
    });
    const ripe = data.plots.filter((p) => p.ripe).length;
    if (ripe > 0) {
      preflightItems.push({
        id: "ripe_herbs",
        label: uiText(lang, `${ripe} Ripe Plots`, `${ripe} Ruộng Đã Chín`, `${ripe} 块药田已成熟`),
        tone: "ok",
        icon: "ok",
      });
    }
  }

  return (
    <div
      ref={fxStageRef}
      className="ttd-parchment-window"
      style={ABODE_SCREEN_STYLE}
      data-testid="window-abode"
    >
      <div style={{ ...LIST_STACK_STYLE, ...ABODE_SCROLL_STYLE }}>
        {cmdStatus !== null && (
          <div
            style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
            role={cmdStatus.ok ? "status" : "alert"}
            data-testid="abode-command-status"
          >
            {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
          </div>
        )}

        {query.loading && data === null && (
          <div style={NOTICE_STYLE}>
            {uiText(lang, "Loading Cave Abode...", "Đang tải Động Phủ...", "正在加载洞府...")}
          </div>
        )}

        {query.error !== null && (
          <div style={ERROR_NOTICE_STYLE} role="alert">
            {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
          </div>
        )}

        {recipeLoadError !== null && (
          <div
            style={{ ...NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}
            role="status"
            data-testid="abode-recipe-load-warning"
          >
            <span>
              {uiText(
                lang,
                `Plant-plan recipe catalog failed to load (${recipeLoadError}).`,
                `Không tải được danh mục đan phương gieo trồng (${recipeLoadError}).`,
                `药田种植方案目录加载失败（${recipeLoadError}）。`,
              )}
            </span>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              onClick={reloadRecipes}
            >
              {uiText(lang, "Retry", "Thử lại", "重试")}
            </button>
          </div>
        )}

        {data !== null && (
          <>
            <IllustratedFrame
              title={data.place_name}
              subtitle={uiText(
                lang,
                "Cultivate ambient spiritual qi, tend medicinal plots, and erect protective formations.",
                "Tụ hội linh khí, chăm sóc dược viên và bố trí hộ phủ đại trận.",
                "汇聚灵气，照料药田并布置护府大阵。",
              )}
              iconUrl={ABODE_EMBLEM_URL}
              realmTone={Math.max(0, data.abode_grade)}
              testId="abode-hero-frame"
              badge={
                <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass-bright)" }}>
                  {data.has_abode
                    ? `${isRented ? uiText(lang, "Rented", "Thuê", "租住") : uiText(lang, "Cave", "Động Phủ", "洞府")} · ${uiText(lang, "Grade", "Bậc", "阶位")} ${data.abode_grade}`
                    : uiText(lang, "Unclaimed", "Chưa khai phủ", "未开辟")}
                </span>
              }
              headerAction={
                <AbodeHeaderActions
                  data={data}
                  lang={lang}
                  subject={props.subject}
                  busyOrLocked={busyOrLocked}
                  onSetStatus={setCmdStatus}
                  onRefetch={query.refetch}
                  onRunAction={runAction}
                />
              }
            >
              <div style={{ display: "flex", gap: 12, flexWrap: "wrap", alignItems: "center" }}>
                <div
                  style={{
                    width: 148,
                    height: 92,
                    flexShrink: 0,
                    borderRadius: 4,
                    overflow: "hidden",
                    border: "1.5px solid var(--ttd-sepia-line)",
                    backgroundColor: "var(--ttd-lacquer-deep)",
                  }}
                >
                  <img
                    src={resolveAbodePlacePlate(data.place_id)}
                    alt={data.place_name}
                    style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
                  />
                </div>

                <div style={{ flex: 1, minWidth: 220, display: "flex", flexDirection: "column", gap: 8 }}>
                  <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
                    <span
                      style={{
                        fontFamily: "var(--ttd-font-heading)",
                        fontSize: "var(--ttd-text-heading)",
                        fontWeight: 600,
                        color: "var(--ttd-ink-gilt)",
                      }}
                      data-testid="abode-place-name"
                    >
                      {data.place_name}
                    </span>
                    {data.abode_slot !== null && (
                      <span style={PILL_BADGE_STYLE}>{humanizeSlug(data.abode_slot)}</span>
                    )}
                    {data.place_id !== null && (
                      <EntityLink
                        entityKey={data.place_id}
                        label={data.place_name}
                        targetKind="places"
                      />
                    )}
                  </div>

                  <div
                    style={{
                      display: "grid",
                      gridTemplateColumns: "repeat(auto-fit, minmax(120px, 1fr))",
                      gap: 6,
                    }}
                  >
                    <div style={KPI_BOX_STYLE}>
                      <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 4 }}>
                        <img src={ABODE_HUD_QI_URL} alt="" aria-hidden="true" width={12} height={12} />
                        {uiText(lang, "Qi Density", "Mật độ linh khí", "灵气浓度")}
                      </span>
                      <span style={KPI_VALUE_STYLE} data-testid="abode-qi-density">
                        {formatNum(data.qi_density, 2)}x
                      </span>
                    </div>
                    <div style={KPI_BOX_STYLE}>
                      <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 4 }}>
                        <img src={ABODE_HUD_SECT_URL} alt="" aria-hidden="true" width={12} height={12} />
                        {uiText(lang, "Tu Linh Array", "Tụ Linh Trận", "聚灵阵")}
                      </span>
                      <span style={KPI_VALUE_STYLE} data-testid="abode-array-level">
                        {uiText(lang, `Lv. ${data.array_level}`, `Cấp ${data.array_level}`, `${data.array_level}级`)}
                      </span>
                    </div>
                    <div style={KPI_BOX_STYLE}>
                      <span style={SUBTLE_LABEL_STYLE}>
                        {uiText(lang, "Unpaid Seasons", "Quý nợ thuê", "欠费季数")}
                      </span>
                      <span
                        style={{
                          ...KPI_VALUE_STYLE,
                          color:
                            data.unpaid_seasons > 0
                              ? "var(--ttd-cinnabar-light)"
                              : "var(--ttd-jade)",
                        }}
                      >
                        {data.unpaid_seasons}
                      </span>
                    </div>
                    <div style={KPI_BOX_STYLE}>
                      <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 4 }}>
                        <img src={ABODE_HUD_LT_URL} alt="" aria-hidden="true" width={12} height={12} />
                        {uiText(lang, "Player Balance", "Linh thạch", "灵石余额")}
                      </span>
                      <span style={KPI_VALUE_STYLE} data-testid="abode-balance">
                        {formatLt(data.player_balance)}
                      </span>
                    </div>
                  </div>

                  <div className="ttd-kit-bar-trough" style={{ height: 10 }}>
                    <div
                      style={{
                        height: "100%",
                        width: `${qiPct.toFixed(1)}%`,
                        backgroundColor: "var(--ttd-cult-bar-fill)",
                        borderRadius: 2,
                      }}
                    />
                  </div>
                </div>
              </div>

              <BuildPreflightStrip
                items={preflightItems}
                lang={lang}
                compact
                testId="abode-preflight"
              />
            </IllustratedFrame>

            <div style={ABODE_TWO_COL_STYLE}>
              <AbodePlotsSection
                data={data}
                lang={lang}
                activeHerb={activeHerb}
                onSelectHerb={setSelectedHerb}
                recipeIds={recipeIds}
                activeRecipe={activeRecipe}
                onSelectRecipe={setSelectedRecipe}
                busyCmd={busyOrLocked}
                onRunAction={runAction}
              />
              <AbodeWorksSection
                data={data}
                lang={lang}
                sleepSeasons={sleepSeasons}
                onChangeSleepSeasons={setSleepSeasons}
                busyCmd={busyOrLocked}
                onRunAction={runAction}
              />
            </div>
          </>
        )}
      </div>
    </div>
  );
}

export default AbodeScreen;
