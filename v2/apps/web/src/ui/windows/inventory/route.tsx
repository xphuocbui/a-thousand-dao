/**
 * Auto-registered `inventory` panel backed by live `ViewReq::Inventory`.
 *
 * v1-faithful 2-column warm-parchment layout (`minmax(0, 1fr) 370px`):
 * - No duplicate crimson header ribbon (`SH-01`) and no 4 unrequested KPI boxes (`INV-06`).
 * - Sticky metadata line + `Search items... (Ctrl+F)` + dark wood Sort dropdown +
 *   present-only dark `.ttd-v1-tab` category chips (`INV-07`, `INV-08`).
 * - Left `.ttd-v1-ground`: grouped dark-rosewood tile grids (`InventoryKindGrid`).
 * - Right `.ttd-v1-ground`: auto-selected BG3 hero `Selected` pane above compact
 *   2-col `Equipped` socket strip.
 * - Pinned carved `Character ›` footer via `<WindowHostFooter>`.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { CharacterView, InventoryView, ItemCardDto, PlaceDetailView, TalismanDetailView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { WindowHostFooter } from "../../shell/WindowHostFooterContext.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  dispatchWindowCommand,
  formatLt,
  formatUserCommandError,
  navigateToWindow,
  uiText,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
  warmImageUrls,
  type WindowCommandResult,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  INVENTORY_CATEGORIES,
  extractInnateOwnedElements,
  filterInventoryItems,
  findEquippedComparisonTarget,
  matchesInventoryCategory,
  resolveSlotTalismanRecipeId,
  type InventorySortMode,
} from "./inventory_helpers.js";
import {
  countPillsAndHerbs,
  resolveInventoryEquippedAction,
  stackFungibleInventoryItems,
} from "./inventory_logic.js";
import { InventoryDetailPane, type InventoryActionKind } from "./InventoryDetailPane.js";
import { InventoryEquipmentStrip } from "./InventoryEquipmentStrip.js";
import { InventoryKindGrid } from "./InventoryKindGrid.js";
import { usePaginatedInventory } from "./use_paginated_inventory.js";

export const route: WindowRouteMeta = {
  kind: "inventory",
  surface: "panel",
  hotkey: "i",
  titleKey: "ui.inventory.title",
};

function InventoryPanel({ locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const { revision } = useWindowRuntimeEpoch();
  const searchInputRef = useRef<HTMLInputElement | null>(null);
  const [foldedFilter, setFoldedFilter] = useState("");
  const [category, setCategory] = useState<string>("all");
  const [sortMode, setSortMode] = useState<InventorySortMode>("default");
  const [selectedItemId, setSelectedItemId] = useState<string | null>(null);
  const [userClosedDetail, setUserClosedDetail] = useState(false);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyItemId, setBusyItemId] = useState<string | null>(null);

  const activeCat = INVENTORY_CATEGORIES.find((c) => c.id === category) ?? INVENTORY_CATEGORIES[0]!;

  useEffect(() => {
    void warmImageUrls(INVENTORY_CATEGORIES.map((c) => c.iconUrl));
  }, []);

  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === "f") {
        const el = searchInputRef.current;
        if (el !== null) {
          ev.preventDefault();
          el.focus();
          el.select();
        }
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  const query = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    `inventory:${activeCat.queryCategory ?? "all"}:${foldedFilter}`,
    {
      kind: "inventory",
      filter: foldedFilter.length > 0 ? foldedFilter : null,
      category: activeCat.queryCategory,
      offset: 0,
      limit: 500,
    },
  );
  // Keep full bag loaded for equipped strip & present-only category chip detection.
  const equippedQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "inventory:equipped_strip_all",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 500 },
  );
  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    "inventory_player_loc",
    { kind: "character_detail", person_id: null },
  );
  const talQuery = useWindowQuery<TalismanDetailView & { readonly kind: "talisman_detail" }>(
    "inventory_talisman_slots",
    { kind: "talisman_detail" },
  );
  const slottedTalismanIds = useMemo(() => {
    const set = new Set<string>();
    for (const t of talQuery.data?.talismans ?? []) {
      if (t.slotted || t.slot_index !== null) set.add(t.item_id);
    }
    return set;
  }, [talQuery.data?.talismans]);
  const playerPlaceId = playerQuery.data?.location_id ?? null;
  const placeQuery = useWindowQuery<PlaceDetailView & { readonly kind: "place_detail" }>(
    `inventory_place:${playerPlaceId ?? "none"}`,
    { kind: "place_detail", place_id: playerPlaceId ?? "l0" },
    playerPlaceId !== null && playerPlaceId.startsWith("l"),
  );
  const localMarketId =
    playerPlaceId !== null && playerPlaceId.startsWith("l") && placeQuery.data?.has_market === true
      ? playerPlaceId
      : null;

  const data = query.data;
  const paginatedView = usePaginatedInventory({
    firstPageItems: data?.items,
    total: data?.total ?? 0,
    pageSize: 500,
    category: activeCat.queryCategory,
    filter: foldedFilter.length > 0 ? foldedFilter : null,
    revision,
  });
  const paginatedEquipped = usePaginatedInventory({
    firstPageItems: equippedQuery.data?.items,
    total: equippedQuery.data?.total ?? 0,
    pageSize: 500,
    category: null,
    revision,
  });

  const fullPool = paginatedEquipped.items.length > 0 ? paginatedEquipped.items : paginatedView.items;
  const equippedCount = useMemo(() => fullPool.filter((it) => it.equipped).length, [fullPool]);

  const presentCategories = useMemo(() => {
    const nonAll = INVENTORY_CATEGORIES.filter((c) => c.id !== "all");
    const present = nonAll.filter((c) => fullPool.some((it) => matchesInventoryCategory(it, c.id)));
    if (present.length > 1) {
      return [INVENTORY_CATEGORIES[0]!, ...present];
    }
    return present.length === 1 ? present : [INVENTORY_CATEGORIES[0]!];
  }, [fullPool]);

  const ownedElements = useMemo(
    () => extractInnateOwnedElements(playerQuery.data?.stats ?? []),
    [playerQuery.data?.stats],
  );

  const visibleItems = useMemo(() => {
    if (data === null) return [];
    return filterInventoryItems(paginatedView.items, category, sortMode);
  }, [category, data, paginatedView.items, sortMode]);

  const stackedVisible = useMemo(() => stackFungibleInventoryItems(visibleItems), [visibleItems]);
  const pillsAndHerbsCount = useMemo(
    () => countPillsAndHerbs(fullPool, data?.pill_count ?? 0),
    [data?.pill_count, fullPool],
  );

  // Derive default selected item synchronously during render to avoid first-paint jump (`W21-08-01`).
  const effectiveSelectedItemId =
    selectedItemId !== null && fullPool.some((it) => it.id === selectedItemId)
      ? selectedItemId
      : userClosedDetail
        ? null
        : (stackedVisible[0]?.item.id ?? null);

  const selectedItem = useMemo(() => {
    if (effectiveSelectedItemId === null) return null;
    return (
      paginatedView.items.find((it) => it.id === effectiveSelectedItemId) ??
      paginatedEquipped.items.find((it) => it.id === effectiveSelectedItemId) ??
      null
    );
  }, [effectiveSelectedItemId, paginatedEquipped.items, paginatedView.items]);

  const comparisonTarget = useMemo(() => {
    if (selectedItem === null) return null;
    return findEquippedComparisonTarget(fullPool, selectedItem);
  }, [fullPool, selectedItem]);

  const runItemAction = async (
    item: ItemCardDto,
    action: InventoryActionKind,
    targetId?: string | null,
  ): Promise<void> => {
    setBusyItemId(item.id);
    setCmdStatus(null);
    let result: WindowCommandResult;
    if (action === "equip") {
      result = await dispatchWindowCommand({ kind: "equip_item", item_id: item.id, slot: item.equipped_slot });
    } else if (action === "equip_extra") {
      result = await dispatchWindowCommand({ kind: "equip_item", item_id: item.id, slot: "extra" });
    } else if (action === "unequip") {
      const eqMode = resolveInventoryEquippedAction(item);
      if (eqMode === "manage_manual") {
        setBusyItemId(null);
        navigateToWindow("character", "", "equipment");
        playUiCue("tab_switch");
        return;
      }
      result = eqMode === "unslot_talisman"
        ? await dispatchWindowCommand({ kind: "talisman_op", op: "unslot_talisman", pattern_id: null, item_id: item.id, slot_index: null, flag: null })
        : await dispatchWindowCommand({ kind: "unequip_item", slot: item.id });
    } else if (action === "learn_manual") {
      result = await dispatchWindowCommand({ kind: "learn_manual", item_id: item.id });
    } else if (action === "slot_talisman") {
      result = await dispatchWindowCommand({ kind: "craft_action", action: "slot_talisman", recipe_id: resolveSlotTalismanRecipeId(item), qty: 1, target_item_id: item.id });
    } else if (action === "unslot_talisman") {
      result = await dispatchWindowCommand({ kind: "talisman_op", op: "unslot_talisman", pattern_id: null, item_id: item.id, slot_index: null, flag: null });
    } else if (action === "pawn") {
      if (localMarketId === null) {
        setBusyItemId(null);
        setCmdStatus({
          ok: false,
          message: uiText(lang, "Travel to a settlement with a market to pawn items.", "Hãy tới địa điểm có phường thị để cầm đồ.", "请前往有坊市之地典当物品。"),
          errorCode: "no_market",
        });
        playUiCue("refusal");
        return;
      }
      result = await dispatchWindowCommand({ kind: "pawn_item", market_id: localMarketId, item_id: item.id });
    } else if (action === "discard_bound") {
      result = await dispatchWindowCommand({ kind: "discard_bound_artifact", item_id: item.id });
    } else {
      result = await dispatchWindowCommand({ kind: "use_item", item_id: item.id, target_id: targetId ?? null });
    }
    setBusyItemId(null);
    setCmdStatus(result);
    playUiCue(result.ok ? "button_click" : "refusal");
    if (result.ok) {
      query.refetch();
      equippedQuery.refetch();
      talQuery.refetch();
    }
  };

  return (
    <div
      style={{ display: "flex", flexDirection: "column", flex: 1, minHeight: 0, gap: 6 }}
      data-testid="window-inventory"
    >
      {/* Sticky v1 header directly on warm parchment (no duplicate crimson ribbon) */}
      <div style={{ display: "flex", flexDirection: "column", gap: 6, flexShrink: 0 }}>
        {data !== null && (
          <div
            style={{
              display: "flex",
              alignItems: "center",
              flexWrap: "wrap",
              gap: 10,
              fontSize: "var(--ttd-text-compact)",
              color: "var(--ttd-ink-dark)",
              fontVariantNumeric: "tabular-nums",
            }}
          >
            <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontWeight: 600 }}>
              <img src="/assets/icons/hud/res_linh_thach.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, "Spirit Stones", "Linh Thạch", "灵石")} {formatLt(data.balance_lt, lang)}
            </span>
            <span aria-hidden="true" style={{ color: "var(--ttd-ink-muted)" }}>·</span>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
              <img src="/assets/icons/ui/win_inventory.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, "Equipped", "Đang mang", "已装备")} {equippedCount}
            </span>
            <span aria-hidden="true" style={{ color: "var(--ttd-ink-muted)" }}>·</span>
            <span data-testid="inventory-total">
              {activeCat.queryCategory === null && category !== "all" ? visibleItems.length : data.total} {uiText(lang, "items", "món", "件")}
            </span>
            {pillsAndHerbsCount > 0 && (
              <>
                <span aria-hidden="true" style={{ color: "var(--ttd-ink-muted)" }}>·</span>
                <span data-testid="inventory-pills-herbs-count">
                  {pillsAndHerbsCount} {uiText(lang, "pills & herbs", "đan & dược", "丹药草")}
                </span>
              </>
            )}
          </div>
        )}

        <div style={{ display: "flex", gap: 8, alignItems: "center" }}>
          <UncontrolledTextInput
            id="inventory-search-input"
            inputRef={searchInputRef}
            className="ttd-input"
            type="search"
            ariaLabel={uiText(lang, "Search inventory", "Tìm kiếm hành trang", "搜索行囊")}
            placeholder={uiText(lang, "Search items... (Ctrl+F)", "Tìm vật phẩm... (Ctrl+F)", "搜索物品... (Ctrl+F)")}
            debounceMs={80}
            onDebouncedChange={(_raw, folded) => setFoldedFilter(folded)}
          />
          {data !== null && (foldedFilter.length > 0 || category !== "all") && (
            <span
              data-testid="inventory-match-count"
              style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", whiteSpace: "nowrap", fontVariantNumeric: "tabular-nums" }}
            >
              {visibleItems.length} {uiText(lang, "matches", "khớp", "匹配")}
            </span>
          )}
          <label
            style={{
              display: "inline-flex",
              alignItems: "center",
              gap: 5,
              flexShrink: 0,
              fontSize: "var(--ttd-text-compact)",
              color: "var(--ttd-ink-dark)",
            }}
          >
            <span>{uiText(lang, "Sort:", "Xếp:", "排序：")}</span>
            <select
              className="ttd-wood-btn"
              aria-label={uiText(lang, "Sort items", "Sắp xếp vật phẩm", "排序物品")}
              value={sortMode}
              onChange={(ev) => {
                setSortMode(ev.target.value as InventorySortMode);
                playUiCue("tab_switch");
              }}
              style={{ minWidth: 112, textAlign: "left", paddingRight: 18 }}
            >
              <option value="default">{uiText(lang, "Default", "Mặc định", "默认")}</option>
              <option value="rarity">{uiText(lang, "Rarity", "Phẩm chất", "品阶")}</option>
              <option value="tier">{uiText(lang, "Tier", "Cấp bậc", "阶位")}</option>
              <option value="value">{uiText(lang, "Value", "Giá trị", "价值")}</option>
              <option value="grade">{uiText(lang, "Grade", "Bậc", "等级")}</option>
              <option value="name">{uiText(lang, "Name", "Tên", "名称")}</option>
            </select>
          </label>
        </div>

        <div className="ttd-tab-bar" role="tablist" aria-label={uiText(lang, "Inventory categories", "Nhóm vật phẩm", "行囊分类")}>
          {presentCategories.map((cat) => {
            const active = category === cat.id;
            return (
              <button
                key={cat.id}
                type="button"
                role="tab"
                aria-selected={active}
                className={active ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"}
                data-testid={`inventory-cat-${cat.id}`}
                onClick={() => {
                  setCategory(cat.id);
                  playUiCue("tab_switch");
                }}
              >
                <img src={cat.iconUrl} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
                {uiText(lang, cat.en, cat.vi, cat.zh)}
              </button>
            );
          })}
        </div>
      </div>

      {cmdStatus !== null && (
        <div
          style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={cmdStatus.ok ? "status" : "alert"}
          data-testid="inventory-command-status"
        >
          {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
        </div>
      )}

      {(paginatedView.pageError !== null || paginatedEquipped.pageError !== null) && (
        <div
          style={{ ...ERROR_NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}
          role="alert"
          data-testid="inventory-page-error"
        >
          <span>
            {uiText(
              lang,
              `Failed to load additional inventory pages (${paginatedView.pageError ?? paginatedEquipped.pageError}).`,
              `Không tải được các trang hành trang tiếp theo (${paginatedView.pageError ?? paginatedEquipped.pageError}).`,
              `加载后续行囊分页失败（${paginatedView.pageError ?? paginatedEquipped.pageError}）。`,
            )}
          </span>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            onClick={() => {
              paginatedView.retryPage();
              paginatedEquipped.retryPage();
            }}
          >
            {uiText(lang, "Retry", "Thử lại", "重试")}
          </button>
        </div>
      )}

      {(paginatedView.loadingExtra || paginatedEquipped.loadingExtra) && (
        <div style={NOTICE_STYLE} data-testid="inventory-loading-extra">
          {uiText(lang, "Loading remaining inventory items...", "Đang tải thêm vật phẩm hành trang...", "正在加载其余行囊物品...")}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading live inventory...", "Đang tải hành trang...", "正在加载行囊...")}</div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
        </div>
      )}

      {data !== null && (
        <div
          style={{
            display: "grid",
            gridTemplateColumns: "minmax(0, 1fr) 370px",
            gap: 10,
            flex: 1,
            minHeight: 0,
            overflow: "hidden",
          }}
        >
          {/* Left ground column: grouped dark-wood tile grids */}
          <div
            className="ttd-v1-ground"
            style={{
              overflowY: "auto",
              padding: 8,
              border: "1px solid var(--ttd-sepia-line)",
              borderRadius: 2,
              display: "flex",
              flexDirection: "column",
              gap: 10,
              minHeight: 0,
            }}
          >
            <InventoryKindGrid
              entries={stackedVisible}
              selectedItemId={effectiveSelectedItemId}
              hasSearchFilter={foldedFilter.length > 0 || category !== "all"}
              lang={lang}
              onSelectItem={(it) => {
                setUserClosedDetail(false);
                setSelectedItemId(it.id);
              }}
            />

            {data.set_bonuses.length > 0 && (
              <section
                className="ttd-v1-inset"
                style={{ display: "flex", flexDirection: "column", gap: 6, padding: "8px 10px" }}
              >
                <div style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)", fontWeight: 700, textTransform: "uppercase", color: "var(--ttd-ink-dark)" }}>
                  <img src="/assets/icons/ui/badge_star_dao.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
                  {uiText(lang, "Set Bonuses", "Hiệu Ứng Bộ", "套装效果")}
                </div>
                <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
                <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                  {data.set_bonuses.map((bonus) => (
                    <div
                      key={`${bonus.set_id}-${bonus.required_pieces}`}
                      style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}
                    >
                      <div style={{ display: "flex", flexDirection: "column", gap: 1, minWidth: 0 }}>
                        <span style={{ color: bonus.active ? "var(--ttd-jade)" : "var(--ttd-ink-muted)", fontWeight: bonus.active ? 600 : 400 }}>
                          {bonus.set_name} ({bonus.worn_pieces}/{bonus.required_pieces})
                        </span>
                        {bonus.summary && (
                          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{bonus.summary}</span>
                        )}
                      </div>
                      <span style={{ ...PILL_BADGE_STYLE, borderColor: bonus.active ? "var(--ttd-jade)" : "var(--ttd-parchment-border)" }}>
                        {bonus.active ? uiText(lang, "Active", "Kích hoạt", "已激活") : uiText(lang, "Partial", "Chưa đủ", "未齐")}
                      </span>
                    </div>
                  ))}
                </div>
              </section>
            )}
          </div>

          {/* Right pinned column: Selected BG3 hero pane above compact 2-col Equipped sockets */}
          <div
            className="ttd-v1-ground"
            style={{
              overflowY: "auto",
              padding: 8,
              border: "1px solid var(--ttd-sepia-line)",
              borderRadius: 2,
              display: "flex",
              flexDirection: "column",
              gap: 10,
              minHeight: 0,
            }}
          >
            {selectedItem !== null ? (
              <InventoryDetailPane
                item={selectedItem}
                ownedElements={ownedElements}
                isSlottedTalisman={slottedTalismanIds.has(selectedItem.id)}
                equippedComparison={comparisonTarget}
                lang={lang}
                busy={locked || busyItemId === selectedItem.id}
                canPawn={localMarketId !== null}
                onAction={(it, act, tgt) => void runItemAction(it, act, tgt)}
                onClose={() => {
                  setUserClosedDetail(true);
                  setSelectedItemId(null);
                }}
              />
            ) : (
              <section
                className="ttd-v1-inset"
                data-testid="inventory-detail-empty"
                style={{ padding: "12px 10px", fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", fontStyle: "italic", textAlign: "center" }}
              >
                {uiText(lang, "Select an item to inspect details and actions.", "Chọn một vật phẩm để xem chi tiết và thao tác.", "选择物品以查看详情与操作。")}
              </section>
            )}

            <InventoryEquipmentStrip
              items={fullPool}
              selectedItemId={effectiveSelectedItemId}
              lang={lang}
              locked={locked}
              busyItemId={busyItemId}
              onSelectItem={(it) => {
                setUserClosedDetail(false);
                setSelectedItemId(it.id);
                playUiCue("tab_switch");
              }}
              onFilterCategory={(catId) => {
                setCategory(catId);
                playUiCue("tab_switch");
              }}
              onUnequipSlot={(it) => void runItemAction(it, "unequip")}
            />
          </div>
        </div>
      )}

      <WindowHostFooter>
        <button
          type="button"
          className="ttd-v1-footer-btn"
          data-testid="btn-inv-footer-character"
          onClick={() => {
            playUiCue("button_click");
            navigateToWindow("character");
          }}
        >
          <img src="/assets/icons/ui/win_character.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
          {uiText(lang, "Character ›", "Nhân Vật ›", "人物 ›")}
        </button>
      </WindowHostFooter>
    </div>
  );
}

export default InventoryPanel;
