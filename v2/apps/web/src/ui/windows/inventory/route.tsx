/**
 * Auto-registered `inventory` panel backed by live `ViewReq::Inventory`.
 *
 * Complete v1 UI/UX parity: header slot/consigned/unslotted readouts, search dimming,
 * weight sort, multi-toggle v1 kind chips, `Ctrl+C` item copy, global BG3 item hover
 * cards, and all 16 inventory verbs.
 */

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type {
  BeastsDetailView,
  CharacterView,
  InventoryView,
  ItemCardDto,
  PlaceDetailView,
  RefiningDetailView,
  TalismanDetailView,
} from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { WindowHostFooter } from "../../shell/WindowHostFooterContext.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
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
import { formatItemCopyText, type ItemNatalInfo } from "../../components/item_card_model.js";
import { registerTooltipItemCards, syncTooltipItemCardEpoch } from "../../tooltip/use_tooltip_trigger.js";
import {
  V1_INVENTORY_KIND_CHIPS,
  classifyV1ChipKind,
  extractInnateOwnedElements,
  findEquippedComparisonTarget,
  matchesInventorySearch,
  matchesVisibleKindChips,
  sortInventoryItems,
  type InventorySortMode,
} from "./inventory_helpers.js";
import { countPillsAndHerbs, stackFungibleInventoryItems } from "./inventory_logic.js";
import { deriveInventorySlotSummary } from "./inventory_slots.js";
import { executeInventoryItemAction } from "./inventory_actions.js";
import {
  InventoryDetailPane,
  type InventoryActionKind,
  type InventoryBeastContext,
} from "./InventoryDetailPane.js";
import { InventoryEquipmentStrip } from "./InventoryEquipmentStrip.js";
import { InventoryHeaderBar } from "./InventoryHeaderBar.js";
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
  const { revision, worldResetEpoch } = useWindowRuntimeEpoch();
  syncTooltipItemCardEpoch(worldResetEpoch);
  const searchInputRef = useRef<HTMLInputElement | null>(null);
  const [foldedFilter, setFoldedFilter] = useState("");
  const [hideNonMatches, setHideNonMatches] = useState(false);
  const [hiddenKinds, setHiddenKinds] = useState<ReadonlySet<string>>(() => new Set());
  const [sortMode, setSortMode] = useState<InventorySortMode>("default");
  const [selectedItemId, setSelectedItemId] = useState<string | null>(null);
  const [userClosedDetail, setUserClosedDetail] = useState(false);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyItemId, setBusyItemId] = useState<string | null>(null);

  useEffect(() => {
    void warmImageUrls(V1_INVENTORY_KIND_CHIPS.map((c) => c.iconUrl));
  }, []);

  const query = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "inventory:full_bag",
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
  const refQuery = useWindowQuery<RefiningDetailView & { readonly kind: "refining_detail" }>(
    "inventory_refining_meta",
    { kind: "refining_detail" },
  );
  const beastsQuery = useWindowQuery<BeastsDetailView & { readonly kind: "beasts_detail" }>(
    "inventory_beasts_meta",
    { kind: "beasts_detail" },
  );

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
  const paginatedBag = usePaginatedInventory({
    firstPageItems: data?.items,
    total: data?.total ?? 0,
    pageSize: 500,
    category: null,
    filter: null,
    revision,
  });
  const fullPool = paginatedBag.items;

  const slottedTalismanIds = useMemo(() => {
    const set = new Set<string>();
    for (const t of talQuery.data?.talismans ?? []) {
      if (t.slotted || t.slot_index !== null) set.add(t.item_id);
    }
    return set;
  }, [talQuery.data?.talismans]);

  const reservedSealingIds = useMemo(() => {
    const set = new Set<string>();
    for (const t of talQuery.data?.talismans ?? []) {
      if (t.reserved) set.add(t.item_id);
    }
    return set;
  }, [talQuery.data?.talismans]);

  const knownPatternIds = useMemo(() => {
    const set = new Set<string>();
    for (const p of talQuery.data?.patterns ?? []) {
      if (p.known) set.add(p.pattern_id.trim().toLowerCase());
    }
    return set;
  }, [talQuery.data?.patterns]);

  const knownBlueprintIds = useMemo(() => {
    const set = new Set<string>();
    for (const r of refQuery.data?.recipes ?? []) {
      if (r.known) set.add(r.recipe_id.trim().toLowerCase());
    }
    return set;
  }, [refQuery.data?.recipes]);

  const slotSummary = useMemo(
    () =>
      deriveInventorySlotSummary(fullPool, playerQuery.data?.gear, data?.extra_limit ?? undefined, {
        baseUsed: data?.base_used ?? null,
        baseTotal: data?.base_total ?? null,
        extraUsed: data?.extra_used ?? null,
        extraLimit: data?.extra_limit ?? null,
        unslottedCount: data?.unslotted_count ?? null,
        consignedCount: data?.consigned_count ?? null,
      }),
    [
      data?.base_total,
      data?.base_used,
      data?.consigned_count,
      data?.extra_limit,
      data?.extra_used,
      data?.unslotted_count,
      fullPool,
      playerQuery.data?.gear,
    ],
  );
  const natalItem = useMemo(() => fullPool.find((it) => it.is_natal) ?? null, [fullPool]);
  const natalInfo = useMemo<ItemNatalInfo | null>(
    () =>
      natalItem !== null
        ? {
            seasons: natalItem.natal_seasons ?? 0,
            bonusPct: natalItem.natal_bonus_pct ?? 0,
            paused: natalItem.natal_paused ?? !natalItem.equipped,
          }
        : null,
    [natalItem],
  );
  const beastContext = useMemo<InventoryBeastContext | undefined>(() => {
    if (beastsQuery.data === null) return undefined;
    const activeCount = beastsQuery.data.beasts.filter((b) => b.active_in_combat).length;
    const beastCap =
      typeof beastsQuery.data.beast_cap === "number" && beastsQuery.data.beast_cap > 0
        ? beastsQuery.data.beast_cap
        : 0;
    const colonyCap =
      typeof beastsQuery.data.colony_cap === "number" && beastsQuery.data.colony_cap > 0
        ? beastsQuery.data.colony_cap
        : 0;
    return {
      beastCount: beastsQuery.data.beasts.length,
      beastMax: beastCap,
      activeBeastFull: beastCap > 0 && activeCount >= beastCap,
      colonyCount: beastsQuery.data.colonies.length,
      colonyMax: colonyCap,
      hasCap17: false,
      broodStartCount: 40,
    };
  }, [beastsQuery.data]);

  const presentChips = useMemo(() => {
    const presentIds = new Set(fullPool.map((it) => classifyV1ChipKind(it)));
    return V1_INVENTORY_KIND_CHIPS.filter((c) => presentIds.has(c.id));
  }, [fullPool]);
  const ownedElements = useMemo(
    () => extractInnateOwnedElements(playerQuery.data?.stats ?? []),
    [playerQuery.data?.stats],
  );
  const chipVisibleItems = useMemo(
    () => sortInventoryItems(fullPool.filter((it) => matchesVisibleKindChips(it, hiddenKinds)), sortMode),
    [fullPool, hiddenKinds, sortMode],
  );
  const searchMatchedIds = useMemo<ReadonlySet<string> | null>(() => {
    if (foldedFilter.trim().length === 0) return null;
    const matched = new Set<string>();
    for (const it of chipVisibleItems) {
      if (matchesInventorySearch(it, foldedFilter, lang)) matched.add(it.id);
    }
    return matched;
  }, [chipVisibleItems, foldedFilter, lang]);

  const displayedItems = useMemo(() => {
    if (!hideNonMatches || searchMatchedIds === null) return chipVisibleItems;
    return chipVisibleItems.filter((it) => searchMatchedIds.has(it.id));
  }, [chipVisibleItems, hideNonMatches, searchMatchedIds]);
  const stackedVisible = useMemo(() => stackFungibleInventoryItems(displayedItems), [displayedItems]);
  const pillsAndHerbsCount = useMemo(
    () => countPillsAndHerbs(fullPool, data?.pill_count ?? 0),
    [data?.pill_count, fullPool],
  );
  const wornItems = useMemo(() => fullPool.filter((it) => it.equipped), [fullPool]);

  useEffect(() => {
    if (fullPool.length === 0) return;
    registerTooltipItemCards(fullPool, (item) => ({
      lang,
      equippedComparison: findEquippedComparisonTarget(fullPool, item),
      ...(data?.set_bonuses !== undefined ? { setBonuses: data.set_bonuses } : {}),
      wornItems,
      ...(item.is_natal
        ? {
            natalInfo: {
              seasons: item.natal_seasons ?? 0,
              bonusPct: item.natal_bonus_pct ?? 0,
              paused: item.natal_paused ?? !item.equipped,
            },
          }
        : {}),
      isSlottedTalisman: slottedTalismanIds.has(item.id),
      reservedSealing: item.reserved || reservedSealingIds.has(item.id),
    }));
  }, [data?.set_bonuses, fullPool, lang, natalInfo, reservedSealingIds, slottedTalismanIds, wornItems]);

  const effectiveSelectedItemId =
    selectedItemId !== null && fullPool.some((it) => it.id === selectedItemId)
      ? selectedItemId
      : userClosedDetail
        ? null
        : (stackedVisible[0]?.item.id ?? null);
  const selectedItem = useMemo(
    () => (effectiveSelectedItemId !== null ? (fullPool.find((it) => it.id === effectiveSelectedItemId) ?? null) : null),
    [effectiveSelectedItemId, fullPool],
  );
  const comparisonTarget = useMemo(
    () => (selectedItem !== null ? findEquippedComparisonTarget(fullPool, selectedItem) : null),
    [fullPool, selectedItem],
  );

  const handleCopyItemText = useCallback((text: string): void => {
    if (typeof navigator !== "undefined" && navigator.clipboard?.writeText !== undefined) {
      void navigator.clipboard.writeText(text).catch(() => undefined);
    }
    setCmdStatus({
      ok: true,
      message: uiText(lang, "Copied the item text.", "Đã sao chép thông tin vật phẩm.", "已复制物品文本。"),
      errorCode: null,
    });
    playUiCue("button_click");
  }, [lang]);

  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      const k = ev.key.toLowerCase();
      if ((ev.ctrlKey || ev.metaKey) && k === "f") {
        const el = searchInputRef.current;
        if (el !== null) {
          ev.preventDefault();
          el.focus();
          el.select();
        }
        return;
      }
      if ((ev.ctrlKey || ev.metaKey) && k === "c" && selectedItem !== null) {
        const active = document.activeElement;
        const isEditingInput = active instanceof HTMLInputElement || active instanceof HTMLTextAreaElement;
        const hasSelection = typeof window !== "undefined" && (window.getSelection()?.toString().length ?? 0) > 0;
        if (!isEditingInput && !hasSelection) {
          ev.preventDefault();
          handleCopyItemText(formatItemCopyText(selectedItem, lang));
        }
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [handleCopyItemText, lang, selectedItem]);

  const runItemAction = async (item: ItemCardDto, action: InventoryActionKind, targetId?: string | null): Promise<void> => {
    setBusyItemId(item.id);
    setCmdStatus(null);
    const result = await executeInventoryItemAction(item, action, targetId, localMarketId, lang);
    setBusyItemId(null);
    if (result === null) return;
    setCmdStatus(result);
    playUiCue(result.ok ? "button_click" : "refusal");
    if (result.ok) {
      query.refetch();
      playerQuery.refetch();
      talQuery.refetch();
      refQuery.refetch();
      beastsQuery.refetch();
    }
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", flex: 1, minHeight: 0, gap: 6 }} data-testid="window-inventory">
      <InventoryHeaderBar
        balanceLt={data !== null ? data.balance_lt : null}
        totalItems={data?.total ?? 0}
        pillsAndHerbsCount={pillsAndHerbsCount}
        slotSummary={slotSummary}
        searchInputRef={searchInputRef}
        searchMatchCount={searchMatchedIds !== null ? searchMatchedIds.size : null}
        visiblePoolCount={chipVisibleItems.length}
        hideNonMatches={hideNonMatches}
        sortMode={sortMode}
        presentChips={presentChips}
        hiddenKinds={hiddenKinds}
        lang={lang}
        onSearchChange={setFoldedFilter}
        onToggleHideNonMatches={() => setHideNonMatches((v) => !v)}
        onChangeSortMode={setSortMode}
        onShowAllChips={() => {
          setHiddenKinds(new Set());
          playUiCue("tab_switch");
        }}
        onToggleChip={(chipId) => {
          setHiddenKinds((prev) => {
            const next = new Set(prev);
            if (next.has(chipId)) next.delete(chipId);
            else next.add(chipId);
            return next;
          });
          playUiCue("tab_switch");
        }}
      />

      {cmdStatus !== null && (
        <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="inventory-command-status">
          {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
        </div>
      )}

      {paginatedBag.pageError !== null && (
        <div style={{ ...ERROR_NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }} role="alert" data-testid="inventory-page-error">
          <span>{uiText(lang, `Failed to load additional inventory pages (${paginatedBag.pageError}).`, `Không tải được các trang hành trang tiếp theo (${paginatedBag.pageError}).`, `加载后续行囊分页失败（${paginatedBag.pageError}）。`)}</span>
          <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => paginatedBag.retryPage()}>{uiText(lang, "Retry", "Thử lại", "重试")}</button>
        </div>
      )}

      {paginatedBag.loadingExtra && (
        <div style={NOTICE_STYLE} data-testid="inventory-loading-extra">{uiText(lang, "Loading remaining inventory items...", "Đang tải thêm vật phẩm hành trang...", "正在加载其余行囊物品...")}</div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading live inventory...", "Đang tải hành trang...", "正在加载行囊...")}</div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">{formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}</div>
      )}

      {data !== null && (
        <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) 370px", gap: 10, flex: 1, minHeight: 0, overflow: "hidden" }}>
          <div className="ttd-v1-ground" style={{ overflowY: "auto", padding: 8, border: "1px solid var(--ttd-sepia-line)", borderRadius: 2, display: "flex", flexDirection: "column", gap: 10, minHeight: 0 }}>
            <InventoryKindGrid
              entries={stackedVisible}
              fullPool={fullPool}
              setBonuses={data.set_bonuses}
              slottedTalismanIds={slottedTalismanIds}
              reservedSealingIds={reservedSealingIds}
              natalInfo={natalInfo}
              searchMatchedIds={searchMatchedIds}
              selectedItemId={effectiveSelectedItemId}
              hasSearchFilter={foldedFilter.length > 0 || hiddenKinds.size > 0}
              lang={lang}
              onSelectItem={(it) => { setUserClosedDetail(false); setSelectedItemId(it.id); }}
            />

            {data.set_bonuses.length > 0 && (
              <section className="ttd-v1-inset" style={{ display: "flex", flexDirection: "column", gap: 6, padding: "8px 10px" }}>
                <div style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)", fontWeight: 700, textTransform: "uppercase", color: "var(--ttd-ink-dark)" }}>
                  <img src="/assets/icons/ui/badge_star_dao.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
                  {uiText(lang, "Set Bonuses", "Hiệu Ứng Bộ", "套装效果")}
                </div>
                <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
                <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                  {data.set_bonuses.map((bonus) => (
                    <div key={`${bonus.set_id}-${bonus.required_pieces}`} style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
                      <div style={{ display: "flex", flexDirection: "column", gap: 1, minWidth: 0 }}>
                        <span style={{ color: bonus.active ? "var(--ttd-delta-pos)" : "var(--ttd-ink-muted)", fontWeight: bonus.active ? 600 : 400 }}>
                          {bonus.set_name} ({bonus.worn_pieces}/{bonus.required_pieces})
                        </span>
                        {bonus.summary.length > 0 && <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{bonus.summary.join(" · ")}</span>}
                      </div>
                      <span style={{ ...PILL_BADGE_STYLE, borderColor: bonus.active ? "var(--ttd-delta-pos)" : "var(--ttd-parchment-border)" }}>
                        {bonus.active ? uiText(lang, "Active", "Kích hoạt", "已激活") : uiText(lang, "Partial", "Chưa đủ", "未齐")}
                      </span>
                    </div>
                  ))}
                </div>
              </section>
            )}
          </div>

          <div className="ttd-v1-ground" style={{ overflowY: "auto", padding: 8, border: "1px solid var(--ttd-sepia-line)", borderRadius: 2, display: "flex", flexDirection: "column", gap: 10, minHeight: 0 }}>
            {selectedItem !== null ? (
              <InventoryDetailPane
                item={selectedItem}
                slotSummary={slotSummary}
                ownedElements={ownedElements}
                isSlottedTalisman={slottedTalismanIds.has(selectedItem.id)}
                isPatternKnown={knownPatternIds.has((selectedItem.template_id ?? "").toLowerCase())}
                isBlueprintKnown={knownBlueprintIds.has((selectedItem.template_id ?? "").toLowerCase())}
                reservedSealing={selectedItem.reserved || reservedSealingIds.has(selectedItem.id)}
                natalInfo={
                  selectedItem.is_natal
                    ? {
                        seasons: selectedItem.natal_seasons ?? 0,
                        bonusPct: selectedItem.natal_bonus_pct ?? 0,
                        paused: selectedItem.natal_paused ?? !selectedItem.equipped,
                      }
                    : null
                }
                setBonuses={data.set_bonuses}
                wornItems={wornItems}
                {...(beastContext !== undefined ? { beastContext } : {})}
                focusYieldPct={talQuery.data?.focus_yield_pct ?? null}
                locked={locked}
                equippedComparison={comparisonTarget}
                lang={lang}
                busy={busyItemId === selectedItem.id}
                canPawn={localMarketId !== null}
                onAction={(it, act, tgt) => void runItemAction(it, act, tgt)}
                onCopyText={handleCopyItemText}
                onClose={() => { setUserClosedDetail(true); setSelectedItemId(null); }}
              />
            ) : (
              <section className="ttd-v1-inset" data-testid="inventory-detail-empty" style={{ padding: "12px 10px", fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", fontStyle: "italic", textAlign: "center" }}>
                {uiText(lang, "Select an item to inspect details and actions.", "Chọn một vật phẩm để xem chi tiết và thao tác.", "选择物品以查看详情与操作。")}
              </section>
            )}

            <InventoryEquipmentStrip
              items={fullPool}
              {...(playerQuery.data?.gear !== undefined ? { charGear: playerQuery.data.gear } : {})}
              slotSummary={slotSummary}
              setBonuses={data.set_bonuses}
              natalInfo={natalInfo}
              selectedItemId={effectiveSelectedItemId}
              lang={lang}
              locked={locked}
              busyItemId={busyItemId}
              onSelectItem={(it) => { setUserClosedDetail(false); setSelectedItemId(it.id); playUiCue("tab_switch"); }}
              onFilterCategory={(catId) => { setHiddenKinds(new Set(presentChips.filter((c) => c.id !== catId).map((c) => c.id))); playUiCue("tab_switch"); }}
              onUnequipSlot={(it) => void runItemAction(it, "unequip")}
            />
          </div>
        </div>
      )}

      <WindowHostFooter>
        <button type="button" className="ttd-v1-footer-btn" data-testid="btn-inv-footer-character" onClick={() => { playUiCue("button_click"); navigateToWindow("character"); }}>
          <img src="/assets/icons/ui/win_character.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
          {uiText(lang, "Character ›", "Nhân Vật ›", "人物 ›")}
        </button>
      </WindowHostFooter>
    </div>
  );
}

export default InventoryPanel;
