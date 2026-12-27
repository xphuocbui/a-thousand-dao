/**
 * Auto-registered `talismans` full-screen 1:1 v1 3-tab Talisman Desk
 * (`Draw`, `Arsenal`, `Wards & Guards`) backed by live `ViewReq::TalismanDetail`.
 *
 * Wrapped in `<FullScreenParchmentShell kind="talismans" columnWidth={1440}>` with
 * zero stretched banners, T1 dark wood chip bar, T2 tab/category/search bar,
 * 37%/63% browsable pattern list + preview/materials/brush desk, and pinned T5 footer.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { InventoryView, SettingsView, TalismanDetailView } from "@ttd/bridge-types";
import { useSimSession } from "../../hud/use_world_session.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { useWindowDynamicTitle } from "../../shell/WindowHostFooterContext.js";
import { NonCombatFxController } from "../../../render/fx/non_combat_fx.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { FullScreenParchmentShell } from "../../components/FullScreenParchmentShell.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  dispatchWindowCommand,
  fetchWindowView,
  formatUserCommandError,
  uiText,
  useResolvedSection,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
  warmImageUrls,
  type WindowCommandResult,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { expandMaterialCounts, reconcileMaterialCounts } from "../beasts/beasts_logic.js";
import { useEffectiveReducedMotion } from "../fight/reduced_motion.js";
import { usePaginatedInventory } from "../inventory/use_paginated_inventory.js";
import { filterSealableCombatTalismans } from "../refining/refining_logic.js";
import { hasActiveSlottedPhuBao, sumQualifyingTalismanMaterialsLt, sumTalismanTotalCharges } from "./talisman_logic.js";
import {
  TALISMAN_CATEGORY_CHIPS,
  TALISMAN_CHIP_STYLE,
  TALISMAN_HALL_ICON,
  TALISMAN_SCREEN_STYLE,
  TALISMAN_SCROLL_STYLE,
  TALISMAN_TABS,
  loadTalismanMaterialRarities,
  resolveTalismanIcon,
  type TalismanCategoryChipId,
  type TalismanTabId,
} from "./talisman_helpers.js";
import { TalismanDrawCanvas } from "./TalismanDrawCanvas.js";
import { TalismanArsenalTab, TalismanGuardsTab, TalismanSealControlBar } from "./TalismanArsenalTab.js";

export const route: WindowRouteMeta = {
  kind: "talismans",
  surface: "full_screen",
  hotkey: "t",
  titleKey: "ui.talismans.title",
};

function resolveTalismanTab(section: string | undefined): TalismanTabId {
  return section === "arsenal" || section === "guards" || section === "draw" ? section : "draw";
}

function TalismansScreen(props: WindowRouteProps) {
  const lang = useWindowLocale();
  const { openOverlay } = useSimSession();
  const { revision } = useWindowRuntimeEpoch();
  const resolvedSection = useResolvedSection("talismans", props.section);
  const fxStageRef = useRef<HTMLDivElement | null>(null);
  const fxRef = useRef<NonCombatFxController | null>(null);
  const [tab, setTab] = useState<TalismanTabId>(() => resolveTalismanTab(resolvedSection));

  useWindowDynamicTitle(
    "talismans",
    uiText(lang, "Talisman Desk (Phù Đạo Workbench)", "Đài Chế Phù (Phù Đạo)", "制符台（符道）"),
  );

  useEffect(() => {
    if (resolvedSection.length > 0) {
      setTab(resolveTalismanTab(resolvedSection));
      setCmdStatus(null);
    }
  }, [resolvedSection]);

  const [selectedPatternId, setSelectedPatternId] = useState("");
  const [categoryFilter, setCategoryFilter] = useState<TalismanCategoryChipId>("all");
  const [searchFolded, setSearchFolded] = useState("");
  const [selectedSealTalismanId, setSelectedSealTalismanId] = useState("");
  const [selectedSealTier, setSelectedSealTier] = useState<number>(3);
  const [selectedSealArtId, setSelectedSealArtId] = useState<string>("");
  const [selectedSealMaterialCounts, setSelectedSealMaterialCounts] = useState<Readonly<Record<string, number>>>({});
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  const [materialRarities, setMaterialRarities] = useState<ReadonlyMap<string, number>>(() => new Map());

  useEffect(() => {
    let cancelled = false;
    void loadTalismanMaterialRarities().then((map) => {
      if (!cancelled) setMaterialRarities(map);
    });
    return () => { cancelled = true; };
  }, []);

  const settingsQuery = useWindowQuery<SettingsView & { readonly kind: "settings" }>(
    "settings",
    { kind: "settings" },
  );
  const reducedMotion = useEffectiveReducedMotion(settingsQuery.data?.reduced_motion);

  useEffect(() => {
    const controller = new NonCombatFxController(reducedMotion);
    fxRef.current = controller;
    if (fxStageRef.current !== null) controller.attachOverlay(fxStageRef.current);
    return () => {
      controller.dispose();
      fxRef.current = null;
    };
  }, []);

  useEffect(() => {
    fxRef.current?.setReducedMotion(reducedMotion);
  }, [reducedMotion]);

  const query = useWindowQuery<TalismanDetailView & { readonly kind: "talisman_detail" }>(
    "talisman_detail",
    { kind: "talisman_detail" },
  );
  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "talismans_inventory_all",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 500 },
  );
  const paginatedInv = usePaginatedInventory({
    firstPageItems: invQuery.data?.items,
    total: invQuery.data?.total ?? 0,
    pageSize: 500,
    category: null,
    revision,
  });

  useEffect(() => {
    if (invQuery.data === null) return;
    setSelectedSealMaterialCounts((prev) => reconcileMaterialCounts(prev, paginatedInv.items));
  }, [invQuery.data, paginatedInv.items]);

  // Local `Ctrl+F` focuses the Talisman pattern search box (`W21-09-11`).
  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onKeyDown = (ev: KeyboardEvent): void => {
      if ((ev.ctrlKey || ev.metaKey) && (ev.key === "f" || ev.key === "F")) {
        const input = document.getElementById("talismans-pattern-search");
        if (input instanceof HTMLInputElement) {
          ev.preventDefault();
          input.focus();
          input.select();
        }
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  // Pre-warm Talisman tab, hall, and pattern icons (`W21-09-12`).
  useEffect(() => {
    const urls = [
      TALISMAN_HALL_ICON,
      ...TALISMAN_TABS.map((t) => t.icon),
      ...(query.data?.patterns.slice(0, 24).map((p) => resolveTalismanIcon(p.pattern_id, p.is_phu_bao, p.element)) ?? []),
    ];
    warmImageUrls(urls);
  }, [query.data?.patterns.length]);

  const selectedSealMaterials = useMemo(
    () => expandMaterialCounts(selectedSealMaterialCounts),
    [selectedSealMaterialCounts],
  );

  const runAction = async (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "seal_glow" | "talisman",
    sfxCue?: "craft_talisman" | "sfx_talisman_brush_seal",
    opts?: { readonly verifyDrawCount?: boolean },
  ): Promise<void> => {
    const prevTotalQty = opts?.verifyDrawCount
      ? sumTalismanTotalCharges(query.data?.talismans ?? [])
      : 0;
    const prevOwnedCount = opts?.verifyDrawCount ? (query.data?.talismans.length ?? 0) : 0;
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    if (res.ok && opts?.verifyDrawCount) {
      let drawFailed = false;
      const refreshed = await fetchWindowView<TalismanDetailView & { readonly kind: "talisman_detail" }>({
        kind: "talisman_detail",
      }).catch(() => null);
      if (refreshed !== null) {
        const nextQty = sumTalismanTotalCharges(refreshed.talismans);
        drawFailed = refreshed.talismans.length <= prevOwnedCount && nextQty <= prevTotalQty;
      }
      setBusyCmd(false);
      setCmdStatus(
        drawFailed
          ? {
              ok: false,
              message: uiText(lang, "Inscription failed — ink was consumed.", "Họa phù thất bại — đã hao tốn chu sa.", "绘符失败——已消耗朱砂。"),
              errorCode: "draw_failed",
            }
          : res,
      );
      if (drawFailed) {
        playUiCue("refusal");
      } else {
        if (sfxCue !== undefined) playGameSfx(sfxCue);
        else playUiCue("button_click");
        if (fxCue !== undefined && fxRef.current !== null) {
          fxRef.current.trigger(fxCue, { intensity: 0.85, durationSec: 1.05 });
        }
      }
      query.refetch();
      invQuery.refetch();
      return;
    }
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      if (sfxCue !== undefined) playGameSfx(sfxCue);
      else playUiCue("button_click");
      if (fxCue !== undefined && fxRef.current !== null) {
        fxRef.current.trigger(fxCue, { intensity: 0.85, durationSec: 1.05 });
      }
      query.refetch();
      invQuery.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  const busyOrLocked = busyCmd || props.locked;
  const data = query.data;
  const ownedTalismanTotalQty = useMemo(
    () => (data?.talismans ?? []).reduce((acc, t) => acc + Math.max(1, Math.round(t.qty || 1)), 0),
    [data?.talismans],
  );
  const sealableArts = data?.sealable_arts ?? [];
  const itemById = useMemo(() => new Map(paginatedInv.items.map((it) => [it.id, it])), [paginatedInv.items]);
  const ownedQualifyingMatLt = useMemo(
    () => sumQualifyingTalismanMaterialsLt(paginatedInv.items, 1, materialRarities),
    [paginatedInv.items, materialRarities],
  );
  const patternScrolls = paginatedInv.items.filter((it) =>
    it.kind.toLowerCase().includes("pattern"),
  );
  const sealableTalismans = useMemo(
    () => filterSealableCombatTalismans(data?.talismans ?? []),
    [data?.talismans],
  );
  const activeSealTalismanId =
    selectedSealTalismanId.length > 0 &&
    sealableTalismans.some((t) => t.item_id === selectedSealTalismanId)
      ? selectedSealTalismanId
      : "";
  const hasSlottedPhuBao = hasActiveSlottedPhuBao(data?.talismans ?? []);
  const isSealingPaused = data?.active_sealing_job_paused === true;
  const activeSealArtId =
    selectedSealArtId.length > 0 && sealableArts.some((a) => a.id === selectedSealArtId)
      ? selectedSealArtId
      : "";
  const activePatternId =
    selectedPatternId.length > 0
      ? selectedPatternId
      : (data?.patterns[0]?.pattern_id ?? "");

  const handlePickSealMaterial = (): void => {
    playUiCue("window_open");
    openOverlay("material_picker", "", {
      mode: "material",
      title: uiText(lang, "Select Sealing Material", "Chọn Nguyên Liệu Phong Ấn", "选择封印材料"),
      onSelect: (id: string) => {
        const maxQty = Math.max(1, Math.floor(itemById.get(id)?.qty ?? 1));
        setSelectedSealMaterialCounts((prev) => {
          const nextQty = Math.min(maxQty, (prev[id] ?? 0) + 1);
          return prev[id] === nextQty ? prev : { ...prev, [id]: nextQty };
        });
      },
    });
  };

  const stickyHeader = (
    <div style={{ display: "flex", flexDirection: "column" }} data-testid="talismans-workbench-header">
      {/* T1 Dark Wood Chip Bar */}
      <div
        style={{
          display: "flex",
          flexWrap: "wrap",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 8,
          padding: "6px 12px",
          backgroundColor: "var(--ttd-lacquer-deep)",
          borderBottom: "2px solid var(--ttd-brass-bright)",
          color: "var(--ttd-gold-text)",
        }}
        data-testid="talismans-t1-chip-bar"
      >
        <div style={{ display: "flex", alignItems: "center", flexWrap: "wrap", gap: 6 }}>
          <span style={TALISMAN_CHIP_STYLE}>
            <img src={TALISMAN_HALL_ICON} alt="" aria-hidden="true" width={15} height={15} decoding="sync" />
            <strong>{uiText(lang, "Talisman & Phù Bảo Workshop", "Chế Phù & Phong Ấn Phù Bảo", "符箓与符宝工坊")}</strong>
          </span>
          {data !== null && (
            <>
              <span style={TALISMAN_CHIP_STYLE}>
                {uiText(lang, "Patterns", "Phù văn", "符图")}:{" "}
                <strong data-testid="talismans-pattern-count">{data.patterns.length}</strong>
              </span>
              <span style={TALISMAN_CHIP_STYLE}>
                {uiText(lang, "Owned", "Đang giữ", "持有")}:{" "}
                <strong data-testid="talismans-owned-count">{ownedTalismanTotalQty}</strong>
              </span>
              <span style={TALISMAN_CHIP_STYLE}>
                {uiText(lang, "Exhaustion", "Hao tổn", "疲惫")}:{" "}
                <strong data-testid="talismans-exhaustion">
                  {data.sealing_exhaustion_seasons} {uiText(lang, "seasons", "quý", "季")}
                </strong>
              </span>
              {data.active_sealing_job !== null && (
                <span style={{ ...TALISMAN_CHIP_STYLE, borderColor: "var(--ttd-brass-bright)" }}>
                  {uiText(lang, "Sealing", "Phong ấn", "封印中")}: <strong>{data.active_sealing_job}</strong>
                </span>
              )}
            </>
          )}
        </div>

        {data !== null && (
          <div style={FILTER_ROW_STYLE}>
            <span style={{ display: "inline-flex" }} {...createTooltipTriggerProps({
              entityKey: "ui:talisman:auto-arm",
              inlineFallback: buildInlineTooltip(
                "ui:talisman:auto-arm",
                uiText(lang, "Blind Auto-Arm", "Tự Kích Hoạt Mù", "盲态自动激发"),
                !hasSlottedPhuBao
                  ? uiText(lang, "Requires a slotted Phù Bảo.", "Cần gắn Phù Bảo vào ô hộ thân trước.", "需要先装备符宝。")
                  : uiText(lang, "Automatically arms your slotted Phù Bảo at combat start without waiting for a manual prompt.", "Tự động kích hoạt Phù Bảo khi vào chiến đấu mà không cần xác nhận thủ công.", "开战时自动激活已装备的符宝，无需手动确认。"),
              ),
            })}>
              <button
                type="button"
                className={`ttd-wood-btn ${hasSlottedPhuBao && data.phu_bao_blind_auto_arm ? "ttd-v1-tab-active" : ""}`}
                disabled={busyOrLocked || !hasSlottedPhuBao}
                data-testid="btn-phu-bao-auto-arm"
                onClick={() => void runAction(() => dispatchWindowCommand({ kind: "talisman_op", op: "set_phu_bao_blind_auto_arm", pattern_id: null, item_id: null, slot_index: null, flag: !data.phu_bao_blind_auto_arm }))}
              >
                {uiText(lang, "Blind Auto-Arm", "Tự Kích Hoạt Mù", "盲态自动激发")}: {data.phu_bao_blind_auto_arm ? "ON" : "OFF"}
              </button>
            </span>
            <span style={{ display: "inline-flex" }} {...createTooltipTriggerProps({
              entityKey: "ui:talisman:safety-latch",
              inlineFallback: buildInlineTooltip(
                "ui:talisman:safety-latch",
                uiText(lang, "Safety Latch", "Khóa An Toàn", "安全锁"),
                !hasSlottedPhuBao
                  ? uiText(lang, "Requires a slotted Phù Bảo.", "Cần gắn Phù Bảo vào ô hộ thân trước.", "需要先装备符宝。")
                  : uiText(lang, "Prevents accidental expenditure of your last Phù Bảo charge during low-stakes duels.", "Ngăn tiêu hao nhầm lần sử dụng Phù Bảo cuối cùng trong các trận giao đấu nhẹ.", "防止在低风险切磋中误耗符宝最后一次威能。"),
              ),
            })}>
              <button
                type="button"
                className={`ttd-wood-btn ${hasSlottedPhuBao && data.phu_bao_safety_latch ? "ttd-v1-tab-active" : ""}`}
                disabled={busyOrLocked || !hasSlottedPhuBao}
                data-testid="btn-phu-bao-safety-latch"
                onClick={() => void runAction(() => dispatchWindowCommand({ kind: "talisman_op", op: "set_phu_bao_safety_latch", pattern_id: null, item_id: null, slot_index: null, flag: !data.phu_bao_safety_latch }))}
              >
                {uiText(lang, "Safety Latch", "Khóa An Toàn", "安全锁")}: {data.phu_bao_safety_latch ? "ON" : "OFF"}
              </button>
            </span>
          </div>
        )}
      </div>

      {/* T2 Dark Wood Tab Strip + Category Chips + Inline Search */}
      <div
        style={{
          display: "flex",
          flexWrap: "wrap",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 8,
          padding: "5px 12px",
          backgroundColor: "var(--ttd-lacquer-bg)",
          borderBottom: "1px solid var(--ttd-brass-dim)",
        }}
        data-testid="talismans-t2-tab-bar"
      >
        <div className="ttd-tab-bar">
          {TALISMAN_TABS.map((t, idx) => (
            <button
              key={t.id}
              type="button"
              className={`ttd-v1-tab ${tab === t.id ? "ttd-v1-tab-active" : ""}`}
              data-testid={t.testId}
              onClick={() => {
                playUiCue("tab_switch");
                setCmdStatus(null);
                setTab(t.id);
              }}
            >
              <img src={t.icon} alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ objectFit: "contain" }} />
              <span>{idx + 1}. {uiText(lang, t.en, t.vi, t.zh)}</span>
            </button>
          ))}
        </div>

        {tab === "draw" && (
          <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 6 }}>
            <div className="ttd-tab-bar" data-testid="talismans-category-chips">
              {TALISMAN_CATEGORY_CHIPS.map((c) => (
                <button
                  key={c.id}
                  type="button"
                  className={`ttd-v1-tab ${categoryFilter === c.id ? "ttd-v1-tab-active" : ""}`}
                  style={{ minHeight: 24, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
                  data-testid={`talismans-cat-${c.id}`}
                  onClick={() => setCategoryFilter(c.id)}
                >
                  {uiText(lang, c.en, c.vi, c.zh)}
                </button>
              ))}
            </div>
            <UncontrolledTextInput
              id="talismans-pattern-search"
              type="search"
              className="ttd-input"
              ariaLabel={uiText(lang, "Search talisman patterns", "Tìm phù đồ", "搜索符图")}
              placeholder={uiText(lang, "Search (Ctrl+F)...", "Tìm phù đồ (Ctrl+F)...", "搜索符图...")}
              debounceMs={80}
              onDebouncedChange={(_raw, folded) => setSearchFolded(folded)}
            />
          </div>
        )}
      </div>
    </div>
  );

  return (
    <FullScreenParchmentShell kind="talismans" columnWidth={1440} stickyHeader={stickyHeader}>
      <div
        ref={fxStageRef}
        style={TALISMAN_SCREEN_STYLE}
        data-testid="window-talismans"
      >
        <div style={TALISMAN_SCROLL_STYLE}>
          {cmdStatus !== null && (
            <div
              style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
              role={cmdStatus.ok ? "status" : "alert"}
              data-testid="talismans-command-status"
            >
              {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
            </div>
          )}

          {paginatedInv.pageError !== null && (
            <div
              style={{ ...ERROR_NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}
              role="alert"
              data-testid="talismans-inv-page-error"
            >
              <span>
                {uiText(
                  lang,
                  `Failed to load remaining pattern scrolls (${paginatedInv.pageError}).`,
                  `Không tải được phần phù đồ còn lại (${paginatedInv.pageError}).`,
                  `加载其余符图失败（${paginatedInv.pageError}）。`,
                )}
              </span>
              <button type="button" className="ttd-wood-btn" onClick={paginatedInv.retryPage}>
                {uiText(lang, "Retry", "Thử lại", "重试")}
              </button>
            </div>
          )}

          {paginatedInv.loadingExtra && (
            <div style={NOTICE_STYLE} data-testid="talismans-inv-loading-extra">
              {uiText(lang, "Loading remaining pattern scrolls...", "Đang tải thêm quyển phù đồ...", "正在加载其余符图...")}
            </div>
          )}

          {query.loading && data === null && (
            <div style={NOTICE_STYLE}>
              {uiText(lang, "Loading Talisman Workshop...", "Đang tải Phù Lục Đài...", "正在加载制符台...")}
            </div>
          )}

          {query.error !== null && (
            <div style={ERROR_NOTICE_STYLE} role="alert">
              {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
            </div>
          )}

          {data !== null && (
            <>
              {tab === "draw" && (
                <TalismanDrawCanvas
                  patterns={data.patterns}
                  ownedTalismans={data.talismans}
                  ownedQualifyingMatLt={ownedQualifyingMatLt}
                  inventoryItems={paginatedInv.items}
                  materialRarityById={materialRarities}
                  playerRealmIndex={data.player_realm_index}
                  selectedPatternId={activePatternId}
                  categoryFilter={categoryFilter}
                  searchFolded={searchFolded}
                  onSelectPattern={setSelectedPatternId}
                  busyCmd={busyOrLocked}
                  lang={lang}
                  onRunAction={runAction}
                />
              )}

              {tab === "arsenal" && (
                <TalismanArsenalTab
                  data={data}
                  patternScrolls={patternScrolls}
                  busyCmd={busyOrLocked}
                  lang={lang}
                  onRunAction={runAction}
                />
              )}

              {(tab === "draw" || tab === "arsenal") && (
                <section style={SECTION_STYLE} data-testid="talisman-seal-bench">
                  <h3 style={SECTION_TITLE_STYLE}>
                    <span>{uiText(lang, "Phù Bảo Sealing Bench", "Đài Phong Ấn Phù Bảo", "符宝封印台")}</span>
                  </h3>
                  <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />
                  <TalismanSealControlBar
                    data={data}
                    lang={lang}
                    busyOrLocked={busyOrLocked}
                    isSealingPaused={isSealingPaused}
                    sealableTalismans={sealableTalismans}
                    activeSealTalismanId={activeSealTalismanId}
                    onSelectSealTalisman={setSelectedSealTalismanId}
                    selectedSealTier={selectedSealTier}
                    onSelectSealTier={setSelectedSealTier}
                    sealableArts={sealableArts}
                    activeSealArtId={activeSealArtId}
                    onSelectSealArt={setSelectedSealArtId}
                    selectedSealMaterials={selectedSealMaterials}
                    onPickSealMaterial={handlePickSealMaterial}
                    onClearSealMaterials={() => setSelectedSealMaterialCounts({})}
                    onRunAction={runAction}
                  />
                </section>
              )}

              {tab === "guards" && (
                <TalismanGuardsTab
                  data={data}
                  patternScrolls={patternScrolls}
                  busyCmd={busyOrLocked}
                  lang={lang}
                  onRunAction={runAction}
                />
              )}
            </>
          )}
        </div>
      </div>
    </FullScreenParchmentShell>
  );
}

export default TalismansScreen;
