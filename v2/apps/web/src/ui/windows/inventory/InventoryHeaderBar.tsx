/**
 * Sticky v1-faithful Inventory header strip, search/sort bar, and multi-toggle
 * hide/show kind chips split from `route.tsx` (`<= 550` LOC).
 */

import type { RefObject } from "react";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { InlineSymbol, formatLt, uiText, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { InventoryCategoryTab, InventorySortMode } from "./inventory_helpers.js";
import type { InventorySlotSummary } from "./inventory_slots.js";

export interface InventoryHeaderBarProps {
  readonly balanceLt: number | null;
  readonly totalItems: number;
  readonly pillsAndHerbsCount: number;
  readonly slotSummary: InventorySlotSummary;
  readonly searchInputRef: RefObject<HTMLInputElement | null>;
  readonly searchMatchCount: number | null;
  readonly visiblePoolCount: number;
  readonly hideNonMatches: boolean;
  readonly sortMode: InventorySortMode;
  readonly presentChips: readonly InventoryCategoryTab[];
  readonly hiddenKinds: ReadonlySet<string>;
  readonly lang: UiLang;
  readonly onSearchChange: (folded: string) => void;
  readonly onToggleHideNonMatches: () => void;
  readonly onChangeSortMode: (mode: InventorySortMode) => void;
  readonly onShowAllChips: () => void;
  readonly onToggleChip: (chipId: string) => void;
}

/** Sticky Inventory header with slot usage, consigned count, unslotted badge, search, sort, and multi-toggle chips. */
export function InventoryHeaderBar({
  balanceLt,
  totalItems,
  pillsAndHerbsCount,
  slotSummary,
  searchInputRef,
  searchMatchCount,
  visiblePoolCount,
  hideNonMatches,
  sortMode,
  presentChips,
  hiddenKinds,
  lang,
  onSearchChange,
  onToggleHideNonMatches,
  onChangeSortMode,
  onShowAllChips,
  onToggleChip,
}: InventoryHeaderBarProps) {
  const unslottedBadgeTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:inv:header_unslotted",
    inlineFallback: buildInlineTooltip(
      "ui:inv:header_unslotted",
      uiText(lang, "Unslotted Gear", "Trang bị vượt ô", "未入槽法宝"),
      uiText(
        lang,
        "Equipped pieces beyond your extra slot limit add nothing until a slot is freed.",
        "Các món đang mang vượt trần ô phụ không cộng chỉ số cho đến khi tháo bớt.",
        "超出副槽上限的已装备法宝不提供加成。",
      ),
    ),
    placement: "bottom-left",
  });

  const allShown = hiddenKinds.size === 0;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6, flexShrink: 0 }}>
      {balanceLt !== null && (
        <div
          data-testid="inventory-header-summary"
          style={{
            display: "flex",
            alignItems: "center",
            flexWrap: "wrap",
            gap: 8,
            fontSize: "var(--ttd-text-compact)",
            color: "var(--ttd-ink-dark)",
            fontVariantNumeric: "tabular-nums",
          }}
        >
          <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontWeight: 600 }}>
            <img src="/assets/icons/hud/res_linh_thach.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
            {uiText(lang, "Spirit Stones", "Linh Thạch", "灵石")} {formatLt(balanceLt, lang)}
          </span>
          <span aria-hidden="true" style={{ color: "var(--ttd-ink-muted)" }}>·</span>
          <span data-testid="inventory-gear-slots" style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
            <img src="/assets/icons/ui/win_inventory.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
            {uiText(
              lang,
              `Gear ${slotSummary.baseUsed}/${slotSummary.baseTotal} base · ${slotSummary.extraUsed}/${slotSummary.extraLimit} extra`,
              `Trang bị ${slotSummary.baseUsed}/${slotSummary.baseTotal} chính · ${slotSummary.extraUsed}/${slotSummary.extraLimit} phụ`,
              `装备 ${slotSummary.baseUsed}/${slotSummary.baseTotal} 主 · ${slotSummary.extraUsed}/${slotSummary.extraLimit} 副`,
            )}
          </span>
          {slotSummary.consignedCount > 0 && (
            <>
              <span aria-hidden="true" style={{ color: "var(--ttd-ink-muted)" }}>·</span>
              <span data-testid="inventory-consigned-count">
                {uiText(lang, `Consigned: ${slotSummary.consignedCount} (0 wt)`, `Ký gửi: ${slotSummary.consignedCount} (0 wt)`, `寄售：${slotSummary.consignedCount}（0重）`)}
              </span>
            </>
          )}
          {slotSummary.unslottedCount > 0 && (
            <span
              data-testid="inventory-unslotted-badge"
              {...unslottedBadgeTip}
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 4,
                padding: "1px 6px",
                borderRadius: 2,
                border: "1px solid var(--ttd-brass-bright)",
                backgroundColor: "var(--ttd-crimson-lacquer)",
                color: "var(--ttd-gold-tab)",
                fontSize: "var(--ttd-text-xs)",
                fontWeight: 700,
              }}
            >
              <InlineSymbol id="badge_combat_jian" size={14} />
              {uiText(lang, `${slotSummary.unslottedCount} unslotted`, `${slotSummary.unslottedCount} vượt ô`, `${slotSummary.unslottedCount} 未入槽`)}
            </span>
          )}
          <span aria-hidden="true" style={{ color: "var(--ttd-ink-muted)" }}>·</span>
          <span data-testid="inventory-total">
            {totalItems} {uiText(lang, "items", "món", "件")}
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

      <div style={{ display: "flex", gap: 6, alignItems: "center", flexWrap: "wrap" }}>
        <UncontrolledTextInput
          id="inventory-search-input"
          inputRef={searchInputRef}
          className="ttd-input"
          type="search"
          ariaLabel={uiText(lang, "Search inventory", "Tìm kiếm hành trang", "搜索行囊")}
          placeholder={uiText(lang, "Search items... (Ctrl+F)", "Tìm vật phẩm... (Ctrl+F)", "搜索物品... (Ctrl+F)")}
          debounceMs={80}
          onDebouncedChange={(_raw, folded) => onSearchChange(folded)}
        />
        {searchMatchCount !== null && (
          <>
            <span
              data-testid="inventory-match-count"
              style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", whiteSpace: "nowrap", fontVariantNumeric: "tabular-nums" }}
            >
              {searchMatchCount} / {visiblePoolCount} {uiText(lang, "match", "khớp", "匹配")}
            </span>
            <button
              type="button"
              className="ttd-wood-btn"
              aria-pressed={hideNonMatches}
              data-testid="btn-inv-toggle-hide-nonmatch"
              style={{ padding: "2px 7px", fontSize: "var(--ttd-text-xs)" }}
              onClick={onToggleHideNonMatches}
            >
              {hideNonMatches ? uiText(lang, "Hiding", "Đang ẩn", "仅看匹配") : uiText(lang, "Dimming", "Đang mờ", "淡化未匹配")}
            </button>
          </>
        )}
        <label style={{ display: "inline-flex", alignItems: "center", gap: 5, flexShrink: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
          <span>{uiText(lang, "Sort:", "Xếp:", "排序：")}</span>
          <select
            className="ttd-wood-btn"
            aria-label={uiText(lang, "Sort items", "Sắp xếp vật phẩm", "排序物品")}
            data-testid="inventory-sort-select"
            value={sortMode}
            onChange={(ev) => {
              onChangeSortMode(ev.target.value as InventorySortMode);
              playUiCue("tab_switch");
            }}
            style={{ minWidth: 112, textAlign: "left", paddingRight: 18 }}
          >
            <option value="default">{uiText(lang, "Default", "Mặc định", "默认")}</option>
            <option value="rarity">{uiText(lang, "Rarity", "Phẩm chất", "品阶")}</option>
            <option value="tier">{uiText(lang, "Tier", "Cấp bậc", "阶位")}</option>
            <option value="value">{uiText(lang, "Value", "Giá trị", "价值")}</option>
            <option value="weight">{uiText(lang, "Weight", "Trọng lượng", "负重")}</option>
            <option value="grade">{uiText(lang, "Grade", "Bậc", "等级")}</option>
            <option value="name">{uiText(lang, "Name", "Tên", "名称")}</option>
          </select>
        </label>
      </div>

      <div className="ttd-tab-bar" role="group" aria-label={uiText(lang, "Inventory categories", "Nhóm vật phẩm", "行囊分类")}>
        {presentChips.length > 1 && (
          <button
            type="button"
            aria-pressed={allShown}
            className={allShown ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"}
            data-testid="inventory-cat-all"
            onClick={onShowAllChips}
          >
            <img src="/assets/icons/ui/win_inventory.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
            {uiText(lang, "All", "Tất cả", "全部")}
          </button>
        )}
        {presentChips.map((chip) => {
          const shown = !hiddenKinds.has(chip.id);
          const activeStyle = shown && (!allShown || presentChips.length <= 1);
          return (
            <button
              key={chip.id}
              type="button"
              aria-pressed={shown}
              className={activeStyle ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"}
              data-testid={`inventory-cat-${chip.id}`}
              style={{ opacity: shown ? 1 : 0.58 }}
              onClick={() => onToggleChip(chip.id)}
            >
              <img src={chip.iconUrl} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, chip.en, chip.vi, chip.zh)}
            </button>
          );
        })}
      </div>
    </div>
  );
}
