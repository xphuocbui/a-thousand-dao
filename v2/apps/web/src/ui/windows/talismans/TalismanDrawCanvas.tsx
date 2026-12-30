/**
 * Two-column T3 (37% browsable pattern cards) / T4 (63% selected template, quantitative
 * DRAW PREVIEW w/ step-by-step breakdown tooltips, `ink_fail_refund`, `xp_fail`,
 * `expected_yield` float, Manual Material & Catalyst Picker, Pouch Snapshot, Sourcing Hints,
 * & Cinnabar Brush Desk) + pinned T5 dark mahogany footer bar via `<WindowHostFooter>`.
 */

import { useEffect, useMemo, useState } from "react";
import type { Command, ItemCardDto, TalismanItemDto, TalismanPatternDto } from "@ttd/bridge-types";
import { WindowHostFooter } from "../../shell/WindowHostFooterContext.js";
import {
  FILTER_ROW_STYLE,
  InlineSymbol,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  SpiritStoneAmount,
  formatNum,
  isDocumentColorblind,
  resolveElementIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  TALISMAN_SOCKET_STYLE,
  formatTalismanElementLabel,
  getCachedMaterialElements,
  getCachedTalismanConfig,
  loadTalismanCatalogMeta,
  resolveTalismanIcon,
  sumQualifyingTalismanMaterialsLt,
  type TalismanCatalogMeta,
  type TalismanCategoryChipId,
} from "./talisman_helpers.js";
import { TalismanPatternListPane } from "./TalismanPatternListPane.js";
import { TalismanBrushDesk } from "./TalismanBrushDesk.js";
import { TalismanMaterialCards } from "./TalismanMaterialCards.js";
import {
  buildDrawInkNotes,
  buildDrawOddsNotes,
  deriveTalismanCrafterStats,
  catalystWarning,
  drawBlockReason,
  formatTalismanBreakdownText,
  resolveTalismanDrawQuote,
  type RunTalismanAction,
  type TalismanCrafterStats,
} from "./talisman_preview_logic.js";
import { resolveMaterialRarity, seasonTimeWarning } from "../refining/refining_preview_logic.js";

export interface TalismanDrawCanvasProps {
  readonly patterns: readonly TalismanPatternDto[];
  readonly ownedTalismans?: readonly TalismanItemDto[];
  readonly ownedQualifyingMatLt?: number;
  readonly inventoryItems?: readonly ItemCardDto[];
  readonly materialRarityById?: ReadonlyMap<string, number>;
  readonly playerRealmIndex?: number;
  readonly crafter?: TalismanCrafterStats;
  readonly selectedPatternId: string;
  readonly categoryFilter?: TalismanCategoryChipId;
  readonly searchFolded?: string;
  readonly onSelectPattern: (id: string) => void;
  readonly busyCmd: boolean;
  readonly lang: UiLang;
  readonly onRunAction: RunTalismanAction;
}

