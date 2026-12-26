/**
 * Auto-registered `inventory` panel backed by live `ViewReq::Inventory`.
 *
 * Song-Ming warm-parchment layout with categorized painted tabs, paperdoll loadout
 * strip, `ItemCardView` + `FocusComparison` inspector, Vietnamese-safe search,
 * rarity ribbons, live item commands, and UI audio cues.
 */

import { useMemo, useState } from "react";
import type { CharacterView, InventoryView, ItemCardDto, PlaceDetailView, TalismanDetailView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  ItemCardView,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  VirtualList,
  dispatchWindowCommand,
  formatLt,
  formatUserCommandError,
  uiText,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  PANEL_KPI_STYLE,
  PANEL_SECTION_STYLE,
  PANEL_TAB_ACTIVE_STYLE,
  PANEL_TAB_STYLE,
} from "../../components/panel_styles.js";
import {
  INVENTORY_CATEGORIES,
  classifySpecialInventoryItemHint,
  extractInnateOwnedElements,
  filterInventoryItems,
  findEquippedComparisonTarget,
  isArtifactItem,
  isUsableInventoryItem,
  resolveSlotTalismanRecipeId,
  type InventorySortMode,
} from "./inventory_helpers.js";
import { resolveTreasureUseSpec } from "./inventory_logic.js";
import { InventoryDetailPane, type InventoryActionKind } from "./InventoryDetailPane.js";
import { InventoryEquipmentStrip } from "./InventoryEquipmentStrip.js";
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
  const [foldedFilter, setFoldedFilter] = useState("");
  const [category, setCategory] = useState<string>("all");
  const [sortMode, setSortMode] = useState<InventorySortMode>("rarity");
  const [selectedItemId, setSelectedItemId] = useState<string | null>(null);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyItemId, setBusyItemId] = useState<string | null>(null);

  const activeCat = INVENTORY_CATEGORIES.find((c) => c.id === category) ?? INVENTORY_CATEGORIES[0]!;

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
  // Keep full equipment strip populated even when a category tab or search filter is active.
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

  const ownedElements = useMemo(
    () => extractInnateOwnedElements(playerQuery.data?.stats ?? []),
    [playerQuery.data?.stats],
  );

  const visibleItems = useMemo(() => {
    if (data === null) return [];
    return filterInventoryItems(paginatedView.items, category, sortMode);
  }, [category, data, paginatedView.items, sortMode]);

  const selectedItem = useMemo(() => {
    if (selectedItemId === null) return null;
    return (
      paginatedView.items.find((it) => it.id === selectedItemId) ??
      paginatedEquipped.items.find((it) => it.id === selectedItemId) ??
      null
    );
  }, [paginatedEquipped.items, paginatedView.items, selectedItemId]);

  const comparisonTarget = useMemo(() => {
    if (selectedItem === null) return null;
    const pool = paginatedEquipped.items.length > 0 ? paginatedEquipped.items : paginatedView.items;
    return findEquippedComparisonTarget(pool, selectedItem);
  }, [paginatedEquipped.items, paginatedView.items, selectedItem]);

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
      // Pass exact item.id (not fallback "weapon") so multi-slot rings/extra relics unequip cleanly.
      result = await dispatchWindowCommand({ kind: "unequip_item", slot: item.id });
    } else if (action === "learn_manual") {
      result = await dispatchWindowCommand({ kind: "learn_manual", item_id: item.id });
    } else if (action === "slot_talisman") {
      result = await dispatchWindowCommand({
        kind: "craft_action",
        action: "slot_talisman",
        recipe_id: resolveSlotTalismanRecipeId(item),
        qty: 1,
        target_item_id: item.id,
      });
    } else if (action === "unslot_talisman") {
      result = await dispatchWindowCommand({
        kind: "talisman_op",
        op: "unslot_talisman",
        pattern_id: null,
        item_id: item.id,
        slot_index: null,
        flag: null,
      });
    } else if (action === "pawn") {
      if (localMarketId === null) {
        setBusyItemId(null);
        setCmdStatus({
          ok: false,
          message: uiText(lang, "Travel to a settlement with a market to pawn items.", "Hãy tới địa điểm có phường thị để cầm đồ."),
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

  const renderCard = (item: ItemCardDto) => {
    const disabled = locked || busyItemId === item.id;
    const isSelected = selectedItemId === item.id;
    const isEquippable = isArtifactItem(item) || item.equipped;
    const specialHint = classifySpecialInventoryItemHint(item);
    const useSpec = resolveTreasureUseSpec(item, "", ownedElements);
    const needsUseTarget = useSpec.useTargetKind === "element" && !useSpec.deepensWeakestRoot;
    return (
      <div
        key={item.id}
        style={{
          paddingBottom: 6,
          outline: isSelected ? "2px solid var(--ttd-crimson-lacquer)" : "none",
          outlineOffset: -2,
          borderRadius: 5,
        }}
        onClick={() => {
          setSelectedItemId(item.id);
          playUiCue("tab_switch");
        }}
      >
        <ItemCardView
          item={item}
          lang={lang}
          actions={
            <div style={{ display: "flex", flexWrap: "wrap", gap: 6, width: "100%" }}>
              {item.equipped ? (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={disabled}
                  data-testid={`btn-unequip-${item.id}`}
                  onClick={(ev) => {
                    ev.stopPropagation();
                    void runItemAction(item, "unequip");
                  }}
                >
                  {uiText(lang, "Unequip", "Tháo")}
                </button>
              ) : isEquippable ? (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={disabled}
                  data-testid={`btn-equip-${item.id}`}
                  onClick={(ev) => {
                    ev.stopPropagation();
                    void runItemAction(item, "equip");
                  }}
                >
                  {uiText(lang, "Equip", "Trang bị")}
                </button>
              ) : null}
              {specialHint !== null ? (
                <span style={{ ...PILL_BADGE_STYLE, fontSize: "var(--ttd-text-xs)" }}>
                  {specialHint === "breakthrough"
                    ? uiText(lang, "Use in Tribulation", "Dùng tại Độ Kiếp", "天劫台使用")
                    : specialHint === "respec"
                      ? uiText(lang, "Use in Đạo Đồ", "Dùng tại Đạo Đồ", "道图洗点")
                      : uiText(lang, "Keepsake", "Kỷ vật", "收藏")}
                </span>
              ) : isUsableInventoryItem(item) ? (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={disabled}
                  data-testid={`btn-use-${item.id}`}
                  onClick={(ev) => {
                    ev.stopPropagation();
                    if (needsUseTarget) {
                      setSelectedItemId(item.id);
                      playUiCue("tab_switch");
                      return;
                    }
                    void runItemAction(item, "use");
                  }}
                >
                  {needsUseTarget ? uiText(lang, "Choose Target", "Chọn đích") : uiText(lang, "Use", "Dùng")}
                </button>
              ) : null}
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                style={{ marginLeft: "auto" }}
                onClick={(ev) => {
                  ev.stopPropagation();
                  setSelectedItemId(isSelected ? null : item.id);
                  playUiCue("button_click");
                }}
              >
                {isSelected ? uiText(lang, "Hide", "Ẩn") : uiText(lang, "Compare", "So sánh")}
              </button>
            </div>
          }
        />
      </div>
    );
  };

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-inventory">
      <header
        className="ttd-kit-header-ribbon"
        style={{ display: "flex", alignItems: "center", gap: 10, padding: "6px 10px" }}
      >
        <span className="ttd-kit-crest-socket" style={{ width: 38, height: 38, flexShrink: 0 }}>
          <img
            src="/assets/icons/ui/win_inventory.png"
            alt=""
            aria-hidden="true"
            width={24}
            height={24}
            style={{ objectFit: "contain" }}
          />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", fontWeight: 600, color: "var(--ttd-gold-text)" }}>
            {uiText(lang, "Satchel & Treasures", "Hành Trang & Bảo Khố")}
          </div>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {uiText(lang, "Artifacts, manuals, pills, talismans & spiritual materials", "Pháp bảo, bí tịch, đan dược, phù lục và linh tài")}
          </div>
        </div>
        {data !== null && (
          <span
            style={{
              display: "inline-flex",
              alignItems: "center",
              gap: 4,
              color: "var(--ttd-gold-tab)",
              fontSize: "var(--ttd-text-compact)",
              fontWeight: 700,
              fontVariantNumeric: "tabular-nums",
            }}
          >
            <img src="/assets/icons/hud/res_linh_thach.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
            {formatLt(data.balance_lt)}
          </span>
        )}
      </header>

      <section style={PANEL_SECTION_STYLE}>
        <div style={{ display: "flex", gap: 6, alignItems: "center", flexWrap: "wrap" }}>
          <UncontrolledTextInput
            id="inventory-search-input"
            className="ttd-input"
            type="search"
            ariaLabel={uiText(lang, "Search inventory", "Tìm kiếm hành trang")}
            placeholder={uiText(lang, "Search items (Vietnamese safe)...", "Tìm vật phẩm (hỗ trợ Tiếng Việt)...")}
            debounceMs={80}
            onDebouncedChange={(_raw, folded) => setFoldedFilter(folded)}
          />
          <select
            className="ttd-input"
            aria-label={uiText(lang, "Sort items", "Sắp xếp vật phẩm")}
            value={sortMode}
            onChange={(ev) => {
              setSortMode(ev.target.value as InventorySortMode);
              playUiCue("tab_switch");
            }}
            style={{ flex: "none", width: 120 }}
          >
            <option value="rarity">{uiText(lang, "Sort: Rarity", "Xếp: Phẩm")}</option>
            <option value="value">{uiText(lang, "Sort: Value", "Xếp: Giá")}</option>
            <option value="grade">{uiText(lang, "Sort: Grade", "Xếp: Bậc")}</option>
            <option value="name">{uiText(lang, "Sort: Name", "Xếp: Tên")}</option>
          </select>
        </div>

        <div style={FILTER_ROW_STYLE}>
          {INVENTORY_CATEGORIES.map((cat) => {
            const active = category === cat.id;
            return (
              <button
                key={cat.id}
                type="button"
                style={active ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
                data-testid={`inventory-cat-${cat.id}`}
                onClick={() => {
                  setCategory(cat.id);
                  playUiCue("tab_switch");
                }}
              >
                <img src={cat.iconUrl} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
                {uiText(lang, cat.en, cat.vi)}
              </button>
            );
          })}
        </div>
      </section>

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
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading live inventory...", "Đang tải hành trang...")}</div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
        </div>
      )}

      {data !== null && (
        <>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(4, minmax(0, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }}>
            <div style={PANEL_KPI_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Matching", "Số lượng")}</span>
              <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }} data-testid="inventory-total">
                {activeCat.queryCategory === null && category !== "all" ? visibleItems.length : data.total}
              </strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Pills", "Đan dược")}</span>
              <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }}>{data.pill_count}</strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Materials", "Linh tài")}</span>
              <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }}>{data.material_count}</strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Balance", "Linh thạch")}</span>
              <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }}>{formatLt(data.balance_lt)}</strong>
            </div>
          </div>

          <InventoryEquipmentStrip
            items={paginatedEquipped.items.length > 0 ? paginatedEquipped.items : paginatedView.items}
            selectedItemId={selectedItemId}
            lang={lang}
            locked={locked}
            busyItemId={busyItemId}
            onSelectItem={(it) => {
              setSelectedItemId(it.id);
              playUiCue("tab_switch");
            }}
            onUnequipSlot={(it) => void runItemAction(it, "unequip")}
          />

          {data.set_bonuses.length > 0 && (
            <section style={PANEL_SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
                  <img src="/assets/icons/ui/badge_star_dao.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
                  {uiText(lang, "Set Bonuses", "Hiệu Ứng Bộ")}
                </span>
              </h3>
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
                      {bonus.active ? uiText(lang, "Active", "Kích hoạt") : uiText(lang, "Partial", "Chưa đủ")}
                    </span>
                  </div>
                ))}
              </div>
            </section>
          )}

          {selectedItem !== null && (
            <InventoryDetailPane
              item={selectedItem}
              ownedElements={ownedElements}
              isSlottedTalisman={slottedTalismanIds.has(selectedItem.id)}
              equippedComparison={comparisonTarget}
              lang={lang}
              busy={locked || busyItemId === selectedItem.id}
              canPawn={localMarketId !== null}
              onAction={(it, act, tgt) => void runItemAction(it, act, tgt)}
              onClose={() => setSelectedItemId(null)}
            />
          )}

          <img
            src="/assets/ui/ornaments/divider_brass_filigree.png"
            alt=""
            aria-hidden="true"
            style={{ width: "100%", height: 8, objectFit: "contain", opacity: 0.72 }}
          />

          {visibleItems.length > 30 ? (
            <VirtualList
              items={visibleItems}
              estimateSize={140}
              height={400}
              getItemKey={(it) => it.id}
              renderItem={(it) => renderCard(it)}
              testId="inventory-virtual-list"
              emptyState={uiText(lang, "No matching items.", "Không có vật phẩm phù hợp.")}
            />
          ) : visibleItems.length === 0 ? (
            <div style={NOTICE_STYLE} data-testid="inventory-empty">
              {uiText(lang, "No items match your search.", "Không tìm thấy vật phẩm phù hợp.")}
            </div>
          ) : (
            <div style={LIST_STACK_STYLE} data-testid="inventory-list">
              {visibleItems.map((item) => renderCard(item))}
            </div>
          )}
        </>
      )}
    </div>
  );
}

export default InventoryPanel;
