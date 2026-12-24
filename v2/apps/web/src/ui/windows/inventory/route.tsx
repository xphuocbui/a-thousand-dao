/**
 * Auto-registered `inventory` panel backed by live `ViewReq::Inventory`.
 *
 * Uses `<UncontrolledTextInput>` for Unikey/EVKey-safe Vietnamese search folded
 * through `TextNorm.fold()`, category filters, `ItemCardView` cards, set bonuses,
 * and live `EquipItem` / `UnequipItem` / `UseItem` commands.
 */

import { useState } from "react";
import type { InventoryView, ItemCardDto } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  ItemCardView,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  STAT_GRID_STYLE,
  SUBTLE_LABEL_STYLE,
  VirtualList,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatLt,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "inventory",
  surface: "panel",
  hotkey: "i",
  titleKey: "ui.inventory.title",
};

const CATEGORIES = [
  { id: "all", en: "All", vi: "Tất cả" },
  { id: "artifact", en: "Artifacts", vi: "Pháp bảo" },
  { id: "pill", en: "Pills", vi: "Đan dược" },
  { id: "material", en: "Materials", vi: "Nguyên liệu" },
  { id: "manual", en: "Manuals", vi: "Bí tịch" },
] as const;

function InventoryPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [foldedFilter, setFoldedFilter] = useState("");
  const [category, setCategory] = useState<string>("all");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyItemId, setBusyItemId] = useState<string | null>(null);

  const query = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    `inventory:${category}:${foldedFilter}`,
    {
      kind: "inventory",
      filter: foldedFilter.length > 0 ? foldedFilter : null,
      category: category === "all" ? null : category,
      offset: 0,
      limit: 200,
    },
  );

  const runItemAction = async (
    item: ItemCardDto,
    action: "equip" | "unequip" | "use",
  ): Promise<void> => {
    setBusyItemId(item.id);
    setCmdStatus(null);
    let result: WindowCommandResult;
    if (action === "equip") {
      result = await dispatchWindowCommand({
        kind: "equip_item",
        item_id: item.id,
        slot: item.equipped_slot,
      });
    } else if (action === "unequip") {
      result = await dispatchWindowCommand({
        kind: "unequip_item",
        slot: item.equipped_slot ?? "weapon",
      });
    } else {
      result = await dispatchWindowCommand({
        kind: "use_item",
        item_id: item.id,
        target_id: null,
      });
    }
    setBusyItemId(null);
    setCmdStatus(result);
    if (result.ok) {
      query.refetch();
    }
  };

  const data = query.data;

  const renderCard = (item: ItemCardDto) => {
    const disabled = busyItemId === item.id;
    return (
      <div key={item.id} style={{ paddingBottom: 6 }}>
        <ItemCardView
          item={item}
          lang={lang}
          actions={
            <>
              {item.equipped ? (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={disabled}
                  data-testid={`btn-unequip-${item.id}`}
                  onClick={() => void runItemAction(item, "unequip")}
                >
                  {uiText(lang, "Unequip", "Tháo")}
                </button>
              ) : (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={disabled}
                  data-testid={`btn-equip-${item.id}`}
                  onClick={() => void runItemAction(item, "equip")}
                >
                  {uiText(lang, "Equip", "Trang bị")}
                </button>
              )}
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={disabled}
                data-testid={`btn-use-${item.id}`}
                onClick={() => void runItemAction(item, "use")}
              >
                {uiText(lang, "Use", "Dùng")}
              </button>
            </>
          }
        />
      </div>
    );
  };

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-inventory">
      <WindowTooltipPortal />

      <section style={SECTION_STYLE}>
        <div style={{ display: "flex", gap: 6, alignItems: "center" }}>
          <UncontrolledTextInput
            id="inventory-search-input"
            className="ttd-input"
            type="search"
            ariaLabel={uiText(lang, "Search inventory", "Tìm kiếm hành trang")}
            placeholder={uiText(
              lang,
              "Search items (Vietnamese safe)...",
              "Tìm vật phẩm (hỗ trợ Tiếng Việt)...",
            )}
            debounceMs={80}
            onDebouncedChange={(_raw, folded) => setFoldedFilter(folded)}
          />
        </div>
        <div style={FILTER_ROW_STYLE}>
          {CATEGORIES.map((cat) => (
            <button
              key={cat.id}
              type="button"
              className={`ttd-btn ttd-btn-compact ${category === cat.id ? "ttd-btn-active" : ""}`}
              data-testid={`inventory-cat-${cat.id}`}
              onClick={() => setCategory(cat.id)}
            >
              {uiText(lang, cat.en, cat.vi)}
            </button>
          ))}
        </div>
      </section>

      {cmdStatus !== null && (
        <div
          style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={cmdStatus.ok ? "status" : "alert"}
          data-testid="inventory-command-status"
        >
          {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
          {cmdStatus.message}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Loading live inventory...", "Đang tải hành trang...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {query.error}
        </div>
      )}

      {data !== null && (
        <>
          <div style={STAT_GRID_STYLE}>
            <div style={KPI_BOX_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Matching Items", "Số vật phẩm")}</span>
              <span style={KPI_VALUE_STYLE} data-testid="inventory-total">
                {data.total}
              </span>
            </div>
            <div style={KPI_BOX_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Balance", "Linh thạch")}</span>
              <span style={KPI_VALUE_STYLE}>{formatLt(data.balance_lt)}</span>
            </div>
            <div style={KPI_BOX_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Pills", "Đan dược")}</span>
              <span style={KPI_VALUE_STYLE}>{data.pill_count}</span>
            </div>
            <div style={KPI_BOX_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Materials", "Nguyên liệu")}</span>
              <span style={KPI_VALUE_STYLE}>{data.material_count}</span>
            </div>
          </div>

          {data.set_bonuses.length > 0 && (
            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Set Bonuses", "Hiệu Ứng Bộ")}</span>
              </h3>
              <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                {data.set_bonuses.map((bonus) => (
                  <div
                    key={`${bonus.set_id}-${bonus.required_pieces}`}
                    style={{
                      display: "flex",
                      justifyContent: "space-between",
                      alignItems: "center",
                      gap: 6,
                      fontSize: "var(--ttd-text-compact)",
                    }}
                  >
                    <span style={{ color: bonus.active ? "var(--ttd-jade)" : "var(--ttd-bone-muted)" }}>
                      {bonus.set_name} ({bonus.worn_pieces}/{bonus.required_pieces})
                    </span>
                    <span style={PILL_BADGE_STYLE}>
                      {bonus.active
                        ? uiText(lang, "Active", "Kích hoạt")
                        : uiText(lang, "Partial", "Chưa đủ")}
                    </span>
                  </div>
                ))}
              </div>
            </section>
          )}

          {data.items.length > 30 ? (
            <VirtualList
              items={data.items}
              estimateSize={128}
              height={400}
              getItemKey={(it) => it.id}
              renderItem={(it) => renderCard(it)}
              testId="inventory-virtual-list"
              emptyState={uiText(lang, "No matching items.", "Không có vật phẩm phù hợp.")}
            />
          ) : data.items.length === 0 ? (
            <div style={NOTICE_STYLE} data-testid="inventory-empty">
              {uiText(lang, "No items match your search.", "Không tìm thấy vật phẩm phù hợp.")}
            </div>
          ) : (
            <div style={LIST_STACK_STYLE} data-testid="inventory-list">
              {data.items.map((item) => renderCard(item))}
            </div>
          )}
        </>
      )}
    </div>
  );
}

export default InventoryPanel;
