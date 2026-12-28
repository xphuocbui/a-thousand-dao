/**
 * Auto-registered `beasts` side panel backed by live `ViewReq::BeastsDetail`.
 * Restores v1 header parity (`Ngự Thú` mastery, real `Beast Pen` states, `Mount`
 * speed/upkeep breakdown, mode constraint banners), `Swarm Load` / `Vitality` KPIs,
 * and Outliner pinning persisted via `frontend_state` / `update_frontend`.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { BeastsDetailView, FrontendBlock, InventoryView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import { toggleFrontendPin } from "../../shell/app_shell_helpers.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { WindowHostFooter } from "../../shell/WindowHostFooterContext.js";
import {
  ERROR_NOTICE_STYLE, NOTICE_STYLE, SpiritStoneAmount, dispatchWindowCommand,
  formatUserCommandError, navigateToWindow, resolveBeastIcon, uiText,
  useResolvedSection, useWindowLocale, useWindowQuery, useWindowRuntimeEpoch,
  warmImageUrls, type WindowCommandResult,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { usePaginatedInventory } from "../inventory/use_paginated_inventory.js";
import { BeastsTab } from "./BeastsTab.js";
import { BeastsSummaryStrip } from "./BeastsSummaryStrip.js";
import { InsectsTab } from "./InsectsTab.js";
import {
  computeBeastsSummary, computeSwarmBudgetSummary, filterBeastFeedCoreIds,
  filterCompanionAdvanceMaterials, filterHatchableItems, resolveInsectIcon,
  sumFeedCoreQty, type BeastsViewExtras, type ExtendedBeastDto, type ExtendedColonyDto,
} from "./beasts_logic.js";

export { filterBeastFeedCoreIds, filterHatchableItems };

export const route: WindowRouteMeta = {
  kind: "beasts",
  surface: "panel",
  hotkey: "b",
  titleKey: "ui.beasts.title",
};

type BeastsTabId = "beasts" | "insects";

function useIsWideLayout(): boolean {
  const [isWide, setIsWide] = useState<boolean>(() => typeof window !== "undefined" ? window.innerWidth > 1500 : true);
  useEffect(() => {
    const onResize = (): void => setIsWide(window.innerWidth > 1500);
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);
  return isWide;
}

function BeastsPanel(props: WindowRouteProps) {
  const lang = useWindowLocale();
  const isWide = useIsWideLayout();
  const { revision } = useWindowRuntimeEpoch();
  const resolvedSection = useResolvedSection("beasts", props.section);
  const [activeTab, setActiveTab] = useState<BeastsTabId>(resolvedSection === "insects" ? "insects" : "beasts");
  useEffect(() => { if (resolvedSection === "insects" || resolvedSection === "beasts") setActiveTab(resolvedSection); }, [resolvedSection]);
  const [selectedFeedItem, setSelectedFeedItem] = useState<string>("");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  const busyRef = useRef(false);

  const query = useWindowQuery<BeastsDetailView & { readonly kind: "beasts_detail" }>("beasts_detail", { kind: "beasts_detail" });
  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>("beasts_inventory_eggs", { kind: "inventory", filter: null, category: null, offset: 0, limit: 500 });
  const frontendQuery = useWindowQuery<{ readonly kind: "frontend_state"; readonly frontend: FrontendBlock }>("beasts_frontend_pins", { kind: "frontend_state" });

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<boolean> => {
    if (busyRef.current) return false;
    busyRef.current = true;
    setBusyCmd(true);
    setCmdStatus(null);
    try {
      const res = await fn();
      setCmdStatus(res);
      playUiCue(res.ok ? "button_click" : "refusal");
      if (res.ok) { query.refetch(); invQuery.refetch(); frontendQuery.refetch(); }
      return res.ok;
    } finally {
      busyRef.current = false;
      setBusyCmd(false);
    }
  };

  const handleTogglePin = (entityId: string): void => {
    const current = frontendQuery.data?.frontend ?? null;
    if (current === null) return;
    const toggled = toggleFrontendPin(current, entityId);
    if (toggled.capped) {
      setCmdStatus({ ok: false, message: uiText(lang, "Outliner pin limit reached (12 max).", "Đã đạt giới hạn ghim (tối đa 12).", "关注栏已达上限（最多 12 个）。"), errorCode: "pin_cap" });
      playUiCue("refusal");
      return;
    }
    void runAction(() => dispatchWindowCommand({ kind: "update_frontend", frontend: toggled.next }));
  };

  const data = query.data;
  const pinnedIds = useMemo(() => new Set(frontendQuery.data?.frontend.outliner_pins ?? []), [frontendQuery.data?.frontend.outliner_pins]);

  useEffect(() => {
    void warmImageUrls([
      "/assets/icons/ui/win_beasts.png", "/assets/icons/ui/win_abode.png", "/assets/icons/ui/win_places.png",
      "/assets/icons/items/material_yeu_dan.png", "/assets/icons/ui/badge_star_dao.png",
      "/assets/icons/insects/thiet_khai.png", "/assets/icons/hud/res_linh_thach.png",
      ...(data?.beasts ?? []).map((b) => resolveBeastIcon(b.species || b.name)),
      ...(data?.colonies ?? []).map((c) => resolveInsectIcon(c.species)),
    ]);
  }, [data?.beasts.length, data?.colonies.length]);

  const paginatedInv = usePaginatedInventory({ firstPageItems: invQuery.data?.items, total: invQuery.data?.total ?? 0, pageSize: 500, category: null, revision });
  const allInvItems = paginatedInv.items;
  const itemNamesById = useMemo(() => new Map(allInvItems.map((it) => [it.id, it.name])), [allInvItems]);
  const itemKindById = useMemo(() => new Map(allInvItems.map((it) => [it.id, it.kind.toLowerCase()])), [allInvItems]);
  const eggItems = useMemo(() => filterHatchableItems(allInvItems, "egg"), [allInvItems]);
  const broodItems = useMemo(() => filterHatchableItems(allInvItems, "brood"), [allInvItems]);
  const advanceMaterials = useMemo(() => filterCompanionAdvanceMaterials(allInvItems), [allInvItems]);
  const feedIds = useMemo(() => filterBeastFeedCoreIds(data?.feed_item_ids ?? [], itemKindById, allInvItems), [allInvItems, data?.feed_item_ids, itemKindById]);
  const feedCoreTotalQty = useMemo(() => sumFeedCoreQty(feedIds, allInvItems), [allInvItems, feedIds]);
  const activeFeed = selectedFeedItem.length > 0 && feedIds.includes(selectedFeedItem) ? selectedFeedItem : (feedIds[0] ?? "");
  const busyOrLocked = busyCmd || props.locked;

  const beasts = (data?.beasts ?? []) as readonly ExtendedBeastDto[];
  const colonies = (data?.colonies ?? []) as readonly ExtendedColonyDto[];
  const extras = (data ?? {}) as BeastsViewExtras;
  const summary = useMemo(() => computeBeastsSummary(beasts, colonies, feedCoreTotalQty, eggItems.length, broodItems.length), [beasts, broodItems.length, colonies, eggItems.length, feedCoreTotalQty]);
  const swarmBudget = useMemo(() => computeSwarmBudgetSummary(colonies, extras), [colonies, extras]);

  const penState = extras.pen_state ?? (typeof extras.pen_level === "number" && extras.pen_level > 0 ? "home" : "none");
  const penLevel = extras.pen_level ?? 0;
  const penLabel =
    penState === "fading" ? uiText(lang, "Beast Pen: Fading! (Renew)", "Chuồng thú: Sắp tàn! (Gia hạn)", "兽栏：将衰！（续费）")
      : penState === "home" ? uiText(lang, `Beast Pen: Home Lv.${penLevel}`, `Chuồng thú: Tại phủ C${penLevel}`, `兽栏：洞府 ${penLevel}级`)
        : penState === "away_active" ? uiText(lang, `Beast Pen: Away Lv.${penLevel}`, `Chuồng thú: Từ xa C${penLevel}`, `兽栏：远端 ${penLevel}级`)
          : penState === "dormant" ? uiText(lang, `Beast Pen: Dormant Lv.${penLevel}`, `Chuồng thú: Ngủ đông C${penLevel}`, `兽栏：休眠 ${penLevel}级`)
            : uiText(lang, "Beast Pen: None ›", "Chuồng thú: Chưa có ›", "兽栏：无 ›");

  const mountPct = extras.mount_bonus_pct ?? 0;
  const upkeepAmount = typeof extras.seasonal_upkeep_lt === "number" ? extras.seasonal_upkeep_lt : (summary.beastCount === 0 && summary.colonyCount === 0 ? 0 : null);
  const hatchReadyCount = summary.eggCount + summary.broodCount;

  const modeBanner = extras.mode_banner ?? (props.locked ? "look_only" : null);
  const modeBannerText =
    modeBanner === "succession" ? uiText(lang, "Companions held for succession (read-only).", "Đồng hành tạm giữ cho kế thừa (chỉ xem).", "灵兽暂留传承（只读）。")
      : modeBanner === "ended" ? uiText(lang, "Life ended (read-only).", "Cuộc đời đã kết thúc (chỉ xem).", "此生已尽（只读）。")
        : modeBanner === "focus_low" ? uiText(lang, "Season focus < 50% — 1-season actions disabled.", "Tinh lực mùa < 50% — khóa hành động 1 mùa.", "本季精力 < 50%——禁用耗时 1 季操作。")
          : modeBanner === "look_only" ? uiText(lang, "Locked while an event waits (look-only).", "Khóa tạm khi có sự kiện đang chờ (chỉ xem).", "有待处理事件（只读）。") : null;

  return (
    <div style={{ display: "flex", flexDirection: "column", flex: 1, minHeight: 0, gap: 8 }} data-testid="window-beasts">
      <div style={{ display: "flex", alignItems: "center", flexWrap: "wrap", gap: 12, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", flexShrink: 0 }}>
        <span
          tabIndex={0} data-testid="beasts-mastery-summary" style={{ display: "inline-flex", alignItems: "center", gap: 5 }}
          {...createTooltipTriggerProps({
            entityKey: "ui:beasts:mastery",
            inlineFallback: buildInlineTooltip("ui:beasts:mastery", uiText(lang, "Beast Taming Mastery (Ngự Thú)", "Tinh Thông Ngự Thú", "御兽技艺"), uiText(lang, "Raises taming odds, beast growth, and colony slots.", "Tăng tỷ lệ thu phục, tốc độ trưởng thành và ô trùng bầy.", "提升驯服成功率、灵兽成长与虫群栏位。")),
          })}
        >
          <img src="/assets/icons/ui/win_beasts.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          {uiText(lang, `Ngự Thú Lv.${extras.mastery_level ?? 0} (${Math.round(extras.mastery_xp ?? 0)}/${Math.round(extras.mastery_xp_req ?? 100)})`, `Ngự Thú C${extras.mastery_level ?? 0} (${Math.round(extras.mastery_xp ?? 0)}/${Math.round(extras.mastery_xp_req ?? 100)})`, `御兽 ${extras.mastery_level ?? 0}级 (${Math.round(extras.mastery_xp ?? 0)}/${Math.round(extras.mastery_xp_req ?? 100)})`)}
        </span>

        <button
          type="button" data-testid="beasts-pen-status" onClick={() => { playUiCue("button_click"); navigateToWindow("abode"); }}
          {...createTooltipTriggerProps<HTMLButtonElement>({
            entityKey: "ui:beasts:pen_link",
            inlineFallback: buildInlineTooltip("ui:beasts:pen_link", uiText(lang, "Beast Pen", "Chuồng thú", "兽栏"), penState === "fading" ? uiText(lang, "Renew Beast Pen upkeep in your Abode before losing its slot bonus!", "Gia hạn Chuồng thú trong Động Phủ trước khi mất ô cộng thêm!", "请及时续费洞府兽栏以免失去栏位加成！") : uiText(lang, "Active Beast Pen grants +1 colony slot.", "Chuồng thú hoạt động cấp +1 ô trùng bầy.", "激活的兽栏提供 +1 虫群栏位。")),
          })}
          style={{ display: "inline-flex", alignItems: "center", gap: 5, padding: 0, border: "none", background: "transparent", color: penState === "fading" ? "var(--ttd-cinnabar)" : "var(--ttd-ink-link)", fontWeight: penState === "fading" ? 700 : 400, textDecoration: "underline", fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-compact)", cursor: "pointer" }}
        >
          <img src="/assets/icons/ui/win_abode.png" alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ objectFit: "contain" }} />
          {penLabel}
        </button>

        <span
          tabIndex={0} data-testid="beasts-mount-summary" style={{ display: "inline-flex", alignItems: "center", gap: 5, color: "var(--ttd-ink-muted)" }}
          {...createTooltipTriggerProps({
            entityKey: "ui:beasts:mount",
            inlineFallback: buildInlineTooltip("ui:beasts:mount", uiText(lang, "Mount Travel Bonus", "Tốc Độ Tọa Kỵ", "坐骑速度加成"), extras.mount_fallback_name ? uiText(lang, `Active: +${mountPct}% (${extras.mount_active_name ?? "None"}). Fallback: ${extras.mount_fallback_name} (+${extras.mount_fallback_pct ?? 0}%).`, `Chính: +${mountPct}% (${extras.mount_active_name ?? "Không"}). Dự phòng: ${extras.mount_fallback_name} (+${extras.mount_fallback_pct ?? 0}%).`, `当前：+${mountPct}%（${extras.mount_active_name ?? "无"}）。备选：${extras.mount_fallback_name}（+${extras.mount_fallback_pct ?? 0}%）。`) : uiText(lang, "Best active, loyal, uninjured spirit beast grants travel speed bonus.", "Linh thú xuất chiến trung thành, không bị thương sẽ tăng tốc di chuyển.", "最强的出战健康灵兽提供赶路速度加成。")),
          })}
        >
          <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          {mountPct > 0 ? uiText(lang, `Mount: +${mountPct}% (${extras.mount_active_name ?? ""})`, `Tọa kỵ: +${mountPct}% (${extras.mount_active_name ?? ""})`, `坐骑：+${mountPct}%（${extras.mount_active_name ?? ""}）`) : uiText(lang, "Mount: None (0%)", "Tọa kỵ: Không (0%)", "坐骑：无 (0%)")}
        </span>
      </div>

      {modeBannerText !== null && <div style={ERROR_NOTICE_STYLE} role="status" data-testid="beasts-mode-banner">{modeBannerText}</div>}
      {cmdStatus !== null && <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="beasts-command-status">{cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}</div>}
      {paginatedInv.pageError !== null && (
        <div style={{ ...ERROR_NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }} role="alert" data-testid="beasts-inv-page-error">
          <span>{uiText(lang, `Failed to load remaining satchel items (${paginatedInv.pageError}).`, `Không tải được phần vật phẩm còn lại (${paginatedInv.pageError}).`, `加载其余行囊物品失败（${paginatedInv.pageError}）。`)}</span>
          <button type="button" className="ttd-btn ttd-btn-compact" onClick={paginatedInv.retryPage}>{uiText(lang, "Retry", "Thử lại", "重试")}</button>
        </div>
      )}
      {query.loading && data === null && <div style={NOTICE_STYLE}>{uiText(lang, "Loading Spirit Beasts & Colonies...", "Đang tải Linh Thú & Trùng Bầy...", "正在加载灵兽与虫群...")}</div>}
      {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}</div>}

      {data !== null && (
        <>
          <BeastsSummaryStrip
            summary={summary} feedEntryCount={feedIds.length} lang={lang}
            swarmLoad={swarmBudget.load} swarmBudget={swarmBudget.budget} swarmOverloaded={swarmBudget.overloaded}
            {...(typeof extras.beast_cap === "number" ? { beastCap: extras.beast_cap } : {})}
            {...(typeof extras.colony_cap === "number" ? { colonyCap: extras.colony_cap } : {})}
          />

          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap", flexShrink: 0 }}>
            <div className="ttd-tab-bar" role="tablist">
              <button type="button" role="tab" aria-selected={activeTab === "beasts"} className={activeTab === "beasts" ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"} data-testid="beasts-tab-beasts" onClick={() => { setActiveTab("beasts"); playUiCue("tab_switch"); }}>
                <img src="/assets/icons/ui/win_beasts.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
                {uiText(lang, "Spirit Beasts", "Linh Thú", "灵兽")} ({beasts.length})
              </button>
              <button type="button" role="tab" aria-selected={activeTab === "insects"} className={activeTab === "insects" ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"} data-testid="beasts-tab-insects" onClick={() => { setActiveTab("insects"); playUiCue("tab_switch"); }}>
                <img src="/assets/icons/insects/thiet_khai.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
                {uiText(lang, "Spirit Insects", "Linh Trùng", "灵虫")} ({colonies.length})
              </button>
            </div>

            <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
              {hatchReadyCount > 0 ? (
                <>
                  <img src="/assets/icons/hud/res_linh_thach.png" alt="" aria-hidden="true" width={15} height={15} decoding="sync" style={{ objectFit: "contain" }} />
                  {uiText(lang, `${hatchReadyCount} eggs/broods ready`, `${hatchReadyCount} trứng/ổ sẵn sàng`, `${hatchReadyCount} 枚蛋/卵待孵`)}
                </>
              ) : upkeepAmount !== null ? (
                <SpiritStoneAmount amount={upkeepAmount} size={15} mode="icon" suffix={uiText(lang, "/season", "/mùa", "/季")} />
              ) : (
                <>
                  <img src="/assets/icons/hud/res_linh_thach.png" alt="" aria-hidden="true" width={15} height={15} decoding="sync" style={{ objectFit: "contain" }} />
                  {uiText(lang, "Upkeep: Varies", "Chi phí: Tùy bầy", "供养：随群计")}
                </>
              )}
            </span>
          </div>

          {activeTab === "beasts" ? (
            <BeastsTab
              beasts={beasts} eggItems={eggItems} feedItemIds={feedIds} advanceMaterials={advanceMaterials}
              itemNamesById={itemNamesById} selectedFeed={activeFeed} pinnedIds={pinnedIds}
              {...(extras.share_mults ? { shareMults: extras.share_mults } : {})}
              {...(typeof extras.share_floor === "number" ? { shareFloor: extras.share_floor } : {})}
              isWide={isWide} lang={lang} busy={busyOrLocked} onSelectFeed={setSelectedFeedItem}
              onTogglePin={handleTogglePin}
              onBeastOp={(op, entityId, targetId = null, valueBool = null, materialIds = []) =>
                runAction(() => dispatchWindowCommand({ kind: "beast_colony_op", op, entity_id: entityId, target_id: targetId, value_i32: null, value_bool: valueBool, material_ids: [...materialIds] }))
              }
              onToggleActive={(beast) => void runAction(() => dispatchWindowCommand({ kind: "beast_colony_op", op: "toggle_beast_active", entity_id: beast.entity_id, target_id: null, value_i32: null, value_bool: !beast.active_in_combat, material_ids: [] }))}
            />
          ) : (
            <InsectsTab
              colonies={colonies} broodItems={broodItems} advanceMaterials={advanceMaterials}
              viewExtras={extras} pinnedIds={pinnedIds} isWide={isWide} lang={lang} busy={busyOrLocked}
              onTogglePin={handleTogglePin}
              onColonyOp={(op, colonyId, targetId = null, valueI32 = null, valueBool = null, materialIds = []) =>
                runAction(() => dispatchWindowCommand({ kind: "beast_colony_op", op, entity_id: colonyId, target_id: targetId, value_i32: valueI32, value_bool: valueBool, material_ids: [...materialIds] }))
              }
            />
          )}
        </>
      )}

      <WindowHostFooter>
        <button type="button" className="ttd-v1-footer-btn" data-testid="btn-beasts-footer-character" onClick={() => { playUiCue("button_click"); navigateToWindow("character"); }}>
          <img src="/assets/icons/ui/win_character.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />{uiText(lang, "Character ›", "Nhân Vật ›", "人物 ›")}
        </button>
        <button type="button" className="ttd-v1-footer-btn" data-testid="btn-beasts-footer-inventory" onClick={() => { playUiCue("button_click"); navigateToWindow("inventory"); }}>
          <img src="/assets/icons/ui/win_inventory.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />{uiText(lang, "Inventory ›", "Hành Trang ›", "行囊 ›")}
        </button>
        <button type="button" className="ttd-v1-footer-btn" data-testid="btn-beasts-footer-abode" onClick={() => { playUiCue("button_click"); navigateToWindow("abode"); }}>
          <img src="/assets/icons/ui/win_abode.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />{uiText(lang, "Abode ›", "Động Phủ ›", "洞府 ›")}
        </button>
        <button type="button" className="ttd-v1-footer-btn" data-testid="btn-beasts-footer-codex" onClick={() => { playUiCue("button_click"); navigateToWindow("codex", "", "beasts"); }}>
          <img src="/assets/icons/ui/win_codex.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />{uiText(lang, "Codex: Beasts ›", "Điển Tịch: Linh Thú ›", "图鉴：灵兽 ›")}
        </button>
      </WindowHostFooter>
    </div>
  );
}

export default BeastsPanel;
