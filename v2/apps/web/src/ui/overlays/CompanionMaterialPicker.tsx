/**
 * Auto-registered `material_picker` reusable selector modal (`zLayer: "modal"`).
 *
 * Searches live `ViewReq::Inventory` items/materials (rendered with `ItemCardView`)
 * or live `ViewReq::CharacterFinder` companions using Vietnamese-safe `<UncontrolledTextInput>`.
 */

import { useState, type CSSProperties } from "react";
import type { CharacterFinderView, InventoryView, ItemCardDto } from "@ttd/bridge-types";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  FILTER_ROW_STYLE,
  ItemCardView,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  PlaceholderArt,
  VirtualList,
  WindowTooltipPortal,
  formatRealm,
  uiText,
  useWindowLocale,
  useWindowQuery,
} from "../components/index.js";

export const overlay: OverlayMeta = {
  id: "material_picker",
  zLayer: "modal",
};

export interface MaterialPickerPayload {
  readonly mode?: "item" | "material" | "companion";
  readonly title?: string;
  readonly initialCategory?: string;
  readonly onSelect?: (selectedId: string, label: string) => void;
}

const BACKDROP_STYLE: CSSProperties = {
  position: "fixed",
  inset: 0,
  backgroundColor: "var(--ttd-backdrop)",
  display: "flex",
  alignItems: "center",
  justifyContent: "center",
  zIndex: 85,
  pointerEvents: "auto",
};

const MODAL_STYLE: CSSProperties = {
  width: 580,
  maxWidth: "calc(100vw - 24px)",
  maxHeight: "calc(100vh - 48px)",
  display: "flex",
  flexDirection: "column",
  gap: 10,
  padding: "14px 16px",
  overflowY: "auto",
};

const ITEM_CATEGORIES = [
  { id: "all", en: "All", vi: "Tất cả" },
  { id: "material", en: "Materials", vi: "Nguyên liệu" },
  { id: "pill", en: "Pills", vi: "Đan dược" },
  { id: "artifact", en: "Artifacts", vi: "Pháp bảo" },
  { id: "manual", en: "Manuals", vi: "Bí tịch" },
] as const;

function parsePayload(raw: unknown): MaterialPickerPayload {
  if (typeof raw !== "object" || raw === null) {
    return {};
  }
  const obj = raw as Record<string, unknown>;
  const mode =
    obj["mode"] === "companion" || obj["mode"] === "material" || obj["mode"] === "item"
      ? obj["mode"]
      : undefined;
  const title = typeof obj["title"] === "string" ? obj["title"] : undefined;
  const initialCategory = typeof obj["initialCategory"] === "string" ? obj["initialCategory"] : undefined;
  const onSelect =
    typeof obj["onSelect"] === "function"
      ? (obj["onSelect"] as (id: string, label: string) => void)
      : undefined;
  return {
    ...(mode !== undefined ? { mode } : {}),
    ...(title !== undefined ? { title } : {}),
    ...(initialCategory !== undefined ? { initialCategory } : {}),
    ...(onSelect !== undefined ? { onSelect } : {}),
  };
}

