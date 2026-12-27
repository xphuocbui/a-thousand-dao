/**
 * Two-column T3 (37% browsable pattern cards) / T4 (63% selected template, quantitative
 * DRAW PREVIEW, horizontal-wrapping materials card & persistent Cinnabar Brush Desk) +
 * pinned T5 dark mahogany footer bar via `<WindowHostFooter>` (`W21-09-05..12`).
 */

import { useEffect, useMemo, useState } from "react";
import type { ItemCardDto, TalismanItemDto, TalismanPatternDto } from "@ttd/bridge-types";
import { WindowHostFooter } from "../../shell/WindowHostFooterContext.js";
import {
  FILTER_ROW_STYLE,
  InlineSymbol,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  SpiritStoneAmount,
  dispatchWindowCommand,
  isDocumentColorblind,
  resolveElementIcon,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  TALISMAN_SOCKET_STYLE,
  estimateTalismanDrawPreview,
  formatTalismanElementLabel,
  getCachedTalismanConfig,
  loadTalismanCatalogMeta,
  resolveTalismanIcon,
  sumQualifyingTalismanMaterialsLt,
  type TalismanCatalogMeta,
  type TalismanCategoryChipId,
} from "./talisman_helpers.js";
import { TalismanPatternListPane } from "./TalismanPatternListPane.js";
import { TalismanBrushDesk } from "./TalismanBrushDesk.js";
import { formatTalismanTierLabel } from "./TalismanArsenalTab.js";

export interface TalismanDrawCanvasProps {
  readonly patterns: readonly TalismanPatternDto[];
  readonly ownedTalismans?: readonly TalismanItemDto[];
  readonly ownedQualifyingMatLt?: number;
  readonly inventoryItems?: readonly ItemCardDto[];
  readonly materialRarityById?: ReadonlyMap<string, number>;
  readonly playerRealmIndex?: number;
  readonly selectedPatternId: string;
  readonly categoryFilter?: TalismanCategoryChipId;
  readonly searchFolded?: string;
  readonly onSelectPattern: (id: string) => void;
  readonly busyCmd: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "seal_glow" | "talisman",
    sfxCue?: "craft_talisman" | "sfx_talisman_brush_seal",
    opts?: { readonly verifyDrawCount?: boolean },
  ) => Promise<void>;
}

