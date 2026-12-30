/**
 * Extracted Market dark R-3 tab strip, recessed Search + dark-wood Sort controls,
 * and dark carved Category chips (`V12` `MKT-06` + `MKT-07`).
 *
 * Keeps `market/route.tsx` strictly `<= 600` LOC with zero raw `#hex` literals.
 */

import { playUiCue } from "../../../audio/ui_cues.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import type { UiLang } from "../../components/index.js";
import {
  trMarket,
  type MarketCategoryFilter,
  type MarketSortMode,
  type MarketTabId,
} from "./market_helpers.js";
import { MarketCategoryPills } from "./MarketListPane.js";

export interface MarketTabDescriptor {
  readonly id: MarketTabId;
  readonly label: string;
  readonly icon: string;
}

export interface MarketFilterChromeProps {
  readonly tabs: readonly MarketTabDescriptor[];
  readonly activeTab: MarketTabId;
  readonly onSelectTab: (tab: MarketTabId) => void;
  readonly showFilters: boolean;
  readonly rawSearch: string;
  readonly onSearchChange: (raw: string, folded: string) => void;
  readonly sortMode: MarketSortMode;
  readonly onSortChange: (next: MarketSortMode) => void;
  readonly catFilter: MarketCategoryFilter;
  readonly onCatChange: (next: MarketCategoryFilter) => void;
  readonly presentCategories?: ReadonlySet<MarketCategoryFilter>;
  readonly categoryCounts?: ReadonlyMap<MarketCategoryFilter, number>;
  readonly canAffordOnly?: boolean;
  readonly canAffordCount?: number;
  readonly onToggleCanAfford?: () => void;
  readonly lang: UiLang;
}

/** R-3 dark mahogany tabs + recessed Search + `"Sort:"` wood `<select>` + wood Category chips. */
export function MarketFilterChrome({
  tabs,
  activeTab,
  onSelectTab,
  showFilters,
  rawSearch,
  onSearchChange,
  sortMode,
  onSortChange,
  catFilter,
  onCatChange,
  presentCategories,
  categoryCounts,
  canAffordOnly = false,
  canAffordCount,
  onToggleCanAfford,
  lang,
}: MarketFilterChromeProps) {
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
      <div
        role="tablist"
        aria-label={trMarket(lang, "Market sections", "Mục phường thị", "坊市分页")}
        className="ttd-tab-bar"
        style={{ gap: 4 }}
      >
        {tabs.map((tab) => {
          const active = activeTab === tab.id;
          return (
            <button
              key={tab.id}
              type="button"
              role="tab"
              aria-selected={active}
              onClick={() => {
                playUiCue("tab_switch");
                onSelectTab(tab.id);
              }}
              data-testid={`market-tab-${tab.id}`}
              className={active ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"}
              style={{ flex: 1, minHeight: 28, padding: "2px 6px", fontSize: "var(--ttd-text-small)" }}
            >
              <img src={tab.icon} alt="" width={16} height={16} style={{ objectFit: "contain" }} />
              {tab.label}
            </button>
          );
        })}
      </div>

      {showFilters && (
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
            <div style={{ flex: 1, minWidth: 0 }}>
              <UncontrolledTextInput
                id="market-search-input"
                className="ttd-input"
                type="search"
                defaultValue={rawSearch}
                ariaLabel={trMarket(lang, "Search market items", "Tìm vật phẩm phường thị", "搜索坊市货品")}
                placeholder={trMarket(lang, "Search items... (Ctrl+F)", "Tìm vật phẩm... (Ctrl+F)", "搜索物品... (Ctrl+F)")}
                debounceMs={80}
                onDebouncedChange={onSearchChange}
              />
            </div>

            <label
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 6,
                flexShrink: 0,
                fontSize: "var(--ttd-text-small)",
                color: "var(--ttd-ink-dark)",
                fontWeight: 600,
              }}
            >
              <span>{trMarket(lang, "Sort:", "Sắp xếp:", "排序：")}</span>
              <select
                aria-label={trMarket(lang, "Sort order", "Sắp xếp", "排序")}
                value={sortMode}
                onChange={(e) => onSortChange(e.target.value as MarketSortMode)}
                style={{
                  minWidth: 126,
                  height: 28,
                  padding: "2px 8px",
                  borderRadius: 2,
                  border: "1px solid var(--ttd-brass-dim)",
                  backgroundColor: "var(--ttd-lacquer-bg)",
                  color: "var(--ttd-gold-text)",
                  fontFamily: "var(--ttd-font-body)",
                  fontSize: "var(--ttd-text-small)",
                  fontWeight: 600,
                  cursor: "pointer",
                }}
              >
                <option value="default">{trMarket(lang, "Default", "Mặc định", "默认")}</option>
                <option value="delta_desc">{trMarket(lang, "Spread ↓", "Biến động ↓", "价差 ↓")}</option>
                <option value="price_asc">{trMarket(lang, "Price ↑", "Giá ↑", "价格 ↑")}</option>
                <option value="price_desc">{trMarket(lang, "Price ↓", "Giá ↓", "价格 ↓")}</option>
                <option value="stock_desc">{trMarket(lang, "Stock ↓", "Tồn kho ↓", "库存 ↓")}</option>
              </select>
            </label>
          </div>

          <div style={{ display: "flex", alignItems: "center", gap: 4, flexWrap: "wrap" }}>
            <MarketCategoryPills
              catFilter={catFilter}
              onChange={onCatChange}
              {...(presentCategories !== undefined ? { presentCategories } : {})}
              {...(categoryCounts !== undefined ? { categoryCounts } : {})}
              lang={lang}
            />
            {activeTab === "buy" && onToggleCanAfford !== undefined && (
              <button
                type="button"
                aria-pressed={canAffordOnly}
                data-testid="market-filter-can-afford"
                className="ttd-wood-btn"
                onClick={onToggleCanAfford}
                style={{
                  minHeight: 26,
                  padding: "2px 7px",
                  fontSize: "var(--ttd-text-xs)",
                  backgroundColor: canAffordOnly ? "var(--ttd-lacquer-hover)" : "var(--ttd-lacquer-bg)",
                  border: canAffordOnly ? "2px solid var(--ttd-jade)" : "1px solid var(--ttd-brass-dim)",
                  color: canAffordOnly ? "var(--ttd-gold-tab)" : "var(--ttd-gold-text)",
                  whiteSpace: "nowrap",
                }}
              >
                <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
                {trMarket(lang, "Can Afford", "Đủ tiền", "买得起")}
                {canAffordCount !== undefined ? ` (${canAffordCount})` : ""}
              </button>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