function CompanionMaterialPicker({ payload, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const cfg = parsePayload(payload);
  const [mode, setMode] = useState<"item" | "companion">(
    cfg.mode === "companion" ? "companion" : "item",
  );
  const [category, setCategory] = useState<string>(
    cfg.initialCategory ?? (cfg.mode === "material" ? "material" : "all"),
  );
  const [foldedSearch, setFoldedSearch] = useState("");
  const [lastPicked, setLastPicked] = useState<string | null>(null);

  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    `picker_inv:${category}:${foldedSearch}`,
    {
      kind: "inventory",
      filter: foldedSearch.length > 0 ? foldedSearch : null,
      category: category === "all" ? null : category,
      offset: 0,
      limit: 120,
    },
    mode === "item",
  );

  const charQuery = useWindowQuery<CharacterFinderView & { readonly kind: "character_finder" }>(
    `picker_chars:${foldedSearch}`,
    {
      kind: "character_finder",
      query: foldedSearch,
      realm_filter: null,
      sect_filter: null,
      alive_only: true,
      offset: 0,
      limit: 80,
    },
    mode === "companion",
  );

  const handleChoose = (id: string, label: string): void => {
    setLastPicked(`${label} (${id})`);
    if (cfg.onSelect !== undefined) {
      cfg.onSelect(id, label);
      onClose();
    }
  };

  const renderItemCard = (item: ItemCardDto) => (
    <div key={item.id} style={{ paddingBottom: 6 }}>
      <ItemCardView
        item={item}
        lang={lang}
        actions={
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            data-testid={`btn-pick-item-${item.id}`}
            onClick={() => handleChoose(item.id, item.name)}
          >
            {uiText(lang, "Select", "Chọn")}
          </button>
        }
      />
    </div>
  );

  return (
    <div style={BACKDROP_STYLE} role="presentation" onClick={onClose} data-testid="overlay-material_picker-backdrop">
      <WindowTooltipPortal />
      <div
        className="ttd-panel"
        style={MODAL_STYLE}
        role="dialog"
        aria-modal="true"
        aria-label={cfg.title ?? uiText(lang, "Select Material / Companion", "Chọn Nguyên Liệu / Đồng Hành")}
        data-testid="overlay-material_picker"
        onClick={(ev) => ev.stopPropagation()}
      >
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
          <h2
            style={{
              margin: 0,
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-heading)",
              color: "var(--ttd-brass)",
            }}
          >
            {cfg.title ?? uiText(lang, "Material & Companion Picker", "Chọn Nguyên Liệu & Đồng Hành")}
          </h2>
          <button type="button" className="ttd-btn ttd-btn-compact" onClick={onClose} data-testid="btn-picker-close">
            ✕
          </button>
        </div>

        <div style={FILTER_ROW_STYLE}>
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${mode === "item" ? "ttd-btn-active" : ""}`}
            data-testid="picker-mode-item"
            onClick={() => setMode("item")}
          >
            {uiText(lang, "Items / Materials", "Vật Phẩm / Nguyên Liệu")}
          </button>
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${mode === "companion" ? "ttd-btn-active" : ""}`}
            data-testid="picker-mode-companion"
            onClick={() => setMode("companion")}
          >
            {uiText(lang, "Companions", "Đồng Hành")}
          </button>
        </div>

        <UncontrolledTextInput
          id="material-picker-search"
          type="search"
          className="ttd-input"
          ariaLabel={uiText(lang, "Search picker entries", "Tìm kiếm mục chọn")}
          placeholder={uiText(
            lang,
            "Filter by name (Vietnamese safe)...",
            "Lọc theo tên (hỗ trợ Tiếng Việt)...",
          )}
          debounceMs={80}
          onDebouncedChange={(_raw, folded) => setFoldedSearch(folded)}
        />

        {lastPicked !== null && (
          <div style={NOTICE_STYLE} data-testid="picker-selected-notice">
            {uiText(lang, "Selected:", "Đã chọn:")} {lastPicked}
          </div>
        )}

        {mode === "item" && (
          <>
            <div style={FILTER_ROW_STYLE}>
              {ITEM_CATEGORIES.map((cat) => (
                <button
                  key={cat.id}
                  type="button"
                  className={`ttd-btn ttd-btn-compact ${category === cat.id ? "ttd-btn-active" : ""}`}
                  onClick={() => setCategory(cat.id)}
                >
                  {uiText(lang, cat.en, cat.vi)}
                </button>
              ))}
            </div>
            {invQuery.loading && invQuery.data === null && (
              <div style={NOTICE_STYLE}>
                {uiText(lang, "Loading inventory...", "Đang tải hành trang...")}
              </div>
            )}
            {invQuery.error !== null && (
              <div style={ERROR_NOTICE_STYLE} role="alert">{invQuery.error}</div>
            )}
            {invQuery.data !== null && (
              invQuery.data.items.length > 20 ? (
                <VirtualList
                  items={invQuery.data.items}
                  estimateSize={128}
                  height={320}
                  getItemKey={(it) => it.id}
                  renderItem={(it) => renderItemCard(it)}
                  testId="picker-items-virtual"
                  emptyState={uiText(lang, "No matching items.", "Không có vật phẩm phù hợp.")}
                />
              ) : invQuery.data.items.length === 0 ? (
                <div style={NOTICE_STYLE}>
                  {uiText(lang, "No items match this filter.", "Không có vật phẩm phù hợp.")}
                </div>
              ) : (
                <div style={{ ...LIST_STACK_STYLE, maxHeight: 340, overflowY: "auto" }}>
                  {invQuery.data.items.map((it) => renderItemCard(it))}
                </div>
              )
            )}
          </>
        )}

        {mode === "companion" && (
          <>
            {charQuery.loading && charQuery.data === null && (
              <div style={NOTICE_STYLE}>
                {uiText(lang, "Loading cultivators...", "Đang tải danh lục tu sĩ...")}
              </div>
            )}
            {charQuery.error !== null && (
              <div style={ERROR_NOTICE_STYLE} role="alert">{charQuery.error}</div>
            )}
            {charQuery.data !== null && (
              <VirtualList
                items={charQuery.data.rows}
                estimateSize={52}
                height={320}
                getItemKey={(r) => r.person_id}
                emptyState={uiText(lang, "No matching cultivators.", "Không tìm thấy tu sĩ phù hợp.")}
                testId="picker-companions-virtual"
                renderItem={(row) => (
                  <div
                    style={{
                      display: "flex",
                      alignItems: "center",
                      gap: 8,
                      padding: "6px 8px",
                      borderBottom: "1px solid var(--ttd-tile-edge)",
                      fontSize: "var(--ttd-text-compact)",
                    }}
                  >
                    <PlaceholderArt width={32} height={32} label="NPC" />
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <EntityLink entityKey={row.person_id} label={row.name} targetKind="character" />
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                        {formatRealm(row.realm_index, lang)} {row.sect_name !== null ? `· ${row.sect_name}` : ""}
                      </div>
                    </div>
                    <span style={PILL_BADGE_STYLE}>{row.person_id}</span>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact ttd-btn-commit"
                      onClick={() => handleChoose(row.person_id, row.name)}
                    >
                      {uiText(lang, "Select", "Chọn")}
                    </button>
                  </div>
                )}
              />
            )}
          </>
        )}
      </div>
    </div>
  );
}

export default CompanionMaterialPicker;
