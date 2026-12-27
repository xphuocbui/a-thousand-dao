/**
 * Auto-registered `beasts` side panel backed by live `ViewReq::BeastsDetail`.
 *
 * v1-faithful Companions layout:
 * - No duplicate crimson header ribbon (`SH-01`).
 * - Metadata row (`win_beasts.png`, `win_abode.png`, `win_places.png` — honest DTO labels).
 * - 4-column recessed icon summary tiles (`Beast Slots`, `Colony Slots`, `Feed Cores`, `Natal Bond`).
 * - Dark `.ttd-v1-tab` bar using `/assets/icons/ui/win_beasts.png` + right-aligned upkeep/hatch pill.
 * - Pinned 4-button footer (`Character ›`, `Inventory ›`, `Abode ›`, `Codex: Beasts ›`)
 *   via `<WindowHostFooter>`.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { BeastDto, BeastsDetailView, InventoryView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { WindowHostFooter } from "../../shell/WindowHostFooterContext.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  SpiritStoneAmount,
  dispatchWindowCommand,
  formatUserCommandError,
  navigateToWindow,
  resolveBeastIcon,
  uiText,
  useResolvedSection,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
  warmImageUrls,
  type WindowCommandResult,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { usePaginatedInventory } from "../inventory/use_paginated_inventory.js";
import { BeastsTab } from "./BeastsTab.js";
import { BeastsSummaryStrip } from "./BeastsSummaryStrip.js";
import { InsectsTab } from "./InsectsTab.js";
import {
  computeBeastsSummary,
  filterBeastFeedCoreIds,
  filterCompanionAdvanceMaterials,
  filterHatchableItems,
  resolveInsectIcon,
  sumFeedCoreQty,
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
  const [isWide, setIsWide] = useState<boolean>(() =>
    typeof window !== "undefined" ? window.innerWidth > 1500 : true,
  );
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
  const [activeTab, setActiveTab] = useState<BeastsTabId>(
    resolvedSection === "insects" ? "insects" : "beasts",
  );
  useEffect(() => {
    if (resolvedSection === "insects" || resolvedSection === "beasts") {
      setActiveTab(resolvedSection);
    }
  }, [resolvedSection]);
  const [selectedFeedItem, setSelectedFeedItem] = useState<string>("");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  const busyRef = useRef(false);

  const query = useWindowQuery<BeastsDetailView & { readonly kind: "beasts_detail" }>(
    "beasts_detail",
    { kind: "beasts_detail" },
  );
  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "beasts_inventory_eggs",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 500 },
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<boolean> => {
    if (busyRef.current) return false;
    busyRef.current = true;
    setBusyCmd(true);
    setCmdStatus(null);
    try {
      const res = await fn();
      setCmdStatus(res);
      playUiCue(res.ok ? "button_click" : "refusal");
      if (res.ok) {
        query.refetch();
        invQuery.refetch();
      }
      return res.ok;
    } finally {
      busyRef.current = false;
      setBusyCmd(false);
    }
  };

  const data = query.data;
  useEffect(() => {
    void warmImageUrls([
      "/assets/icons/ui/win_beasts.png",
      "/assets/icons/ui/win_abode.png",
      "/assets/icons/ui/win_places.png",
      "/assets/icons/items/material_yeu_dan.png",
      "/assets/icons/ui/badge_star_dao.png",
      "/assets/icons/insects/thiet_khai.png",
      "/assets/icons/hud/res_linh_thach.png",
      ...(data?.beasts ?? []).map((b) => resolveBeastIcon(b.species || b.name)),
      ...(data?.colonies ?? []).map((c) => resolveInsectIcon(c.species)),
    ]);
  }, [data?.beasts.length, data?.colonies.length]);
  const paginatedInv = usePaginatedInventory({
    firstPageItems: invQuery.data?.items,
    total: invQuery.data?.total ?? 0,
    pageSize: 500,
    category: null,
    revision,
  });
  const allInvItems = paginatedInv.items;
  const itemNamesById = useMemo(() => {
    const map = new Map<string, string>();
    for (const it of allInvItems) map.set(it.id, it.name);
    return map;
  }, [allInvItems]);
  const itemKindById = useMemo(() => {
    const map = new Map<string, string>();
    for (const it of allInvItems) map.set(it.id, it.kind.toLowerCase());
    return map;
  }, [allInvItems]);
  const eggItems = useMemo(() => filterHatchableItems(allInvItems, "egg"), [allInvItems]);
  const broodItems = useMemo(() => filterHatchableItems(allInvItems, "brood"), [allInvItems]);
  const advanceMaterials = useMemo(() => filterCompanionAdvanceMaterials(allInvItems), [allInvItems]);
  const feedIds = useMemo(
    () => filterBeastFeedCoreIds(data?.feed_item_ids ?? [], itemKindById, allInvItems),
    [allInvItems, data?.feed_item_ids, itemKindById],
  );
  const feedCoreTotalQty = useMemo(
    () => sumFeedCoreQty(feedIds, allInvItems),
    [allInvItems, feedIds],
  );
  const activeFeed =
    selectedFeedItem.length > 0 && feedIds.includes(selectedFeedItem)
      ? selectedFeedItem
      : (feedIds[0] ?? "");
  const busyOrLocked = busyCmd || props.locked;

  const summary = useMemo(
    () =>
      computeBeastsSummary(
        data?.beasts ?? [],
        data?.colonies ?? [],
        feedCoreTotalQty,
        eggItems.length,
        broodItems.length,
      ),
    [broodItems.length, data?.beasts, data?.colonies, eggItems.length, feedCoreTotalQty],
  );

  const optionalMeta = (data ?? {}) as Partial<{
    readonly pen_level: number;
    readonly beast_cap: number;
    readonly colony_cap: number;
    readonly seasonal_upkeep_lt: number;
  }>;
  const hasConfirmedPen = typeof optionalMeta.pen_level === "number" && optionalMeta.pen_level > 0;
  const upkeepAmount =
    typeof optionalMeta.seasonal_upkeep_lt === "number"
      ? optionalMeta.seasonal_upkeep_lt
      : summary.beastCount === 0 && summary.colonyCount === 0
        ? 0
        : null;

  const hatchReadyCount = summary.eggCount + summary.broodCount;

  return (
    <div
      style={{ display: "flex", flexDirection: "column", flex: 1, minHeight: 0, gap: 8 }}
      data-testid="window-beasts"
    >
      {/* Metadata row directly on parchment (no duplicate crimson ribbon) */}
      <div
        style={{
          display: "flex",
          alignItems: "center",
          flexWrap: "wrap",
          gap: 12,
          fontSize: "var(--ttd-text-compact)",
          color: "var(--ttd-ink-dark)",
          flexShrink: 0,
        }}
      >
        <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
          <img src="/assets/icons/ui/win_beasts.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          {uiText(lang, "Beast Taming", "Ngự Thú", "御兽")}
        </span>
        <button
          type="button"
          onClick={() => {
            playUiCue("button_click");
            navigateToWindow("abode");
          }}
          {...createTooltipTriggerProps<HTMLButtonElement>({
            entityKey: "ui:beasts:pen_link",
            inlineFallback: buildInlineTooltip(
              "ui:beasts:pen_link",
              uiText(lang, "Beast Pen", "Chuồng thú", "兽栏"),
              hasConfirmedPen
                ? uiText(lang, `Abode Beast Pen Lv.${optionalMeta.pen_level}.`, `Chuồng thú Động Phủ cấp ${optionalMeta.pen_level}.`, `洞府兽栏 ${optionalMeta.pen_level} 级。`)
                : uiText(lang, "Open your Cave Abode to inspect or build a Beast Pen.", "Mở Động Phủ để kiểm tra hoặc xây Chuồng thú.", "打开洞府查看或建造兽栏。"),
            ),
          })}
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 5,
            padding: 0,
            border: "none",
            background: "transparent",
            color: "var(--ttd-ink-link)",
            textDecoration: "underline",
            fontFamily: "var(--ttd-font-body)",
            fontSize: "var(--ttd-text-compact)",
            cursor: "pointer",
          }}
        >
          <img src="/assets/icons/ui/win_abode.png" alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ objectFit: "contain" }} />
          {hasConfirmedPen
            ? uiText(lang, `Beast Pen: Abode Lv.${optionalMeta.pen_level}`, `Chuồng thú: Động Phủ C${optionalMeta.pen_level}`, `兽栏：洞府 ${optionalMeta.pen_level}级`)
            : uiText(lang, "Beast Pen: Check Abode ›", "Chuồng thú: Xem Động Phủ ›", "兽栏：查看洞府 ›")}
        </button>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 5, color: "var(--ttd-ink-muted)" }}>
          <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          {uiText(lang, "Companions & Swarms", "Đồng hành & Trùng bầy", "灵兽与虫群")}
        </span>
      </div>

      {cmdStatus !== null && (
        <div
          style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={cmdStatus.ok ? "status" : "alert"}
          data-testid="beasts-command-status"
        >
          {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
        </div>
      )}

      {paginatedInv.pageError !== null && (
        <div
          style={{ ...ERROR_NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}
          role="alert"
          data-testid="beasts-inv-page-error"
        >
          <span>
            {uiText(
              lang,
              `Failed to load remaining satchel items (${paginatedInv.pageError}).`,
              `Không tải được phần vật phẩm hành trang còn lại (${paginatedInv.pageError}).`,
              `加载其余行囊物品失败（${paginatedInv.pageError}）。`,
            )}
          </span>
          <button type="button" className="ttd-btn ttd-btn-compact" onClick={paginatedInv.retryPage}>
            {uiText(lang, "Retry", "Thử lại", "重试")}
          </button>
        </div>
      )}

      {paginatedInv.loadingExtra && (
        <div style={NOTICE_STYLE} data-testid="beasts-inv-loading-extra">
          {uiText(lang, "Loading remaining satchel items...", "Đang tải thêm vật phẩm hành trang...", "正在加载其余行囊物品...")}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Loading Spirit Beasts & Colonies...", "Đang tải Linh Thú & Trùng Bầy...", "正在加载灵兽与虫群...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
        </div>
      )}

      {data !== null && (
        <>
          <BeastsSummaryStrip
            summary={summary}
            feedEntryCount={feedIds.length}
            lang={lang}
            {...(typeof optionalMeta.beast_cap === "number" ? { beastCap: optionalMeta.beast_cap } : {})}
            {...(typeof optionalMeta.colony_cap === "number" ? { colonyCap: optionalMeta.colony_cap } : {})}
          />

          {/* Dark carved tab bar with win_beasts.png + right-aligned upkeep/hatch readout */}
          <div
            style={{
              display: "flex",
              alignItems: "center",
              justifyContent: "space-between",
              gap: 8,
              flexWrap: "wrap",
              flexShrink: 0,
            }}
          >
            <div className="ttd-tab-bar" role="tablist">
              <button
                type="button"
                role="tab"
                aria-selected={activeTab === "beasts"}
                className={activeTab === "beasts" ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"}
                data-testid="beasts-tab-beasts"
                onClick={() => {
                  setActiveTab("beasts");
                  playUiCue("tab_switch");
                }}
              >
                <img src="/assets/icons/ui/win_beasts.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
                {uiText(lang, "Spirit Beasts", "Linh Thú", "灵兽")} ({data.beasts.length})
              </button>
              <button
                type="button"
                role="tab"
                aria-selected={activeTab === "insects"}
                className={activeTab === "insects" ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"}
                data-testid="beasts-tab-insects"
                onClick={() => {
                  setActiveTab("insects");
                  playUiCue("tab_switch");
                }}
              >
                <img src="/assets/icons/insects/thiet_khai.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
                {uiText(lang, "Spirit Insects", "Linh Trùng", "灵虫")} ({data.colonies.length})
              </button>
            </div>

            <span
              tabIndex={0}
              {...createTooltipTriggerProps({
                entityKey: "ui:beasts:upkeep",
                inlineFallback: buildInlineTooltip(
                  "ui:beasts:upkeep",
                  hatchReadyCount > 0
                    ? uiText(lang, "Ready to Hatch", "Sẵn sàng ấp", "待孵化")
                    : uiText(lang, "Seasonal Upkeep", "Chi phí theo mùa", "季节供养"),
                  hatchReadyCount > 0
                    ? uiText(lang, "Unhatched eggs or broods are ready in your satchel.", "Trứng linh thú hoặc ổ trùng đã sẵn sàng ấp.", "行囊中有待孵化的灵兽蛋或虫卵。")
                    : upkeepAmount !== null
                      ? uiText(lang, `Estimated seasonal upkeep: ${upkeepAmount} Spirit Stones.`, `Chi phí ước tính mỗi mùa: ${upkeepAmount} Linh Thạch.`, `预计每季供养：${upkeepAmount} 灵石。`)
                      : uiText(lang, "Feed cores and spirit stones maintain active companions each season.", "Dùng yêu đan và linh thạch để nuôi dưỡng đồng hành mỗi mùa.", "每季需以妖丹或灵石供养灵兽与虫群。"),
                ),
              })}
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 5,
                fontSize: "var(--ttd-text-compact)",
                color: "var(--ttd-ink-dark)",
              }}
            >
              {hatchReadyCount > 0 ? (
                <>
                  <img src="/assets/icons/hud/res_linh_thach.png" alt="" aria-hidden="true" width={15} height={15} decoding="sync" style={{ objectFit: "contain" }} />
                  {uiText(
                    lang,
                    `${hatchReadyCount} eggs/broods ready`,
                    `${hatchReadyCount} trứng/ổ sẵn sàng`,
                    `${hatchReadyCount} 枚蛋/卵待孵`,
                  )}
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
              beasts={data.beasts}
              eggItems={eggItems}
              feedItemIds={feedIds}
              advanceMaterials={advanceMaterials}
              itemNamesById={itemNamesById}
              selectedFeed={activeFeed}
              isWide={isWide}
              lang={lang}
              busy={busyOrLocked}
              onSelectFeed={setSelectedFeedItem}
              onBeastOp={(op, entityId, targetId = null, valueBool = null, materialIds = []) =>
                runAction(() =>
                  dispatchWindowCommand({
                    kind: "beast_colony_op",
                    op,
                    entity_id: entityId,
                    target_id: targetId,
                    value_i32: null,
                    value_bool: valueBool,
                    material_ids: [...materialIds],
                  }),
                )
              }
              onToggleActive={(beast: BeastDto) =>
                void runAction(() =>
                  dispatchWindowCommand({
                    kind: "beast_colony_op",
                    op: "toggle_beast_active",
                    entity_id: beast.entity_id,
                    target_id: null,
                    value_i32: null,
                    value_bool: !beast.active_in_combat,
                    material_ids: [],
                  }),
                )
              }
            />
          ) : (
            <InsectsTab
              colonies={data.colonies}
              broodItems={broodItems}
              advanceMaterials={advanceMaterials}
              isWide={isWide}
              lang={lang}
              busy={busyOrLocked}
              onColonyOp={(op, colonyId, targetId = null, valueI32 = null, valueBool = null, materialIds = []) =>
                runAction(() =>
                  dispatchWindowCommand({
                    kind: "beast_colony_op",
                    op,
                    entity_id: colonyId,
                    target_id: targetId,
                    value_i32: valueI32,
                    value_bool: valueBool,
                    material_ids: [...materialIds],
                  }),
                )
              }
            />
          )}
        </>
      )}

      <WindowHostFooter>
        <button
          type="button"
          className="ttd-v1-footer-btn"
          data-testid="btn-beasts-footer-character"
          onClick={() => {
            playUiCue("button_click");
            navigateToWindow("character");
          }}
        >
          <img src="/assets/icons/ui/win_character.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
          {uiText(lang, "Character ›", "Nhân Vật ›", "人物 ›")}
        </button>
        <button
          type="button"
          className="ttd-v1-footer-btn"
          data-testid="btn-beasts-footer-inventory"
          onClick={() => {
            playUiCue("button_click");
            navigateToWindow("inventory");
          }}
        >
          <img src="/assets/icons/ui/win_inventory.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
          {uiText(lang, "Inventory ›", "Hành Trang ›", "行囊 ›")}
        </button>
        <button
          type="button"
          className="ttd-v1-footer-btn"
          data-testid="btn-beasts-footer-abode"
          onClick={() => {
            playUiCue("button_click");
            navigateToWindow("abode");
          }}
        >
          <img src="/assets/icons/ui/win_abode.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
          {uiText(lang, "Abode ›", "Động Phủ ›", "洞府 ›")}
        </button>
        <button
          type="button"
          className="ttd-v1-footer-btn"
          data-testid="btn-beasts-footer-codex"
          onClick={() => {
            playUiCue("button_click");
            navigateToWindow("codex", "", "beasts");
          }}
        >
          <img src="/assets/icons/ui/win_codex.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
          {uiText(lang, "Codex: Beasts ›", "Điển Tịch: Linh Thú ›", "图鉴：灵兽 ›")}
        </button>
      </WindowHostFooter>
    </div>
  );
}

export default BeastsPanel;
