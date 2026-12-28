/**
 * Auto-registered `abode` full-screen 1:1 v1 Cave Abode sanctuary backed by
 * live `ViewReq::AbodeDetail`.
 *
 * Wrapped in `<FullScreenParchmentShell kind="abode" columnWidth={1440}>` for dark
 * rosewood side gutters, matte parchment column, unobstructed `1416x180` hero
 * painting, hero-scoped `spirit_array` FX gated on `data.array_level > 0`, 4-col `52px`
 * KPI strip, 7-tab `SectionJumpBar`, and balanced `1fr : 1.15fr` two-column content.
 */

import { useCallback, useEffect, useRef, useState } from "react";
import type { AbodeDetailView, SettingsView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { useWindowDynamicTitle } from "../../shell/WindowHostFooterContext.js";
import { NonCombatFxController } from "../../../render/fx/non_combat_fx.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { FullScreenParchmentShell } from "../../components/FullScreenParchmentShell.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  formatUserCommandError,
  humanizeSlug,
  uiText,
  useWindowLocale,
  useWindowQuery,
  warmImageUrls,
  type WindowCommandResult,
} from "../../components/index.js";
import { useEffectiveReducedMotion } from "../fight/reduced_motion.js";
import {
  ABODE_JUMP_TABS,
  loadAbodeHerbMeta,
  parseAbodeRecipeMetaList,
  resolveAbodeHerbIcon,
  resolveAbodePlacePlate,
  resolveAbodeWorkIcon,
  type AbodeHerbMeta,
  type AbodeRecipeMeta,
  type AbodeSectionTabId,
} from "./abode_helpers.js";
import { AbodeHeroSection } from "./AbodeHeroSection.js";
import { AbodeHeaderActions } from "./AbodeHeaderActions.js";
import { AbodePlotsSection } from "./AbodePlotsSection.js";
import { AbodeWorksSection } from "./AbodeWorksSection.js";
import { AbodeTinhTamAndRuins } from "./AbodeTinhTamAndRuins.js";
import { AbodeAlchemySection } from "./AbodeAlchemySection.js";
import "./abode.css";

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
  const pinnedJumpTabRef = useRef<AbodeSectionTabId | null>(null);
  const jumpLockUntilRef = useRef<number>(0);
  const [selectedHerb, setSelectedHerb] = useState<string>("");
  const [selectedRecipe, setSelectedRecipe] = useState<string>("");
  const [recipeIds, setRecipeIds] = useState<readonly string[]>([]);
  const [recipeMetaMap, setRecipeMetaMap] = useState<ReadonlyMap<string, AbodeRecipeMeta>>(() => new Map());
  const [herbMetaMap, setHerbMetaMap] = useState<ReadonlyMap<string, AbodeHerbMeta>>(() => new Map());
  const [recipeLoadError, setRecipeLoadError] = useState<string | null>(null);
  const [recipeRetryTick, setRecipeRetryTick] = useState<number>(0);
  const [sleepSeasons, setSleepSeasons] = useState<number>(4);
  const [activeTab, setActiveTab] = useState<AbodeSectionTabId>("home");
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
  const placeName = data !== null ? data.place_name : "";

  useWindowDynamicTitle(
    "abode",
    placeName.length > 0
      ? uiText(lang, `Abode: ${placeName}`, `Động Phủ: ${placeName}`, `洞府：${placeName}`)
      : null,
  );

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
        const MAIN_HERB_RECIPES = new Set([
          "truc_co_dan",
          "ngung_nguyen_dan",
          "hoa_anh_dan",
          "hoa_than_dan",
        ]);
        const ids: string[] = [];
        if (Array.isArray(recs)) {
          for (const item of recs) {
            if (typeof item === "object" && item !== null && typeof (item as { id?: unknown }).id === "string") {
              const id = (item as { id: string }).id;
              if (MAIN_HERB_RECIPES.has(id)) ids.push(id);
            }
          }
        } else if (typeof recs === "object" && recs !== null) {
          for (const k of Object.keys(recs)) {
            if (MAIN_HERB_RECIPES.has(k)) ids.push(k);
          }
        }
        if (ids.length > 0) setRecipeIds(ids);
        setRecipeMetaMap(parseAbodeRecipeMetaList(raw));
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
    let cancelled = false;
    void loadAbodeHerbMeta().then((map) => {
      if (!cancelled) setHerbMetaMap(map);
    });
    return () => {
      cancelled = true;
    };
  }, []);

  // Pre-warm Abode place plate, tab icons, herb icons, and work icons on load (`W21-09-12`).
  useEffect(() => {
    if (data === null) return;
    const urls = [
      resolveAbodePlacePlate(data.place_id),
      ...ABODE_JUMP_TABS.map((t) => t.icon),
      ...data.plots.map((p) => resolveAbodeHerbIcon(p.herb_id)),
      ...data.works.map((w) => resolveAbodeWorkIcon(w.work_id, w.category)),
    ];
    warmImageUrls(urls);
  }, [data?.place_id, data?.plots.length, data?.works.length]);

  // Scroll-spy keeps jump bar active tab synced with the visible Abode section (`W21-09-07`, `W21b`).
  // Respects explicit jump-tab clicks until the user manually scrolls, preventing 2-col sibling snap-back.
  useEffect(() => {
    if (data === null || typeof IntersectionObserver !== "function" || typeof document === "undefined") {
      return undefined;
    }
    const sectionIds: readonly AbodeSectionTabId[] = ["home", "works", "build", "field", "plan", "retreat", "monument"];
    const elements = sectionIds
      .map((id) => ({ id, el: document.getElementById(`abode-sec-${id}`) }))
      .filter((item): item is { id: AbodeSectionTabId; el: HTMLElement } => item.el !== null);
    if (elements.length === 0) return undefined;
    const releasePinnedJump = (): void => {
      if (Date.now() >= jumpLockUntilRef.current) {
        pinnedJumpTabRef.current = null;
      }
    };
    const onKeyScroll = (ev: KeyboardEvent): void => {
      if (ev.key === "ArrowDown" || ev.key === "ArrowUp" || ev.key === "PageDown" || ev.key === "PageUp" || ev.key === "Home" || ev.key === "End") {
        releasePinnedJump();
      }
    };
    window.addEventListener("wheel", releasePinnedJump, { passive: true });
    window.addEventListener("touchmove", releasePinnedJump, { passive: true });
    window.addEventListener("keydown", onKeyScroll, { passive: true });
    const observer = new IntersectionObserver(
      (entries) => {
        if (Date.now() < jumpLockUntilRef.current || pinnedJumpTabRef.current !== null) return;
        const visible = entries
          .filter((e) => e.isIntersecting)
          .sort((a, b) => a.boundingClientRect.top - b.boundingClientRect.top);
        const top = visible[0];
        if (top !== undefined) {
          const hit = top.target.id.replace("abode-sec-", "") as AbodeSectionTabId;
          if (sectionIds.includes(hit)) setActiveTab(hit);
        }
      },
      { rootMargin: "-12% 0px -60% 0px", threshold: [0, 0.25] },
    );
    for (const item of elements) observer.observe(item.el);
    return () => {
      observer.disconnect();
      window.removeEventListener("wheel", releasePinnedJump);
      window.removeEventListener("touchmove", releasePinnedJump);
      window.removeEventListener("keydown", onKeyScroll);
    };
  }, [data !== null, data?.array_level]);

  // Attach FX controller ONLY to the `180px` hero painting container, never full-screen parchment.
  useEffect(() => {
    if (data === null || fxStageRef.current === null) return undefined;
    const controller = new NonCombatFxController(reducedMotion);
    fxRef.current = controller;
    controller.attachOverlay(fxStageRef.current);
    if (data.array_level > 0) {
      controller.attachSpiritArrayLayer(data.array_level);
    } else {
      controller.clearBackdrop();
    }
    return () => {
      controller.dispose();
      fxRef.current = null;
    };
  }, [data !== null]);

  useEffect(() => {
    fxRef.current?.setReducedMotion(reducedMotion);
  }, [reducedMotion]);

  useEffect(() => {
    if (data === null || fxRef.current === null) return;
    if (data.array_level > 0) {
      fxRef.current.attachSpiritArrayLayer(data.array_level);
    } else {
      fxRef.current.clearBackdrop();
    }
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

  const handleJumpSection = useCallback((tabId: AbodeSectionTabId) => {
    pinnedJumpTabRef.current = tabId;
    jumpLockUntilRef.current = Date.now() + 900;
    setActiveTab(tabId);
    if (typeof document !== "undefined") {
      const target = document.getElementById(`abode-sec-${tabId}`);
      target?.scrollIntoView({ behavior: "smooth", block: "start" });
    }
  }, []);

  const activeHerb =
    selectedHerb.length > 0 && (data?.known_herbs.includes(selectedHerb) ?? false)
      ? selectedHerb
      : (data?.known_herbs[0] ?? "");
  const activeRecipe =
    selectedRecipe.length > 0 && recipeIds.includes(selectedRecipe)
      ? selectedRecipe
      : (recipeIds[0] ?? "");
  const busyOrLocked = busyCmd || props.locked;

  return (
    <FullScreenParchmentShell kind="abode" columnWidth={1440}>
      <div className="ttd-abode-screen" data-testid="window-abode">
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

        {data !== null && data.unpaid_seasons > 0 && (
          <div style={ERROR_NOTICE_STYLE} role="alert" data-testid="abode-unpaid-warning">
            {uiText(
              lang,
              `Upkeep overdue: ${data.unpaid_seasons} unpaid season(s).`,
              `Quá hạn phí thuê: nợ ${data.unpaid_seasons} quý.`,
              `租金逾期：欠费 ${data.unpaid_seasons} 季。`,
            )}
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
              className="ttd-wood-btn"
              onClick={reloadRecipes}
            >
              {uiText(lang, "Retry", "Thử lại", "重试")}
            </button>
          </div>
        )}

        {data !== null && (
          <>
            <AbodeHeroSection
              data={data}
              lang={lang}
              isRented={isRented}
              fxStageRef={fxStageRef}
              activeTab={activeTab}
              onJumpSection={handleJumpSection}
              placeTitleNode={
                <>
                  <span className="ttd-abode-hero-title" data-testid="abode-place-name">
                    {placeName}
                  </span>
                  {data.abode_slot !== null && (
                    <span
                      style={{
                        ...PILL_BADGE_STYLE,
                        backgroundColor: "var(--ttd-lacquer-bg)",
                        color: "var(--ttd-gold-text)",
                        borderColor: "var(--ttd-brass-dim)",
                      }}
                    >
                      {humanizeSlug(data.abode_slot)}
                    </span>
                  )}
                  {data.place_id !== null && (
                    <EntityLink
                      entityKey={data.place_id}
                      label={uiText(lang, "Inspect Place ›", "Xem Địa Điểm ›", "查看地点 ›")}
                      targetKind="places"
                    />
                  )}
                </>
              }
            />

            <div className="ttd-abode-two-col">
              <div className="ttd-abode-col">
                <AbodeHeaderActions
                  data={data}
                  lang={lang}
                  subject={props.subject}
                  busyOrLocked={busyOrLocked}
                  onSetStatus={setCmdStatus}
                  onRefetch={query.refetch}
                  onRunAction={runAction}
                />
                <AbodePlotsSection
                  data={data}
                  lang={lang}
                  activeHerb={activeHerb}
                  onSelectHerb={setSelectedHerb}
                  recipeIds={recipeIds}
                  activeRecipe={activeRecipe}
                  onSelectRecipe={setSelectedRecipe}
                  herbMetaMap={herbMetaMap}
                  recipeMetaMap={recipeMetaMap}
                  busyCmd={busyOrLocked}
                  onRunAction={runAction}
                />
              </div>

              <div className="ttd-abode-col">
                <AbodeWorksSection
                  data={data}
                  lang={lang}
                  sleepSeasons={sleepSeasons}
                  onChangeSleepSeasons={setSleepSeasons}
                  busyCmd={busyOrLocked}
                  onRunAction={runAction}
                />
              </div>
            </div>

            <div className="ttd-abode-two-col">
              <div className="ttd-abode-col">
                <AbodeTinhTamAndRuins
                  placeId={data.place_id}
                  knownRuinIds={data.nearby_ruins}
                  lang={lang}
                  busyCmd={busyOrLocked}
                  onRunAction={runAction}
                />
              </div>
              <div className="ttd-abode-col">
                <AbodeAlchemySection
                  dualFurnaceUnlocked={data.dual_furnace_unlocked}
                  lang={lang}
                  busyCmd={busyOrLocked}
                  onRunAction={runAction}
                />
              </div>
            </div>
          </>
        )}
      </div>
    </FullScreenParchmentShell>
  );
}

export default AbodeScreen;
