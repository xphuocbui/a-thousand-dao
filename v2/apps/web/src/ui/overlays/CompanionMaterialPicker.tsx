/**
 * Auto-registered `material_picker` reusable selector modal (`zLayer: "modal"`).
 *
 * Supports BOTH:
 * 1. v1 Multi-Item Beast/Swarm Advancement Mode (`advance_beast` / `evolve_swarm`) with
 *    per-item checkboxes + quantity steppers, credit progress bar, fuel banner (`Spends 1 season · Fuel: X LT`),
 *    min-rarity & beast-catalyst requirement pills, and live outcome preview (`companion_material_picker.gd`).
 * 2. Backwards-compatible single-pick Item / Companion mode for callers like `GodModeDrawer`.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { CharacterFinderView, InventoryView, ItemCardDto } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { RosewoodModalFrame } from "../components/RosewoodModalFrame.js";
import { CapsuleSwitch } from "../components/CapsuleSwitch.js";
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
  dispatchWindowCommand,
  formatRealm,
  formatUserCommandError,
  realmApertureInsetStyle,
  resolvePortraitUrl,
  uiText,
  useWindowLocale,
  useWindowQuery,
} from "../components/index.js";
import {
  checkCompanionMaterialEligibility,
  computeItemUnitCredit,
  evaluateCompanionContribution,
  isBeastCatalystItem,
  type CompanionMaterialConfig,
  type CompanionMaterialIneligibleReason,
} from "./companion_material_helpers.js";

export const overlay: OverlayMeta = {
  id: "material_picker",
  zLayer: "modal",
};

export type MaterialPickerPayload = CompanionMaterialConfig;

const ITEM_CATEGORIES = [
  { id: "all", en: "All", vi: "Tất cả", zh: "全部", icon: "/assets/icons/ui/win_inventory.png" },
  { id: "material", en: "Materials", vi: "Nguyên liệu", zh: "材料", icon: "/assets/icons/items/material_tinh_thiet.png" },
  { id: "herb", en: "Herbs", vi: "Linh thảo", zh: "灵草", icon: "/assets/icons/items/herb_ngung_khi_thao.png" },
  { id: "pill", en: "Pills", vi: "Đan dược", zh: "丹药", icon: "/assets/icons/items/pill_tu_khi_dan.png" },
  { id: "talisman", en: "Talismans", vi: "Phù lục", zh: "符箓", icon: "/assets/icons/items/talisman_hoa_cau.png" },
  { id: "artifact", en: "Artifacts", vi: "Pháp bảo", zh: "法宝", icon: "/assets/icons/items/artifact_phi_kiem.png" },
  { id: "manual", en: "Manuals", vi: "Bí tịch", zh: "功法", icon: "/assets/icons/items/diagram_manual.png" },
] as const;

function parsePayload(raw: unknown): CompanionMaterialConfig {
  if (typeof raw !== "object" || raw === null) return {};
  return raw as CompanionMaterialConfig;
}

function CompanionMaterialPicker({ payload, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const dialogRef = useRef<HTMLDivElement | null>(null);
  const searchInputRef = useRef<HTMLInputElement | null>(null);
  useModalFocusTrap(dialogRef);
  const cfg = parsePayload(payload);
  const isMultiMode = cfg.mode === "advance_beast" || cfg.mode === "evolve_swarm";

  const [mode, setMode] = useState<"item" | "companion">(cfg.mode === "companion" ? "companion" : "item");
  const [category, setCategory] = useState<string>(cfg.initialCategory ?? (cfg.mode === "material" || isMultiMode ? "material" : "all"));
  const [foldedSearch, setFoldedSearch] = useState("");
  const [lastPicked, setLastPicked] = useState<string | null>(null);
  const [selectedQty, setSelectedQty] = useState<Readonly<Record<string, number>>>({});
  const [submitting, setSubmitting] = useState(false);
  const [submitError, setSubmitError] = useState<string | null>(null);
  const [manifest, setManifest] = useState<PortraitManifest | null>(() => getCachedPortraitManifest());
  const [failedUrls, setFailedUrls] = useState<ReadonlySet<string>>(() => new Set());

  useEffect(() => {
    setMode(cfg.mode === "companion" ? "companion" : "item");
    setCategory(cfg.initialCategory ?? (cfg.mode === "material" || isMultiMode ? "material" : "all"));
    setFoldedSearch("");
    setLastPicked(null);
    setSelectedQty({});
    if (searchInputRef.current !== null) searchInputRef.current.value = "";
  }, [payload, cfg.initialCategory, cfg.mode, isMultiMode]);

  useEffect(() => {
    if (manifest !== null) return undefined;
    let cancelled = false;
    void loadPortraitManifest().then((loaded) => { if (!cancelled && loaded !== null) setManifest(loaded); });
    return () => { cancelled = true; };
  }, [manifest]);

  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    `picker_inv:${isMultiMode ? "all" : category}:${foldedSearch}`,
    {
      kind: "inventory",
      filter: foldedSearch.length > 0 ? foldedSearch : null,
      category: isMultiMode || category === "all" ? null : category,
      offset: 0,
      limit: 120,
    },
    isMultiMode || mode === "item",
  );

  const charQuery = useWindowQuery<CharacterFinderView & { readonly kind: "character_finder" }>(
    `picker_chars:${foldedSearch}`,
    { kind: "character_finder", query: foldedSearch, realm_filter: null, sect_filter: null, alive_only: true, offset: 0, limit: 80 },
    !isMultiMode && mode === "companion",
  );

  const requiredCredits = cfg.requiredCredits ?? 120;
  const fuelCostLt = cfg.fuelCostLt ?? 50;
  const minRarity = cfg.minRarity ?? 1;
  const requiresCatalyst = cfg.requiresCatalyst ?? (cfg.mode === "advance_beast");
  const targetKind: "beast" | "colony" = cfg.targetKind ?? (cfg.mode === "evolve_swarm" ? "colony" : "beast");

  const multiEval = useMemo(
    () =>
      evaluateCompanionContribution({
        items: invQuery.data?.items ?? [],
        selection: selectedQty,
        requiredCredits,
        minRarity,
        requiresCatalyst,
        targetKind,
        ...(cfg.allowedElements !== undefined ? { allowedElements: cfg.allowedElements } : {}),
        ...(cfg.dietMaterials !== undefined ? { dietMaterials: cfg.dietMaterials } : {}),
        ...(cfg.dietHerbElements !== undefined ? { dietHerbElements: cfg.dietHerbElements } : {}),
      }),
    [cfg.allowedElements, cfg.dietHerbElements, cfg.dietMaterials, invQuery.data?.items, minRarity, requiredCredits, requiresCatalyst, selectedQty, targetKind],
  );

  const handleChoose = (id: string, label: string): void => {
    playUiCue("button_click");
    setLastPicked(`${label} (${id})`);
    if (cfg.onSelect !== undefined) {
      cfg.onSelect(id, label);
      onClose();
    }
  };

  const toggleMultiItem = (item: ItemCardDto): void => {
    playUiCue("tab_switch");
    setSelectedQty((prev) => {
      const cur = prev[item.id] ?? 0;
      const next = { ...prev };
      if (cur > 0) delete next[item.id];
      else next[item.id] = 1;
      return next;
    });
  };

  const stepMultiQty = (item: ItemCardDto, delta: number): void => {
    setSelectedQty((prev) => {
      const nextVal = Math.max(0, Math.min(item.qty, (prev[item.id] ?? 0) + delta));
      const next = { ...prev };
      if (nextVal <= 0) delete next[item.id];
      else next[item.id] = nextVal;
      return next;
    });
  };

  const handleCommitMulti = async (): Promise<void> => {
    if (!multiEval.ready || submitting) return;
    playUiCue("button_click");
    setSubmitError(null);
    if (cfg.onCommitMulti !== undefined) {
      cfg.onCommitMulti(multiEval.payload);
      onClose();
      return;
    }
    if (cfg.targetId !== undefined && cfg.targetId.length > 0) {
      setSubmitting(true);
      const materialIds: string[] = [];
      for (const entry of multiEval.payload) {
        for (let i = 0; i < entry.qty; i += 1) materialIds.push(entry.id);
      }
      const res = await dispatchWindowCommand({
        kind: "beast_colony_op",
        op: cfg.mode === "evolve_swarm" ? "evolve_swarm" : "advance_beast",
        entity_id: cfg.targetId,
        target_id: null,
        value_i32: null,
        value_bool: null,
        material_ids: materialIds,
      });
      setSubmitting(false);
      if (res.ok) onClose();
      else {
        playUiCue("refusal");
        setSubmitError(formatUserCommandError(res, lang));
      }
    }
  };

  const formatIneligibleReason = (reason: CompanionMaterialIneligibleReason): string => {
    if (reason === "forbidden_material") return uiText(lang, "Forbidden raw spirit ore", "Cấm dùng linh thạch khoáng", "禁用灵石原矿");
    if (reason === "planted_herb") return uiText(lang, "Planted in field", "Đang trồng trong linh điền", "灵田种植中");
    if (reason === "low_rarity") return uiText(lang, `Rarity < ${minRarity}`, `Phẩm chất < ${minRarity}`, `品阶 < ${minRarity}`);
    if (reason === "element_mismatch") return uiText(lang, "Element mismatch", "Sai hệ linh căn", "五行不符");
    if (reason === "diet_mismatch") return uiText(lang, "Not in colony diet", "Không hợp khẩu vị trùng đàn", "不符虫群食谱");
    if (reason === "unavailable") return uiText(lang, "Unavailable / equipped", "Đang dùng / khóa", "占用中或不可用");
    return uiText(lang, "Only materials & herbs", "Chỉ nhận tài liệu & linh thảo", "仅接受灵材与灵草");
  };

  const renderMultiRow = (item: ItemCardDto) => {
    const qty = selectedQty[item.id] ?? 0;
    const checked = qty > 0;
    const unitCredit = computeItemUnitCredit(item);
    const catalyst = isBeastCatalystItem(item);
    const elig = checkCompanionMaterialEligibility(item, {
      targetKind,
      minRarity,
      ...(cfg.allowedElements !== undefined ? { allowedElements: cfg.allowedElements } : {}),
      ...(cfg.dietMaterials !== undefined ? { dietMaterials: cfg.dietMaterials } : {}),
      ...(cfg.dietHerbElements !== undefined ? { dietHerbElements: cfg.dietHerbElements } : {}),
    });
    return (
      <div
        key={item.id}
        data-testid={`multi-material-row-${item.id}`}
        data-eligible={elig.eligible ? "true" : "false"}
        style={{
          display: "flex", alignItems: "center", gap: 8, padding: "6px 8px", borderRadius: 3,
          border: checked ? "1.5px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
          backgroundColor: checked ? "var(--ttd-row-paper-sel)" : "var(--ttd-row-paper)",
          opacity: elig.eligible || checked ? 1 : 0.62,
        }}
      >
        <CapsuleSwitch
          checked={checked}
          disabled={!elig.eligible && !checked}
          ariaLabel={item.name}
          testId={`multi-material-check-${item.id}`}
          onChange={() => toggleMultiItem(item)}
        />
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
            <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>{item.name}</strong>
            <span style={PILL_BADGE_STYLE}>+{unitCredit} {uiText(lang, "cr", "điểm", "贡献")}</span>
            {catalyst && (
              <span style={{ ...PILL_BADGE_STYLE, color: "var(--ttd-jade)", borderColor: "var(--ttd-jade)" }}>
                {uiText(lang, "Catalyst", "Dẫn Chất", "灵引")}
              </span>
            )}
            {!elig.eligible && elig.reason !== null && (
              <span
                data-testid={`multi-material-ineligible-${item.id}`}
                style={{ ...PILL_BADGE_STYLE, color: "var(--ttd-delta-neg)", borderColor: "var(--ttd-delta-neg)" }}
              >
                {formatIneligibleReason(elig.reason)}
              </span>
            )}
          </div>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, `Owned: ${item.qty} · Rarity ${item.rarity}`, `Sở hữu: ${item.qty} · Phẩm ${item.rarity}`, `拥有：${item.qty} · 品阶 ${item.rarity}`)}
          </div>
        </div>
        <div style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
          <button type="button" className="ttd-wood-btn" disabled={qty <= 0} data-testid={`multi-qty-minus-${item.id}`} onClick={() => stepMultiQty(item, -1)}>−</button>
          <span style={{ minWidth: 24, textAlign: "center", fontWeight: 700, fontSize: "var(--ttd-text-compact)" }} data-testid={`multi-qty-val-${item.id}`}>
            {qty}
          </span>
          <button type="button" className="ttd-wood-btn" disabled={!elig.eligible || qty >= item.qty} data-testid={`multi-qty-plus-${item.id}`} onClick={() => stepMultiQty(item, 1)}>+</button>
        </div>
      </div>
    );
  };

  const renderSingleItemCard = (item: ItemCardDto) => (
    <div key={item.id} style={{ paddingBottom: 6 }}>
      <ItemCardView
        item={item}
        lang={lang}
        actions={
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" data-testid={`btn-pick-item-${item.id}`} onClick={() => handleChoose(item.id, item.name)}>
            {uiText(lang, "Select", "Chọn", "选择")}
          </button>
        }
      />
    </div>
  );

  const multiFooter = isMultiMode ? (
    <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, width: "100%" }}>
      <button type="button" className="ttd-v1-footer-btn" onClick={onClose} data-testid="btn-picker-cancel">
        {uiText(lang, "Cancel", "Hủy", "取消")}
      </button>
      <button
        type="button"
        className="ttd-btn ttd-btn-compact ttd-btn-commit"
        disabled={!multiEval.ready || submitting}
        data-testid="btn-picker-commit-multi"
        onClick={() => void handleCommitMulti()}
      >
        {cfg.mode === "evolve_swarm"
          ? uiText(lang, "Commit Evolution Materials", "Xác Nhận Tiến Hóa Đàn", "确认虫群进化材料")
          : uiText(lang, "Commit Advancement Materials", "Xác Nhận Tiến Giai Linh Thú", "确认灵兽进阶材料")}
      </button>
    </div>
  ) : undefined;

  return (
    <div ref={dialogRef}>
      <RosewoodModalFrame
        width={640}
        maxHeight="calc(100vh - 42px)"
        title={
          cfg.title ??
          (isMultiMode
            ? cfg.mode === "evolve_swarm"
              ? uiText(lang, "Swarm Evolution Materials", "Nguyên Liệu Tiến Hóa Linh Trùng", "灵虫吞噬进化材料")
              : uiText(lang, "Spirit Beast Advancement Materials", "Nguyên Liệu Tiến Giai Linh Thú", "灵兽进阶材料")
            : uiText(lang, "Material & Companion Picker", "Chọn Nguyên Liệu & Đồng Hành", "材料与同伴选择器"))
        }
        emblemUrl={isMultiMode ? "/assets/icons/ui/win_beasts.png" : mode === "companion" ? "/assets/icons/ui/bubble_people.png" : "/assets/icons/ui/win_inventory.png"}
        {...(multiFooter !== undefined ? { footer: multiFooter } : {})}
        scrimClose
        onClose={onClose}
        closeTestId="btn-picker-close"
        testId="overlay-material_picker"
        backdropTestId="overlay-material_picker-backdrop"
        zIndexVar="--ttd-z-companion-picker"
        showCorners
      >
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          {isMultiMode ? (
            <>
              {/* Fuel Cost Banner */}
              <div
                data-testid="picker-fuel-banner"
                style={{
                  display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8,
                  padding: "6px 10px", borderRadius: 3, backgroundColor: "var(--ttd-lacquer-header)",
                  border: "1px solid var(--ttd-brass-bright)", color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-compact)", fontWeight: 600,
                }}
              >
                <span>{uiText(lang, `Spends 1 season · Fuel: ${fuelCostLt} LT`, `Tiêu hao 1 mùa · Linh thạch: ${fuelCostLt} LT`, `消耗 1 季 · 灵石消耗：${fuelCostLt} 灵石`)}</span>
                <span>{cfg.targetName ?? cfg.targetId ?? ""}</span>
              </div>

              {/* Requirement Pills */}
              <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }} data-testid="picker-req-pills">
                <span style={{ ...PILL_BADGE_STYLE, borderColor: multiEval.meetsMinRarity ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)", color: multiEval.meetsMinRarity ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)" }} data-testid="picker-req-rarity">
                  {multiEval.meetsMinRarity ? "✓ " : "✗ "}
                  {uiText(lang, `Min Rarity ≥ ${minRarity}`, `Phẩm chất tối thiểu ≥ ${minRarity}`, `最低品阶 ≥ ${minRarity}`)}
                </span>
                {requiresCatalyst && (
                  <span style={{ ...PILL_BADGE_STYLE, borderColor: multiEval.meetsCatalyst ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)", color: multiEval.meetsCatalyst ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)" }} data-testid="picker-req-catalyst">
                    {multiEval.meetsCatalyst ? "✓ " : "✗ "}
                    {uiText(lang, "Beast Catalyst Required", "Cần Yêu Đan / Dẫn Chất", "需含灵兽引子 / 妖丹")}
                  </span>
                )}
              </div>

              {/* Credit Progress Bar */}
              <div style={{ display: "flex", flexDirection: "column", gap: 3 }} data-testid="picker-credit-bar">
                <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", fontWeight: 600 }}>
                  <span>{uiText(lang, "Material Credit Progress", "Tiến Độ Nguyên Liệu", "材料折算进度")}</span>
                  <span>{multiEval.totalCredits} / {requiredCredits} ({multiEval.progressPct}%)</span>
                </div>
                <div className="ttd-kit-bar-trough" style={{ height: 10 }}>
                  <div style={{ height: "100%", width: `${multiEval.progressPct}%`, backgroundColor: multiEval.meetsCredits ? "var(--ttd-jade)" : "var(--ttd-cult-gold)", borderRadius: 2 }} />
                </div>
              </div>

              <UncontrolledTextInput
                id="material-picker-search" inputRef={searchInputRef} type="search" className="ttd-input"
                ariaLabel={uiText(lang, "Search eligible materials", "Tìm nguyên liệu phù hợp", "搜索可用材料")}
                placeholder={uiText(lang, "Search eligible materials...", "Tìm nguyên liệu...", "搜索材料...")}
                debounceMs={80} onDebouncedChange={(_raw, folded) => setFoldedSearch(folded)}
              />

              {submitError !== null && (
                <div style={ERROR_NOTICE_STYLE} role="alert" data-testid="picker-submit-error">
                  {submitError}
                </div>
              )}

              <div style={{ ...LIST_STACK_STYLE, maxHeight: 230, overflowY: "auto" }} data-testid="picker-multi-list">
                {(invQuery.data?.items ?? []).map(renderMultiRow)}
                {invQuery.data !== null && invQuery.data.items.length === 0 && (
                  <div style={NOTICE_STYLE}>{uiText(lang, "No eligible materials found.", "Không có nguyên liệu phù hợp.", "暂无可用材料。")}</div>
                )}
              </div>

              {/* Live Outcome Preview */}
              <div
                data-testid="picker-outcome-preview"
                style={{
                  padding: "7px 10px", borderRadius: 3, border: "1px solid var(--ttd-parchment-border)",
                  backgroundColor: "var(--ttd-parchment-well)", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)",
                }}
              >
                <strong>{uiText(lang, "Outcome Preview: ", "Dự Kiến Kết Quả: ", "结果预览：")}</strong>
                {multiEval.ready
                  ? uiText(
                      lang,
                      `${cfg.targetName ?? "Companion"} ready (${cfg.realmFrom ?? "Current"} → ${cfg.realmTo ?? "Next Tier"}) using ${multiEval.selectedCount} items.`,
                      `${cfg.targetName ?? "Linh thú"} sẵn sàng (${cfg.realmFrom ?? "Hiện tại"} → ${cfg.realmTo ?? "Bậc kế"}) với ${multiEval.selectedCount} vật phẩm.`,
                      `${cfg.targetName ?? "灵兽"}已就绪（${cfg.realmFrom ?? "当前"} → ${cfg.realmTo ?? "下一阶"}），共投入 ${multiEval.selectedCount} 件材料。`,
                    )
                  : uiText(
                      lang,
                      "Select materials meeting credit, rarity, and catalyst requirements.",
                      "Hãy chọn đủ nguyên liệu đạt yêu cầu điểm, phẩm chất và dẫn chất.",
                      "请选择满足进度、品阶与引子要求的材料。",
                    )}
              </div>
            </>
          ) : (
            <>
              <div style={FILTER_ROW_STYLE}>
                <button type="button" aria-pressed={mode === "item"} className={`ttd-v1-tab ${mode === "item" ? "ttd-v1-tab-active" : ""}`} data-testid="picker-mode-item" onClick={() => { playUiCue("tab_switch"); setMode("item"); }}>
                  <img src="/assets/icons/ui/win_inventory.png" alt="" width={14} height={14} />
                  <span>{uiText(lang, "Items / Materials", "Vật Phẩm / Nguyên Liệu", "物品 / 材料")}</span>
                </button>
                <button type="button" aria-pressed={mode === "companion"} className={`ttd-v1-tab ${mode === "companion" ? "ttd-v1-tab-active" : ""}`} data-testid="picker-mode-companion" onClick={() => { playUiCue("tab_switch"); setMode("companion"); }}>
                  <img src="/assets/icons/ui/bubble_people.png" alt="" width={14} height={14} />
                  <span>{uiText(lang, "Companions", "Đồng Hành", "亲友")}</span>
                </button>
              </div>

              <UncontrolledTextInput
                id="material-picker-search" inputRef={searchInputRef} type="search" className="ttd-input"
                ariaLabel={uiText(lang, "Search picker entries", "Tìm kiếm mục chọn", "搜索选项")}
                placeholder={uiText(lang, "Filter by name...", "Lọc theo tên...", "按名称筛选...")}
                debounceMs={80} onDebouncedChange={(_raw, folded) => setFoldedSearch(folded)}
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
                      <button key={cat.id} type="button" aria-pressed={category === cat.id} className={`ttd-v1-tab ${category === cat.id ? "ttd-v1-tab-active" : ""}`} style={{ minHeight: 26, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }} onClick={() => { playUiCue("tab_switch"); setCategory(cat.id); }}>
                        <img src={cat.icon} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                        <span>{uiText(lang, cat.en, cat.vi, cat.zh)}</span>
                      </button>
                    ))}
                  </div>
                  {invQuery.loading && invQuery.data === null && <div style={NOTICE_STYLE}>{uiText(lang, "Loading inventory...", "Đang tải hành trang...", "正在加载行囊...")}</div>}
                  {invQuery.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{invQuery.error}</div>}
                  {invQuery.data !== null && (
                    invQuery.data.items.length > 20 ? (
                      <VirtualList items={invQuery.data.items} estimateSize={132} height={320} getItemKey={(it) => it.id} renderItem={renderSingleItemCard} testId="picker-items-virtual" emptyState={uiText(lang, "No matching items.", "Không có vật phẩm phù hợp.", "没有匹配的物品。")} />
                    ) : invQuery.data.items.length === 0 ? (
                      <div style={NOTICE_STYLE}>{uiText(lang, "No items match this filter.", "Không có vật phẩm phù hợp.", "没有符合筛选条件的物品。")}</div>
                    ) : (
                      <div style={{ ...LIST_STACK_STYLE, maxHeight: 340, overflowY: "auto" }}>{invQuery.data.items.map(renderSingleItemCard)}</div>
                    )
                  )}
                </>
              )}

              {mode === "companion" && (
                <>
                  {charQuery.loading && charQuery.data === null && <div style={NOTICE_STYLE}>{uiText(lang, "Loading cultivators...", "Đang tải danh lục tu sĩ...", "正在加载修士名录...")}</div>}
                  {charQuery.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{charQuery.error}</div>}
                  {charQuery.data !== null && (
                    <VirtualList
                      items={charQuery.data.rows} estimateSize={66} height={330} getItemKey={(r) => r.person_id}
                      emptyState={uiText(lang, "No matching cultivators.", "Không tìm thấy tu sĩ phù hợp.", "未找到匹配的修士。")}
                      testId="picker-companions-virtual"
                      renderItem={(row) => {
                        const resolved = resolvePortraitUrl({ person_id: row.person_id, name: row.name, age: row.age, realm_index: row.realm_index, sect_id: row.sect_id, sect_name: row.sect_name }, manifest);
                        const imgSrc = failedUrls.has(resolved) ? "/assets/icons/ui/win_character.png" : resolved;
                        return (
                          <div style={{ display: "flex", alignItems: "center", gap: 9, padding: "6px 8px", borderBottom: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-base)", fontSize: "var(--ttd-text-compact)" }}>
                            <div style={{ position: "relative", width: 38, height: 51, aspectRatio: "320 / 426", flexShrink: 0, overflow: "visible" }}>
                              <div style={realmApertureInsetStyle(row.realm_index)}>
                                <img src={imgSrc} alt={row.name} onError={() => setFailedUrls((prev) => new Set(prev).add(resolved))} style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }} />
                              </div>
                              <img src={realmFrameOrnamentUrl(row.realm_index)} alt="" aria-hidden="true" style={{ position: "absolute", inset: 0, width: "100%", height: "100%", objectFit: "contain", opacity: 1, pointerEvents: "none" }} />
                            </div>
                            <div style={{ flex: 1, minWidth: 0 }}>
                              <EntityLink entityKey={row.person_id} label={row.name} targetKind="character" onAfterNavigate={onClose} />
                              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{formatRealm(row.realm_index, lang)} {row.sect_name !== null ? `· ${row.sect_name}` : ""}</div>
                            </div>
                            <span style={PILL_BADGE_STYLE}>{row.person_id}</span>
                            <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" onClick={() => handleChoose(row.person_id, row.name)}>
                              {uiText(lang, "Select", "Chọn", "选择")}
                            </button>
                          </div>
                        );
                      }}
                    />
                  )}
                </>
              )}
            </>
          )}
        </div>
      </RosewoodModalFrame>
    </div>
  );
}

export default CompanionMaterialPicker;
