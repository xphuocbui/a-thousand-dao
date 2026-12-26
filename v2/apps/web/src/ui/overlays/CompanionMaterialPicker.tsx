/**
 * Auto-registered `material_picker` reusable selector modal (`zLayer: "modal"`).
 *
 * Upgraded to Song-Ming warm parchment with real painted icons & portraits:
 * - Items / materials via `ItemCardView` (painted `resolveItemIcon` + rarity ribbon)
 * - Companions via `resolvePortraitUrl` (hydrated from `portraits.json`, realm ring)
 * Uses strictly painted art and CSS theme variables.
 */

import { useEffect, useRef, useState, type CSSProperties } from "react";
import type { CharacterFinderView, InventoryView, ItemCardDto } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { useModalFocusTrap } from "./modal_focus.js";
import {
  getCachedPortraitManifest,
  loadPortraitManifest,
  realmFrameOrnamentUrl,
  type PortraitManifest,
} from "../windows/character/portrait_resolver.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  FILTER_ROW_STYLE,
  ItemCardView,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  VirtualList,
  formatRealm,
  realmApertureInsetStyle,
  resolvePortraitUrl,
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
  padding: 12,
  zIndex: "var(--ttd-z-companion-picker)",
  pointerEvents: "auto",
};

const FRAME_STYLE: CSSProperties = {
  position: "relative",
  width: 600,
  maxWidth: "calc(100vw - 24px)",
  maxHeight: "calc(100vh - 42px)",
  display: "flex",
  flexDirection: "column",
  borderRadius: 5,
  border: "2px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  boxShadow: "0 16px 38px var(--ttd-shadow)",
  overflow: "hidden",
};

const ITEM_CATEGORIES = [
  { id: "all", en: "All", vi: "Tất cả", zh: "全部", icon: "/assets/icons/ui/win_inventory.png" },
  { id: "material", en: "Materials", vi: "Nguyên liệu", zh: "材料", icon: "/assets/icons/items/material_tinh_thiet.png" },
  { id: "herb", en: "Herbs", vi: "Linh thảo", zh: "灵草", icon: "/assets/icons/items/herb_ngung_khi_thao.png" },
  { id: "pill", en: "Pills", vi: "Đan dược", zh: "丹药", icon: "/assets/icons/items/pill_tu_khi_dan.png" },
  { id: "talisman", en: "Talismans", vi: "Phù lục", zh: "符箓", icon: "/assets/icons/items/talisman_hoa_cau.png" },
  { id: "artifact", en: "Artifacts", vi: "Pháp bảo", zh: "法宝", icon: "/assets/icons/items/artifact_phi_kiem.png" },
  { id: "manual", en: "Manuals", vi: "Bí tịch", zh: "功法", icon: "/assets/icons/items/diagram_manual.png" },
] as const;