/** Renders the 37%/63% Talisman Draw workbench, detailed preview, material picker, Brush Desk & T5 footer. */
export function TalismanDrawCanvas({
  patterns,
  ownedTalismans = [],
  ownedQualifyingMatLt: propsOwnedQualifyingMatLt,
  inventoryItems,
  materialRarityById,
  playerRealmIndex = 0,
  crafter,
  selectedPatternId,
  categoryFilter = "all",
  searchFolded = "",
  onSelectPattern,
  busyCmd,
  lang,
  onRunAction,
}: TalismanDrawCanvasProps) {
  const effectiveCrafter = crafter ?? deriveTalismanCrafterStats(null);
  const [selectedTier, setSelectedTier] = useState<number>(0);
  const [sealStampTick, setSealStampTick] = useState<number>(0);
  const [manualCounts, setManualCounts] = useState<Readonly<Record<string, number>>>({});
  const [manualCatalystPick, setManualCatalystPick] = useState<{ readonly patternId: string; readonly catalystId: string }>({ patternId: "", catalystId: "" });
  const [catalogMeta, setCatalogMeta] = useState<ReadonlyMap<string, TalismanCatalogMeta>>(() => new Map());

  useEffect(() => {
    let cancelled = false;
    void loadTalismanCatalogMeta().then((map) => { if (!cancelled) setCatalogMeta(map); });
    return () => { cancelled = true; };
  }, []);

  const ownedCountByPattern = useMemo(() => {
    const map = new Map<string, number>();
    for (const tal of ownedTalismans) {
      const key = tal.template_id ?? tal.item_id;
      map.set(key, (map.get(key) ?? 0) + Math.max(1, Math.round(tal.qty || 1)));
    }
    return map;
  }, [ownedTalismans]);

  const activePattern = patterns.find((p) => p.pattern_id === selectedPatternId) ?? patterns[0] ?? null;
  const activeMeta = activePattern !== null ? catalogMeta.get(activePattern.pattern_id) : undefined;
  const maxScaledTier = activePattern !== null && activePattern.is_scaled
    ? Math.max(0, Math.min(activePattern.max_tier, Math.max(4, Math.trunc(playerRealmIndex))))
    : 4;

  useEffect(() => {
    setSelectedTier((prev) => Math.max(0, Math.min(maxScaledTier, prev)));
  }, [activePattern?.pattern_id, maxScaledTier]);

  // A catalyst picked for a previous pattern's element would be refused as `invalid_catalyst`;
  // scoping the pick to `activePattern?.pattern_id` clears it synchronously on pattern switch.
  const activePatternId = activePattern?.pattern_id ?? "";
  const manualCatalystId = manualCatalystPick.patternId === activePatternId ? manualCatalystPick.catalystId : "";
  const setManualCatalystId = (catalystId: string): void => {
    setManualCatalystPick({ patternId: activePatternId, catalystId });
  };

  const useCb = isDocumentColorblind();
  const activeZeroTier = activePattern !== null
    ? activePattern.is_scaled
      ? Math.min(Math.max(0, Math.min(activePattern.max_tier, Math.trunc(playerRealmIndex))), selectedTier)
      : Math.max(0, activePattern.tier)
    : 0;
  const activeTierLabel = `T${activeZeroTier}`;

  // `catalogMeta` is loaded together with the config tables, so this re-reads them once they arrive.
  const quote = activePattern !== null
    ? resolveTalismanDrawQuote({ pattern: activePattern, tier: activeZeroTier, realmIndex: playerRealmIndex, config: getCachedTalismanConfig() })
    : null;
  const isSealPattern = activePattern?.is_phu_bao === true;

  const ownedQualifyingMatLt = useMemo(() => {
    if (quote === null) return 0;
    if (inventoryItems !== undefined) {
      return sumQualifyingTalismanMaterialsLt(inventoryItems, quote.minRarity, materialRarityById);
    }
    return propsOwnedQualifyingMatLt ?? 0;
  }, [inventoryItems, quote?.minRarity, materialRarityById, propsOwnedQualifyingMatLt]);

  const manualMaterialIds = useMemo(() => {
    const out: string[] = [];
    for (const [id, rawQty] of Object.entries(manualCounts)) {
      const qty = Math.max(0, Math.floor(rawQty));
      for (let i = 0; i < qty; i += 1) out.push(id);
    }
    return out;
  }, [manualCounts]);

  const manualPick = useMemo(() => {
    let valueLt = 0;
    let tooCommon = 0;
    for (const it of inventoryItems ?? []) {
      const qty = Math.min(Math.floor(it.qty), Math.max(0, Math.floor(manualCounts[it.id] ?? 0)));
      if (qty <= 0) continue;
      if (quote !== null && resolveMaterialRarity(it, materialRarityById) < quote.minRarity) tooCommon += qty;
      else valueLt += Math.max(0, it.value_lt) * qty;
    }
    return { valueLt: Math.floor(valueLt), tooCommon };
  }, [inventoryItems, manualCounts, materialRarityById, quote?.minRarity]);

  const materialValueLt = manualMaterialIds.length > 0 ? manualPick.valueLt : ownedQualifyingMatLt;
  const missingQualifyingMat = quote !== null && materialValueLt < quote.vMatReq;
  const drawBlock = drawBlockReason({
    pattern: activePattern,
    quote,
    crafter: effectiveCrafter,
    materialValueLt,
    tooCommon: manualPick.tooCommon,
    lang,
  });
  const seasonWarning = effectiveCrafter.quoted ? seasonTimeWarning(effectiveCrafter.focusPct, lang) : null;

  const elementWarning = isSealPattern ? null : catalystWarning(activePattern?.element ?? "", inventoryItems, lang, getCachedMaterialElements());

  const triggerInscribe = (): void => {
    if (activePattern === null) return;
    setSealStampTick((t) => t + 1);
    const command: Command = {
      kind: "run_turn_verb",
      verb: { kind: "draw_talisman" },
      count: 1,
      target_id: activePattern.is_scaled ? `${activePattern.pattern_id}:${activeZeroTier}` : activePattern.pattern_id,
      ...(manualMaterialIds.length > 0 ? { manual_material_ids: manualMaterialIds } : {}),
      ...(manualCatalystId.length > 0 ? { catalyst_id: manualCatalystId } : {}),
    };
    void onRunAction({
      commands: [command],
      fxCue: "seal_glow",
      sfxCue: "sfx_talisman_brush_seal",
      targetName: activePattern.name,
      repeatable: true,
    });
  };

  const inkNotes = quote === null ? [] : buildDrawInkNotes(quote, effectiveCrafter, lang);

  return (
    <>
      <div style={{ display: "grid", gridTemplateColumns: "minmax(280px, 0.37fr) minmax(0, 0.63fr)", gap: 12, alignItems: "start" }} data-testid="talisman-draw-stage">
        <TalismanPatternListPane
          patterns={patterns}
          catalogMeta={catalogMeta}
          ownedCountByPattern={ownedCountByPattern}
          playerRealmIndex={playerRealmIndex}
          selectedPatternId={activePattern?.pattern_id ?? ""}
          categoryFilter={categoryFilter}
          searchFolded={searchFolded}
          onSelectPattern={onSelectPattern}
          lang={lang}
        />

        <div style={{ display: "flex", flexDirection: "column", gap: 10, minWidth: 0 }} data-testid="talisman-t4-detail">
          <section style={PANEL_SECTION_STYLE}>
            <h3 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, textTransform: "uppercase", letterSpacing: "0.06em", color: "var(--ttd-ink-gilt)", display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
              <span>{uiText(lang, "Selected Talisman Pattern", "Phù Đồ Đang Chọn", "当前所选符图")}</span>
              <span style={PILL_BADGE_STYLE}>{activeTierLabel}</span>
            </h3>
            <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />

            {activePattern !== null && (
              <div style={{ display: "flex", alignItems: "flex-start", gap: 10, padding: "8px 10px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-base)" }}>
                <div style={{ ...TALISMAN_SOCKET_STYLE, width: 52, height: 52 }}>
                  <img src={resolveTalismanIcon(activePattern.pattern_id, activePattern.is_phu_bao, activePattern.element)} alt={activePattern.name} width={44} height={44} decoding="sync" style={{ objectFit: "contain" }} />
                </div>
                <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
                  <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-large)" }}>{activePattern.name}</strong>
                  <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {activePattern.element.trim().length > 0 ? <img src={resolveElementIcon(activePattern.element, useCb)} alt="" aria-hidden="true" width={14} height={14} decoding="sync" /> : <InlineSymbol id="bullet_seal" size={14} />}
                    <span>{formatTalismanElementLabel(activePattern.element, lang)} · {activeTierLabel} · {activePattern.known ? uiText(lang, "Known", "Đã học", "已掌握") : uiText(lang, "Locked", "Khóa", "未解锁")}</span>
                  </div>
                  {activeMeta !== undefined && activeMeta.desc.length > 0 && (
                    <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", whiteSpace: "normal", overflowWrap: "break-word" }}>{activeMeta.desc}</p>
                  )}
                </div>
              </div>
            )}

            {/* T0..T4 Tier Picker on Draw Tab */}
            {activePattern !== null && (
              <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Draw Tier (T0–T4):", "Bậc họa phù (T0–T4):", "绘制品阶 (T0–T4)：")}</span>
                <div style={FILTER_ROW_STYLE} role="group" aria-label={uiText(lang, "Draw Tier", "Bậc họa phù", "绘制品阶")} data-testid="talisman-draw-tier-select">
                  {[0, 1, 2, 3, 4].map((t) => {
                    const lockedByRealm = activePattern.is_scaled && t > Math.min(activePattern.max_tier, Math.trunc(playerRealmIndex));
                    const fixedOther = !activePattern.is_scaled && t !== Math.max(0, activePattern.tier);
                    return (
                      <button
                        key={t}
                        type="button"
                        className={`ttd-v1-tab ${activeZeroTier === t ? "ttd-v1-tab-active" : ""}`}
                        disabled={lockedByRealm || fixedOther}
                        data-testid={`talisman-tier-pill-${t}`}
                        style={{ minHeight: 24, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
                        onClick={() => setSelectedTier(t)}
                      >
                        T{t}
                      </button>
                    );
                  })}
                </div>
              </div>
            )}
          </section>

          <section style={PANEL_SECTION_STYLE} data-testid="talisman-draw-preview-card">
            <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
              <h4 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, textTransform: "uppercase", letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)" }}>
                {uiText(lang, "Draw Preview", "Dự Tính Họa Phù", "绘制预览")}
              </h4>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>Phù Đạo Lv.{quote?.requiredSkill ?? 0}+</span>
            </div>
            <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />
            {isSealPattern && (
              <div data-testid="talisman-preview-seal-hint" style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
                {uiText(lang, "Phù Bảo are not drawn. Seal them at the Phù Bảo Sealing Bench below.", "Phù Bảo không họa trực tiếp. Hãy phong ấn tại Đài Phong Ấn Phù Bảo bên dưới.", "符宝并非绘制而成，请在下方符宝封印台封印。")}
              </div>
            )}
            {quote !== null && !isSealPattern && (
              <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 8, fontSize: "var(--ttd-text-xs)" }}>
                <div
                  tabIndex={0}
                  style={{ cursor: "help" }}
                  {...createTooltipTriggerProps({
                    entityKey: "ui:talisman:preview:ink",
                    inlineFallback: buildInlineTooltip(
                      "ui:talisman:preview:ink",
                      uiText(lang, "Ink Cost Breakdown", "Chi Tiết Chi Phí Chu Sa", "朱砂耗费明细"),
                      inkNotes.length > 0 ? formatTalismanBreakdownText(inkNotes) : uiText(lang, "Paid in Spirit Stones when you draw.", "Trả bằng Linh Thạch khi họa phù.", "绘符时以灵石支付。"),
                    ),
                  })}
                >
                  <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Ink Cost (hover breakdown)", "Chu Sa (xem chi tiết)", "朱砂耗费（悬停明细）")}</div>
                  <strong style={{ color: "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 4, flexWrap: "wrap" }} data-testid="talisman-preview-ink-cost">
                    {quote.inkLt === null ? "—" : <>{!quote.exact && <span>≈</span>}<SpiritStoneAmount amount={quote.inkLt} mode="icon_unit" size={14} /></>}
                    {quote.inkFailRefundLt > 0 && (
                      <span data-testid="talisman-preview-ink-refund" style={{ color: "var(--ttd-delta-pos)" }}>
                        ({uiText(lang, `refund ${quote.inkFailRefundLt} LT on fail`, `hoàn ${quote.inkFailRefundLt} LT nếu hỏng`, `败返${quote.inkFailRefundLt}`)})
                      </span>
                    )}
                  </strong>
                </div>

                <div
                  tabIndex={0}
                  style={{ cursor: "help" }}
                  {...createTooltipTriggerProps({
                    entityKey: "ui:talisman:preview:success",
                    inlineFallback: buildInlineTooltip(
                      "ui:talisman:preview:success",
                      uiText(lang, "Success Chance Breakdown", "Chi Tiết Tỷ Lệ Thành Công", "成功率构成明细"),
                      formatTalismanBreakdownText(buildDrawOddsNotes(quote, effectiveCrafter, lang)),
                    ),
                  })}
                >
                  <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Success Chance (hover breakdown)", "Tỷ lệ (xem chi tiết)", "成功率（悬停明细）")}</div>
                  <strong data-testid="talisman-preview-success" style={{ color: (quote.oddsPct ?? 0) >= 60 ? "var(--ttd-delta-pos)" : "var(--ttd-ink-gilt)" }}>
                    {quote.oddsPct === null ? "—" : `${quote.exact ? "" : "≥ "}${quote.oddsPct.toFixed(1)}%`}
                  </strong>
                </div>

                <div>
                  <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Expected Yield", "Sản lượng dự kiến", "预期产出")}</div>
                  <strong style={{ color: "var(--ttd-ink-dark)" }} data-testid="talisman-preview-yield">
                    {quote.expectedYield === null ? "—" : quote.expectedYield.toFixed(2)} {uiText(lang, "sheet(s)", "lá", "张")}
                  </strong>
                </div>

                <div>
                  <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Phù Đạo XP (Succ / Fail)", "Kinh nghiệm (Thành / Bại)", "符道经验（成/败）")}</div>
                  <strong style={{ color: "var(--ttd-ink-dark)" }} data-testid="talisman-preview-xp">
                    +{formatNum(quote.xpSuccess, 0)} / +{formatNum(quote.xpFail, 0)} XP
                  </strong>
                </div>

                <div style={{ gridColumn: "1 / -1" }} data-testid="talisman-preview-mat-floor">
                  <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Materials Required", "Nguyên liệu cần", "所需材料")}</div>
                  <strong style={{ color: missingQualifyingMat ? "var(--ttd-delta-neg)" : "var(--ttd-ink-dark)" }}>
                    {formatNum(materialValueLt, 0)} / {formatNum(quote.vMatReq, 0)} LT ({uiText(lang, `rarity >= ${quote.minRarity}`, `phẩm >= ${quote.minRarity}`, `品阶 >= ${quote.minRarity}`)})
                  </strong>
                </div>
              </div>
            )}
          </section>

          {quote !== null && !isSealPattern && (
            <TalismanMaterialCards
              inventoryItems={inventoryItems ?? []}
              ownedTalismans={ownedTalismans}
              requiredElement={activePattern?.element ?? ""}
              requiredMatValueLt={quote.vMatReq}
              minMatRarity={quote.minRarity}
              ownedQualifyingMatLt={ownedQualifyingMatLt}
              manualCounts={manualCounts}
              onChangeManualCounts={setManualCounts}
              manualCatalystId={manualCatalystId}
              onChangeCatalystId={setManualCatalystId}
              lang={lang}
            />
          )}

          <TalismanBrushDesk patternKey={activePattern?.pattern_id ?? ""} sealStampTick={sealStampTick} lang={lang} />
        </div>
      </div>

      <WindowHostFooter>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 12, width: "100%", flexWrap: "wrap" }} data-testid="talisman-t5-footer">
          <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-gold-text)", display: "inline-flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
            {activePattern !== null ? (
              <>
                <span>{activePattern.name} ({activeTierLabel}) · {uiText(lang, "1 season", "1 quý", "1季")}</span>
                {quote !== null && quote.inkLt !== null && !isSealPattern && <>{!quote.exact && <span>≈</span>}<SpiritStoneAmount amount={quote.inkLt} mode="icon_unit" size={14} /></>}
                {drawBlock !== null
                  ? <span data-testid="talisman-draw-block-reason">{drawBlock}</span>
                  : (
                    <>
                      {elementWarning !== null && <span data-testid="talisman-catalyst-warning">{elementWarning}</span>}
                      {seasonWarning !== null && <span data-testid="talisman-season-warning">{seasonWarning}</span>}
                    </>
                  )}
              </>
            ) : uiText(lang, "Select a talisman pattern to begin.", "Chọn phù đồ để bắt đầu.", "请选择一种符图。")}
          </span>
          <span
            style={{ display: "inline-flex" }}
            {...createTooltipTriggerProps({
              entityKey: "ui:talisman:footer:inscribe",
              inlineFallback: buildInlineTooltip(
                "ui:talisman:footer:inscribe",
                uiText(lang, "Inscribe & Seal", "Khắc Ấn Họa Phù", "绘符封印"),
                drawBlock ?? uiText(lang, "Spends 1 season and ink spirit stones.", "Tiêu hao 1 quý và linh thạch chu sa.", "消耗1季与朱砂灵石。"),
              ),
            })}
          >
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={busyCmd || drawBlock !== null}
              data-testid="btn-talisman-inscribe"
              onClick={triggerInscribe}
            >
              {uiText(lang, "Inscribe & Seal (1 season)", "Khắc Ấn (1 quý)", "绘符封印 (1季)")}
            </button>
          </span>
        </div>
      </WindowHostFooter>
    </>
  );
}