/** Renders the 37%/63% Talisman Draw workbench, quantitative preview, Brush Desk & T5 footer. */
export function TalismanDrawCanvas({
  patterns,
  ownedTalismans = [],
  ownedQualifyingMatLt: propsOwnedQualifyingMatLt,
  inventoryItems,
  materialRarityById,
  playerRealmIndex = 0,
  selectedPatternId,
  categoryFilter = "all",
  searchFolded = "",
  onSelectPattern,
  busyCmd,
  lang,
  onRunAction,
}: TalismanDrawCanvasProps) {
  const [selectedTier, setSelectedTier] = useState<number>(0);
  const [sealStampTick, setSealStampTick] = useState<number>(0);
  const [catalogMeta, setCatalogMeta] = useState<ReadonlyMap<string, TalismanCatalogMeta>>(() => new Map());

  useEffect(() => {
    let cancelled = false;
    void loadTalismanCatalogMeta().then((map) => {
      if (!cancelled) setCatalogMeta(map);
    });
    return () => {
      cancelled = true;
    };
  }, []);

  const ownedCountByPattern = useMemo(() => {
    const map = new Map<string, number>();
    for (const tal of ownedTalismans) {
      const key = tal.template_id ?? tal.item_id;
      map.set(key, (map.get(key) ?? 0) + Math.max(1, Math.round(tal.qty || 1)));
    }
    return map;
  }, [ownedTalismans]);

  const activePattern =
    patterns.find((p) => p.pattern_id === selectedPatternId) ?? patterns[0] ?? null;
  const activeMeta = activePattern !== null ? catalogMeta.get(activePattern.pattern_id) : undefined;
  const maxScaledTier =
    activePattern !== null && activePattern.is_scaled
      ? Math.max(0, Math.min(activePattern.max_tier, Math.trunc(playerRealmIndex)))
      : 0;

  useEffect(() => {
    setSelectedTier((prev) => Math.max(0, Math.min(maxScaledTier, prev)));
  }, [activePattern?.pattern_id, maxScaledTier]);

  const useCb = isDocumentColorblind();
  const activeZeroTier = activePattern !== null
    ? activePattern.is_scaled
      ? Math.min(maxScaledTier, selectedTier)
      : Math.max(0, activePattern.tier)
    : 0;
  const activeTierLabel = activePattern !== null
    ? activePattern.is_scaled
      ? `T${activeZeroTier + 1}`
      : formatTalismanTierLabel(activePattern.tier)
    : "T1";

  const cfg = getCachedTalismanConfig();
  const drawPreview = activePattern !== null
    ? estimateTalismanDrawPreview({
        isPhuBao: activePattern.is_phu_bao,
        minLevel: activePattern.min_level,
        zeroBasedTier: activeZeroTier,
        yieldBase: activeMeta?.yieldBase ?? 1,
        inkFrac: cfg.inkFrac,
        phuBaoInkFrac: cfg.phuBaoInkFrac,
        vMatTable: cfg.vMatTable,
        minRarityTable: cfg.minRarityTable,
        xpBaseTable: cfg.xpBaseTable,
      })
    : null;

  const ownedQualifyingMatLt = useMemo(() => {
    if (drawPreview === null) return null;
    if (inventoryItems !== undefined) {
      return sumQualifyingTalismanMaterialsLt(inventoryItems, drawPreview.minMatRarity, materialRarityById);
    }
    return propsOwnedQualifyingMatLt ?? null;
  }, [inventoryItems, drawPreview?.minMatRarity, materialRarityById, propsOwnedQualifyingMatLt]);
  const missingQualifyingMat =
    drawPreview !== null &&
    ownedQualifyingMatLt !== null &&
    ownedQualifyingMatLt < drawPreview.requiredMatValueLt;

  const triggerInscribe = (): void => {
    if (activePattern === null) return;
    setSealStampTick((t) => t + 1);
    void onRunAction(
      () =>
        dispatchWindowCommand({
          kind: "run_turn_verb",
          verb: { kind: "draw_talisman" },
          count: 1,
          target_id: activePattern.is_scaled
            ? `${activePattern.pattern_id}:${Math.min(maxScaledTier, selectedTier)}`
            : activePattern.pattern_id,
        }),
      "seal_glow",
      "sfx_talisman_brush_seal",
      { verifyDrawCount: true },
    );
  };

  return (
    <>
      <div
        style={{
          display: "grid",
          gridTemplateColumns: "minmax(280px, 0.37fr) minmax(0, 0.63fr)",
          gap: 12,
          alignItems: "start",
        }}
        data-testid="talisman-draw-stage"
      >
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
            <h3
              style={{
                margin: 0,
                fontFamily: "var(--ttd-font-heading)",
                fontSize: "var(--ttd-text-small)",
                fontWeight: 700,
                textTransform: "uppercase",
                letterSpacing: "0.06em",
                color: "var(--ttd-ink-gilt)",
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
                gap: 8,
              }}
            >
              <span>{uiText(lang, "Selected Talisman Pattern", "Phù Đồ Đang Chọn", "当前所选符图")}</span>
              <span style={PILL_BADGE_STYLE}>{activeTierLabel}</span>
            </h3>
            <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />

            {activePattern !== null && (
              <div
                style={{
                  display: "flex",
                  alignItems: "flex-start",
                  gap: 10,
                  padding: "8px 10px",
                  borderRadius: 2,
                  border: "1px solid var(--ttd-parchment-border)",
                  backgroundColor: "var(--ttd-parchment-base)",
                }}
              >
                <div style={{ ...TALISMAN_SOCKET_STYLE, width: 56, height: 56 }}>
                  <img
                    src={resolveTalismanIcon(activePattern.pattern_id, activePattern.is_phu_bao, activePattern.element)}
                    alt={activePattern.name}
                    width={46}
                    height={46}
                    decoding="sync"
                    style={{ objectFit: "contain" }}
                  />
                </div>
                <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
                  <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-large)" }}>
                    {activePattern.name}
                  </strong>
                  <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {activePattern.element.trim().length > 0 ? (
                      <img src={resolveElementIcon(activePattern.element, useCb)} alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
                    ) : (
                      <InlineSymbol id="bullet_seal" size={14} />
                    )}
                    <span>
                      {formatTalismanElementLabel(activePattern.element, lang)} · {activeTierLabel} ·{" "}
                      {activePattern.known
                        ? uiText(lang, "Known", "Đã học", "已掌握")
                        : uiText(lang, "Locked", "Khóa", "未解锁")}
                    </span>
                  </div>
                  {activeMeta !== undefined && activeMeta.desc.length > 0 && (
                    <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", whiteSpace: "normal", overflowWrap: "break-word" }}>
                      {activeMeta.desc}
                    </p>
                  )}
                </div>
              </div>
            )}

            {activePattern !== null && activePattern.is_scaled && (
              <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
                <span style={SUBTLE_LABEL_STYLE}>
                  {uiText(lang, "Draw Tier (from your Realm):", "Bậc họa phù (theo cảnh giới):", "绘制品阶（依当前境界）：")}
                </span>
                <div
                  style={FILTER_ROW_STYLE}
                  role="group"
                  aria-label={uiText(lang, "Draw Tier", "Bậc họa phù", "绘制品阶")}
                  data-testid="talisman-draw-tier-select"
                >
                  {Array.from({ length: maxScaledTier + 1 }, (_, t) => (
                    <button
                      key={t}
                      type="button"
                      className={`ttd-v1-tab ${Math.min(maxScaledTier, selectedTier) === t ? "ttd-v1-tab-active" : ""}`}
                      style={{ minHeight: 24, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
                      onClick={() => setSelectedTier(t)}
                    >
                      T{t + 1}
                    </button>
                  ))}
                </div>
              </div>
            )}
          </section>

          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 10 }}>
            <section style={PANEL_SECTION_STYLE} data-testid="talisman-draw-preview-card">
              <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
                <h4 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, textTransform: "uppercase", letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)" }}>
                  {uiText(lang, "Draw Preview", "Dự Tính Họa Phù", "绘制预览")}
                </h4>
                <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  {uiText(lang, "Phù Đạo", "Phù Đạo", "符道")} Lv.{drawPreview?.minSkillLevel ?? 0}+
                </span>
              </div>
              <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />
              {drawPreview !== null && (
                <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6, fontSize: "var(--ttd-text-xs)" }}>
                  <div>
                    <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Est. Ink Cost", "Chi phí Chu Sa", "预估朱砂耗费")}</div>
                    <strong style={{ color: "var(--ttd-ink-gilt)" }} data-testid="talisman-preview-ink-cost">
                      <SpiritStoneAmount amount={drawPreview.inkCostLt} mode="icon_unit" size={14} />
                    </strong>
                  </div>
                  <div>
                    <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Baseline Odds", "Tỷ lệ cơ bản", "基准成功率")}</div>
                    <strong
                      data-testid="talisman-preview-success"
                      style={{ color: drawPreview.estSuccessPct >= 60 ? "var(--ttd-delta-pos)" : "var(--ttd-ink-gilt)" }}
                    >
                      ~{drawPreview.estSuccessPct}%
                    </strong>
                  </div>
                  <div>
                    <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Expected Yield", "Sản lượng dự kiến", "预期产出")}</div>
                    <strong style={{ color: "var(--ttd-ink-dark)" }} data-testid="talisman-preview-yield">
                      {drawPreview.yieldMin === drawPreview.yieldMax
                        ? `${drawPreview.yieldMin}`
                        : `${drawPreview.yieldMin}–${drawPreview.yieldMax}`}{" "}
                      {uiText(lang, "sheet(s)", "lá", "张")}
                    </strong>
                  </div>
                  <div>
                    <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Phù Đạo XP", "Kinh nghiệm Phù Đạo", "符道经验")}</div>
                    <strong style={{ color: "var(--ttd-ink-dark)" }} data-testid="talisman-preview-xp">
                      +{drawPreview.xpGain} XP
                    </strong>
                  </div>
                  <div style={{ gridColumn: "1 / -1" }} data-testid="talisman-preview-mat-floor">
                    <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Materials Required", "Nguyên liệu cần", "所需材料")}</div>
                    <strong style={{ color: missingQualifyingMat ? "var(--ttd-delta-neg)" : "var(--ttd-ink-dark)" }}>
                      {ownedQualifyingMatLt !== null ? `${ownedQualifyingMatLt} / ` : ""}
                      {drawPreview.requiredMatValueLt} LT ({uiText(lang, `rarity >= ${drawPreview.minMatRarity}`, `phẩm >= ${drawPreview.minMatRarity}`, `品阶 >= ${drawPreview.minMatRarity}`)})
                    </strong>
                  </div>
                </div>
              )}
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                {activePattern !== null && activePattern.is_phu_bao
                  ? uiText(lang, "Phù Bảo cannot be drawn here — use Seal Phù Bảo (requires Golden Core+).", "Phù Bảo không thể họa ở đây — hãy dùng Phong Ấn Phù Bảo (cần Kết Đan+).", "符宝无法在此绘制——请使用封印符宝（需结丹及以上）。")
                  : activePattern !== null && !activePattern.known
                    ? uiText(lang, "Study this pattern scroll in the Arsenal tab before inscribing.", "Hãy lĩnh ngộ phù đồ này trong tab Phù Khố trước.", "请先在符库页签研习此符图。")
                    : uiText(lang, "Final odds adjust for Phù Đạo skill, Soul, Water root & Talisman Altar level on inscription.", "Tỷ lệ cuối điều chỉnh theo Phù Đạo, Thần Hồn, Thủy căn và Phù Án khi hạ bút.", "最终成功率将于落笔时依符道、神魂、水灵根与符案等级结算。")}
              </div>
            </section>

            <section style={{ ...PANEL_SECTION_STYLE, minWidth: 0 }} data-testid="talisman-materials-card">
              <h4 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, textTransform: "uppercase", letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)" }}>
                {uiText(lang, "Materials & Catalyst", "Giấy Phù & Chu Sa", "符纸与朱砂")}
              </h4>
              <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />
              <div
                style={{
                  display: "flex",
                  flexDirection: "column",
                  gap: 6,
                  minWidth: 0,
                  whiteSpace: "normal",
                  overflowWrap: "break-word",
                  wordBreak: "normal",
                  fontSize: "var(--ttd-text-compact)",
                  color: "var(--ttd-ink-dark)",
                }}
              >
                <div style={{ minWidth: 0, whiteSpace: "normal", overflowWrap: "break-word" }}>
                  <strong>{uiText(lang, "Structural Substrate:", "Giấy phù nền:", "基础符纸：")}</strong>{" "}
                  <span>
                    {uiText(lang, "Auto-selected talisman paper & cinnabar ink matching tier.", "Tự chọn giấy phù và chu sa tương ứng với bậc vẽ.", "自动匹配对应品阶的符纸与朱砂。")}
                  </span>
                </div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", minWidth: 0, whiteSpace: "normal", overflowWrap: "break-word" }}>
                  {uiText(
                    lang,
                    "Time spent: 1 season per inscription. Phù Bảo sealing uses the dedicated Sealing Bench below.",
                    "Thời gian tiêu hao: 1 quý mỗi lần họa phù. Phong ấn Phù Bảo thực hiện ở Đài Phong Ấn bên dưới.",
                    "耗时：每次绘符1季。符宝封印请使用下方封印台。",
                  )}
                </div>
              </div>
            </section>
          </div>

          <TalismanBrushDesk
            patternKey={activePattern?.pattern_id ?? ""}
            sealStampTick={sealStampTick}
            lang={lang}
          />
        </div>
      </div>

      <WindowHostFooter>
        <div
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 12,
            width: "100%",
            flexWrap: "wrap",
          }}
          data-testid="talisman-t5-footer"
        >
          <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-gold-text)", display: "inline-flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
            {activePattern !== null ? (
              <>
                <span>{activePattern.name} ({activeTierLabel}) · {uiText(lang, "1 season", "1 quý", "1季")}</span>
                {drawPreview !== null && (
                  <SpiritStoneAmount amount={drawPreview.inkCostLt} mode="icon_unit" size={14} />
                )}
              </>
            ) : (
              uiText(lang, "Select a talisman pattern to begin.", "Chọn phù đồ để bắt đầu.", "请选择一种符图。")
            )}
          </span>
          <span
            style={{ display: "inline-flex" }}
            {...createTooltipTriggerProps({
              entityKey: "ui:talisman:footer:inscribe",
              inlineFallback: buildInlineTooltip(
                "ui:talisman:footer:inscribe",
                uiText(lang, "Inscribe & Seal", "Khắc Ấn Họa Phù", "绘符封印"),
                activePattern !== null && activePattern.is_phu_bao
                  ? uiText(lang, "Seal Phù Bảo in the Sealing Bench below.", "Dùng Đài Phong Ấn Phù Bảo bên dưới.", "请使用下方符宝封印台。")
                  : activePattern !== null && !activePattern.known
                    ? uiText(lang, "Pattern is not yet known.", "Chưa lĩnh ngộ phù đồ này.", "尚未掌握此符图。")
                    : missingQualifyingMat && drawPreview !== null && ownedQualifyingMatLt !== null
                      ? uiText(
                          lang,
                          `Requires ${drawPreview.requiredMatValueLt} LT in rarity >= ${drawPreview.minMatRarity} materials (you have ${ownedQualifyingMatLt} LT).`,
                          `Cần ${drawPreview.requiredMatValueLt} LT nguyên liệu phẩm >= ${drawPreview.minMatRarity} (hiện có ${ownedQualifyingMatLt} LT).`,
                          `需要至少 ${drawPreview.requiredMatValueLt} 灵石的 ${drawPreview.minMatRarity} 阶及以上材料（当前 ${ownedQualifyingMatLt} 灵石）。`,
                        )
                      : uiText(lang, "Spends 1 season and ink spirit stones.", "Tiêu hao 1 quý và linh thạch chu sa.", "消耗1季与朱砂灵石。"),
              ),
            })}
          >
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={busyCmd || activePattern === null || !activePattern.known || activePattern.is_phu_bao || missingQualifyingMat}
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