function parsePayload(raw: unknown): MaterialPickerPayload {
  if (typeof raw !== "object" || raw === null) return {};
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
  const dialogRef = useRef<HTMLDivElement | null>(null);
  const searchInputRef = useRef<HTMLInputElement | null>(null);
  useModalFocusTrap(dialogRef);
  const cfg = parsePayload(payload);
  const [mode, setMode] = useState<"item" | "companion">(
    cfg.mode === "companion" ? "companion" : "item",
  );
  const [category, setCategory] = useState<string>(
    cfg.initialCategory ?? (cfg.mode === "material" ? "material" : "all"),
  );
  const [foldedSearch, setFoldedSearch] = useState("");
  const [lastPicked, setLastPicked] = useState<string | null>(null);
  const [manifest, setManifest] = useState<PortraitManifest | null>(() => getCachedPortraitManifest());
  const [failedUrls, setFailedUrls] = useState<ReadonlySet<string>>(() => new Set());

  // Reset search DOM value, state, selection, and mode/category whenever picker opens with a new payload (`RC608-P2-15`).
  useEffect(() => {
    setMode(cfg.mode === "companion" ? "companion" : "item");
    setCategory(cfg.initialCategory ?? (cfg.mode === "material" ? "material" : "all"));
    setFoldedSearch("");
    setLastPicked(null);
    if (searchInputRef.current !== null) {
      searchInputRef.current.value = "";
    }
  }, [payload, cfg.initialCategory, cfg.mode]);

  useEffect(() => {
    if (manifest !== null) return undefined;
    let cancelled = false;
    void loadPortraitManifest().then((loaded) => {
      if (!cancelled && loaded !== null) setManifest(loaded);
    });
    return () => {
      cancelled = true;
    };
  }, [manifest]);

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
    playUiCue("button_click");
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
            {uiText(lang, "Select", "Chọn", "选择")}
          </button>
        }
      />
    </div>
  );

  return (
    <div style={BACKDROP_STYLE} role="presentation" onClick={onClose} data-testid="overlay-material_picker-backdrop">
      <div
        ref={dialogRef}
        className="ttd-kit-card-framed"
        style={FRAME_STYLE}
        role="dialog"
        aria-modal="true"
        aria-label={cfg.title ?? uiText(lang, "Select Material / Companion", "Chọn Nguyên Liệu / Đồng Hành", "选择材料 / 同伴")}
        data-testid="overlay-material_picker"
        onClick={(ev) => ev.stopPropagation()}
      >
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tl" />
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tr" />

        <div className="ttd-window-header" style={{ padding: "8px 12px" }}>
          <img
            src={mode === "companion" ? "/assets/icons/ui/bubble_people.png" : "/assets/icons/ui/win_inventory.png"}
            alt=""
            width={22}
            height={22}
            style={{ objectFit: "contain" }}
          />
          <h2
            style={{
              flex: 1,
              margin: 0,
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-heading)",
              color: "var(--ttd-gold-text)",
            }}
          >
            {cfg.title ?? uiText(lang, "Material & Companion Picker", "Chọn Nguyên Liệu & Đồng Hành", "材料与同伴选择器")}
          </h2>
          <button type="button" className="ttd-chrome-btn" onClick={onClose} aria-label={uiText(lang, "Close", "Đóng", "关闭")} data-testid="btn-picker-close">
            ×
          </button>
        </div>

        <div className="ttd-parchment-window" style={{ padding: "10px 14px 14px", display: "flex", flexDirection: "column", gap: 8, overflowY: "auto" }}>
          <div style={FILTER_ROW_STYLE}>
            <button
              type="button"
              aria-pressed={mode === "item"}
              className={`ttd-btn ttd-btn-compact ${mode === "item" ? "ttd-btn-active" : ""}`}
              data-testid="picker-mode-item"
              style={{ display: "inline-flex", alignItems: "center", gap: 5 }}
              onClick={() => {
                playUiCue("tab_switch");
                setMode("item");
              }}
            >
              <img src="/assets/icons/ui/win_inventory.png" alt="" width={14} height={14} />
              {uiText(lang, "Items / Materials", "Vật Phẩm / Nguyên Liệu", "物品 / 材料")}
            </button>
            <button
              type="button"
              aria-pressed={mode === "companion"}
              className={`ttd-btn ttd-btn-compact ${mode === "companion" ? "ttd-btn-active" : ""}`}
              data-testid="picker-mode-companion"
              style={{ display: "inline-flex", alignItems: "center", gap: 5 }}
              onClick={() => {
                playUiCue("tab_switch");
                setMode("companion");
              }}
            >
              <img src="/assets/icons/ui/bubble_people.png" alt="" width={14} height={14} />
              {uiText(lang, "Companions", "Đồng Hành", "亲友")}
            </button>
          </div>

          <UncontrolledTextInput
            id="material-picker-search"
            inputRef={searchInputRef}
            type="search"
            className="ttd-input"
            ariaLabel={uiText(lang, "Search picker entries", "Tìm kiếm mục chọn", "搜索选项")}
            placeholder={uiText(lang, "Filter by name...", "Lọc theo tên...", "按名称筛选...")}
            debounceMs={80}
            onDebouncedChange={(_raw, folded) => setFoldedSearch(folded)}
          />

          {lastPicked !== null && (
            <div style={NOTICE_STYLE} data-testid="picker-selected-notice">
              {uiText(lang, "Selected:", "Đã chọn:", "已选择：")} {lastPicked}
            </div>
          )}

          {mode === "item" && (
            <>
              <div style={FILTER_ROW_STYLE}>
                {ITEM_CATEGORIES.map((cat) => (
                  <button
                    key={cat.id}
                    type="button"
                    aria-pressed={category === cat.id}
                    className={`ttd-btn ttd-btn-compact ${category === cat.id ? "ttd-btn-active" : ""}`}
                    style={{ display: "inline-flex", alignItems: "center", gap: 4 }}
                    onClick={() => {
                      playUiCue("tab_switch");
                      setCategory(cat.id);
                    }}
                  >
                    <img src={cat.icon} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                    {uiText(lang, cat.en, cat.vi, cat.zh)}
                  </button>
                ))}
              </div>
              {invQuery.loading && invQuery.data === null && (
                <div style={NOTICE_STYLE}>{uiText(lang, "Loading inventory...", "Đang tải hành trang...", "正在加载行囊...")}</div>
              )}
              {invQuery.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{invQuery.error}</div>}
              {invQuery.data !== null && (
                <>
                  {invQuery.data.items.length > 20 ? (
                    <VirtualList
                      items={invQuery.data.items}
                      estimateSize={132}
                      height={320}
                      getItemKey={(it) => it.id}
                      renderItem={(it) => renderItemCard(it)}
                      testId="picker-items-virtual"
                      emptyState={uiText(lang, "No matching items.", "Không có vật phẩm phù hợp.", "没有匹配的物品。")}
                    />
                  ) : invQuery.data.items.length === 0 ? (
                    <div style={NOTICE_STYLE}>{uiText(lang, "No items match this filter.", "Không có vật phẩm phù hợp.", "没有符合筛选条件的物品。")}</div>
                  ) : (
                    <div style={{ ...LIST_STACK_STYLE, maxHeight: 340, overflowY: "auto" }}>
                      {invQuery.data.items.map((it) => renderItemCard(it))}
                    </div>
                  )}
                  {invQuery.data.total > invQuery.data.items.length && (
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textAlign: "right" }}>
                      {uiText(lang, `Showing ${invQuery.data.items.length} of ${invQuery.data.total}`, `Hiển thị ${invQuery.data.items.length} / ${invQuery.data.total}`, `显示 ${invQuery.data.items.length} / ${invQuery.data.total}`)}
                    </div>
                  )}
                </>
              )}
            </>
          )}

          {mode === "companion" && (
            <>
              {charQuery.loading && charQuery.data === null && (
                <div style={NOTICE_STYLE}>{uiText(lang, "Loading cultivators...", "Đang tải danh lục tu sĩ...", "正在加载修士名录...")}</div>
              )}
              {charQuery.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{charQuery.error}</div>}
              {charQuery.data !== null && (
                <>
                <VirtualList
                  items={charQuery.data.rows}
                  estimateSize={66}
                  height={330}
                  getItemKey={(r) => r.person_id}
                  emptyState={uiText(lang, "No matching cultivators.", "Không tìm thấy tu sĩ phù hợp.", "未找到匹配的修士。")}
                  testId="picker-companions-virtual"
                  renderItem={(row) => {
                    const resolved = resolvePortraitUrl(
                      {
                        person_id: row.person_id,
                        name: row.name,
                        age: row.age,
                        realm_index: row.realm_index,
                        sect_id: row.sect_id,
                        sect_name: row.sect_name,
                      },
                      manifest,
                    );
                    const imgSrc = failedUrls.has(resolved) ? "/assets/icons/ui/win_character.png" : resolved;
                    return (
                      <div
                        style={{
                          display: "flex",
                          alignItems: "center",
                          gap: 9,
                          padding: "6px 8px",
                          borderBottom: "1px solid var(--ttd-parchment-border)",
                          backgroundColor: "var(--ttd-parchment-light)",
                          fontSize: "var(--ttd-text-compact)",
                        }}
                      >
                        <div style={{ position: "relative", width: 38, height: 51, aspectRatio: "320 / 426", flexShrink: 0, backgroundColor: "transparent", overflow: "visible" }}>
                          <div style={realmApertureInsetStyle(row.realm_index)}>
                            <img
                              src={imgSrc}
                              alt={row.name}
                              onError={() => setFailedUrls((prev) => new Set(prev).add(resolved))}
                              style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }}
                            />
                          </div>
                          <img
                            src={realmFrameOrnamentUrl(row.realm_index)}
                            alt=""
                            aria-hidden="true"
                            style={{ position: "absolute", inset: 0, width: "100%", height: "100%", objectFit: "contain", opacity: 1, pointerEvents: "none" }}
                          />
                        </div>
                        <div style={{ flex: 1, minWidth: 0 }}>
                          <EntityLink entityKey={row.person_id} label={row.name} targetKind="character" onAfterNavigate={onClose} />
                          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                            {formatRealm(row.realm_index, lang)} {row.sect_name !== null ? `· ${row.sect_name}` : ""}
                          </div>
                        </div>
                        <span style={PILL_BADGE_STYLE}>{row.person_id}</span>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact ttd-btn-commit"
                          onClick={() => handleChoose(row.person_id, row.name)}
                        >
                          {uiText(lang, "Select", "Chọn", "选择")}
                        </button>
                      </div>
                    );
                  }}
                />
                {charQuery.data.total > charQuery.data.rows.length && (
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textAlign: "right" }}>
                    {uiText(lang, `Showing ${charQuery.data.rows.length} of ${charQuery.data.total}`, `Hiển thị ${charQuery.data.rows.length} / ${charQuery.data.total}`, `显示 ${charQuery.data.rows.length} / ${charQuery.data.total}`)}
                  </div>
                )}
                </>
              )}
            </>
          )}
        </div>
      </div>
    </div>
  );
}

export default CompanionMaterialPicker;
