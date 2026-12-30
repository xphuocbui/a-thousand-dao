/**
 * Sealing job step/resume/cancel and new Phù Bảo sealing controls (`talismans/`).
 *
 * CRITICAL audit #7: Clicking `Seal Phù Bảo` now opens `<TalismanConfirmSealModal>`
 * (Cancel-first confirmation dialog with before->after table, expected outcome, and
 * 7 stop triggers) instead of dispatching `multi_begin` immediately.
 */

import { useState } from "react";
import type { ItemCardDto, TalismanDetailView, TalismanItemDto } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  InlineSymbol,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  SpiritStoneAmount,
  formatNum,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { buildRefiningMultiCommand, clampMultiJobTier, getAllowedMultiJobTiers } from "../refining/refining_logic.js";
import { TalismanConfirmSealModal } from "./TalismanConfirmSealModal.js";
import {
  buildSealConfirmPreview,
  deriveTalismanCrafterStats,
  findPhuBaoQuote,
  sealBlockReason,
  summarizeSealMaterials,
  type RunTalismanAction,
  type TalismanCrafterStats,
} from "./talisman_preview_logic.js";

export interface TalismanSealControlBarProps {
  readonly data: TalismanDetailView;
  readonly lang: UiLang;
  readonly busyOrLocked: boolean;
  readonly isSealingPaused: boolean;
  readonly sealableTalismans: readonly TalismanItemDto[];
  readonly activeSealTalismanId: string;
  readonly onSelectSealTalisman: (id: string) => void;
  readonly selectedSealTier: number;
  readonly onSelectSealTier: (tier: number) => void;
  readonly sealableArts: ReadonlyArray<{ readonly id: string; readonly name: string }>;
  readonly activeSealArtId: string;
  readonly onSelectSealArt: (id: string) => void;
  readonly selectedSealMaterials: readonly string[];
  readonly selectedSealMaterialItems?: readonly ItemCardDto[];
  readonly crafter?: TalismanCrafterStats;
  readonly onPickSealMaterial: () => void;
  readonly onClearSealMaterials?: () => void;
  readonly materialRarityById?: ReadonlyMap<string, number>;
  /** Value of owned materials at or above a rarity floor, which the server can auto-pick. */
  readonly ownedSealMaterialLt?: (minRarity: number) => number;
  readonly onRunAction: RunTalismanAction;
}

/** Sealing job controls + Cancel-first `TalismanConfirmSealModal`. */
export function TalismanSealControlBar({
  data,
  lang,
  busyOrLocked,
  isSealingPaused,
  sealableTalismans,
  activeSealTalismanId,
  onSelectSealTalisman,
  selectedSealTier,
  onSelectSealTier,
  sealableArts,
  activeSealArtId,
  onSelectSealArt,
  selectedSealMaterials,
  selectedSealMaterialItems = [],
  crafter,
  onPickSealMaterial,
  onClearSealMaterials,
  materialRarityById,
  ownedSealMaterialLt,
  onRunAction,
}: TalismanSealControlBarProps) {
  const [confirmOpen, setConfirmOpen] = useState(false);
  const effectiveCrafter = crafter ?? deriveTalismanCrafterStats(null);

  if (data.active_sealing_job !== null) {
    return (
      <div style={FILTER_ROW_STYLE}>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-commit"
          disabled={busyOrLocked || isSealingPaused}
          data-testid="btn-talisman-step-sealing"
          onClick={() => void onRunAction({ commands: [{ kind: "refining_op", op: "multi_step", item_id: null, recipe_id: data.active_sealing_job, tier: null, material_ids: [], extra_key: null }], fxCue: "seal_glow", sfxCue: "sfx_talisman_brush_seal" })}
        >
          {uiText(lang, "Step Sealing (1 Season)", "Tiến Hành Phong Ấn (1 Quý)", "推进封印（1季）")}
        </button>
        <button
          type="button"
          className="ttd-wood-btn"
          disabled={busyOrLocked || !isSealingPaused}
          data-testid="btn-talisman-continue-sealing"
          onClick={() => void onRunAction({ commands: [{ kind: "refining_op", op: "multi_continue", item_id: null, recipe_id: data.active_sealing_job, tier: null, material_ids: [], extra_key: null }], fxCue: "seal_glow", sfxCue: "sfx_talisman_brush_seal" })}
        >
          {uiText(lang, "Resume Sealing", "Tiếp Tục Phong Ấn", "继续封印")}
        </button>
        <button
          type="button"
          className="ttd-wood-btn"
          disabled={busyOrLocked}
          data-testid="btn-talisman-cancel-sealing"
          onClick={() => void onRunAction({ commands: [{ kind: "talisman_op", op: "cancel_sealing_job", pattern_id: data.active_sealing_job, item_id: null, slot_index: null, flag: null }] })}
        >
          {uiText(lang, "Cancel Sealing Job", "Hủy Công Việc Phong Ấn", "取消封印")}
        </button>
      </div>
    );
  }

  const quote = findPhuBaoQuote(data.phu_bao_quotes, selectedSealTier);
  const meetsRealmReq = (data.player_realm_index ?? 0) >= 2;
  const artLabel = sealableArts.find((a) => a.id === activeSealArtId)?.name
    ?? uiText(lang, "Auto-selected known art", "Tự chọn pháp thuật đã học", "自动选择已学法术");
  const slotted = summarizeSealMaterials(selectedSealMaterialItems, quote?.min_rarity ?? 1, materialRarityById);
  const blockReason = sealBlockReason({
    quote,
    exhaustionSeasons: data.sealing_exhaustion_seasons,
    sealableArtCount: sealableArts.length,
    slotted,
    slottedCount: selectedSealMaterialItems.length,
    ownedMaterialValueLt: ownedSealMaterialLt === undefined ? Number.POSITIVE_INFINITY : ownedSealMaterialLt(quote?.min_rarity ?? 1),
    lang,
  });
  const sealPreview = quote === null ? null : buildSealConfirmPreview({
    quote,
    artName: artLabel,
    elementName: uiText(lang, "Set by the art", "Theo pháp thuật", "由法术决定"),
    slotted,
    slottedStacks: new Set(selectedSealMaterials).size,
    crafter: effectiveCrafter,
    lang,
  });

  const executeSeal = (): void => {
    setConfirmOpen(false);
    void onRunAction({
      commands: [buildRefiningMultiCommand({
        op: "multi_begin",
        activeJob: null,
        jobKind: "seal_phu_bao",
        selectedTalismanId: activeSealTalismanId,
        selectedTier: selectedSealTier,
        selectedMaterials: selectedSealMaterials,
        sealArtKey: activeSealArtId.length > 0 ? activeSealArtId : null,
      })],
      fxCue: "seal_glow",
      sfxCue: "sfx_talisman_brush_seal",
    });
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
      <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
        <span
          style={{
            ...PILL_BADGE_STYLE,
            borderColor: meetsRealmReq ? "var(--ttd-jade)" : "var(--ttd-brass-dim)",
            color: meetsRealmReq ? "var(--ttd-delta-pos)" : "var(--ttd-ink-muted)",
          }}
          data-testid="talisman-seal-realm-badge"
        >
          {meetsRealmReq
            ? uiText(lang, "Golden Core+ Ready", "Đủ điều kiện Kết Đan+", "已达结丹及以上要求")
            : uiText(lang, "Requires Golden Core+ (Realm 3)", "Cần Kết Đan trở lên", "需要结丹及以上境界")}
        </span>
        {quote !== null && (
          <span data-testid="talisman-seal-quote-strip" style={{ display: "inline-flex", alignItems: "center", flexWrap: "wrap", gap: "2px 12px", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}>
            <span>{uiText(lang, "Base chance", "Tỷ lệ gốc", "基础成功率")} <strong>{formatNum(quote.base_odds_pct, 1)}%</strong></span>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>{uiText(lang, "Ink", "Chu sa", "朱砂")} <SpiritStoneAmount amount={quote.ink_escrow_lt} mode="icon_unit" size={13} /></span>
            <span>{uiText(lang, "Materials", "Nguyên liệu", "材料")} <strong>{formatNum(quote.v_mat_req, 0)} LT (R{quote.min_rarity}+)</strong></span>
            <span data-testid="talisman-seal-quote-charges">{uiText(lang, "Charges", "Số lần dùng", "可用次数")} <strong>{quote.max_charges}</strong></span>
            <span data-testid="talisman-seal-quote-cpb">{uiText(lang, "Art coefficient", "Hệ số pháp thuật", "法术系数")} <strong>×{quote.c_pb_min.toFixed(1)}–{quote.c_pb_max.toFixed(1)}</strong></span>
            <span>{uiText(lang, `${quote.seasons} seasons`, `${quote.seasons} mùa`, `${quote.seasons} 季`)}</span>
          </span>
        )}
      </div>

      <div style={{ ...FILTER_ROW_STYLE, alignItems: "flex-end" }}>
        <label style={{ display: "flex", flexDirection: "column", gap: 2 }}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Seal Tier", "Bậc Phong Ấn", "封印品阶")}</span>
          <select className="ttd-input" style={{ flex: "none", width: 70 }} value={selectedSealTier} disabled={busyOrLocked} aria-label={uiText(lang, "Phù Bảo sealing tier", "Bậc phong ấn Phù Bảo", "符宝封印品阶")} data-testid="talismans-seal-tier-select" onChange={(ev) => onSelectSealTier(clampMultiJobTier("seal_phu_bao", Number(ev.target.value)))}>
            {getAllowedMultiJobTiers("seal_phu_bao").map((t) => <option key={t} value={t}>T{t}</option>)}
          </select>
        </label>
        <label style={{ display: "flex", flexDirection: "column", gap: 2 }}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Source Talisman", "Lá Phù Gốc", "底符来源")}</span>
          <select className="ttd-input" style={{ flex: "none", maxWidth: 185 }} value={activeSealTalismanId} disabled={busyOrLocked} aria-label={uiText(lang, "Talisman to seal", "Lá phù để phong ấn", "选择封印符箓")} data-testid="talismans-seal-source-select" onChange={(ev) => onSelectSealTalisman(ev.target.value)}>
            <option value="">{uiText(lang, "Art-only / Auto-pick", "Chỉ pháp thuật / Tự chọn", "仅法术 / 自动选择")}</option>
            {sealableTalismans.map((tal) => <option key={tal.item_id} value={tal.item_id}>{tal.name}</option>)}
          </select>
        </label>
        <label style={{ display: "flex", flexDirection: "column", gap: 2 }}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Sealed Art", "Pháp Thuật Phong Ấn", "封印法术")}</span>
          <select className="ttd-input" style={{ flex: "none", maxWidth: 180 }} value={activeSealArtId} disabled={busyOrLocked} aria-label={uiText(lang, "Sealed combat art", "Pháp thuật phong ấn", "封印法术")} data-testid="talismans-seal-art-select" onChange={(ev) => onSelectSealArt(ev.target.value)}>
            <option value="">{sealableArts.length === 0 ? uiText(lang, "No known sealable arts", "Chưa có pháp thuật phong ấn", "无已学可封印法术") : uiText(lang, "Auto-select known art", "Tự chọn pháp thuật", "自动选择法术")}</option>
            {sealableArts.map((a) => <option key={a.id} value={a.id}>{a.name}</option>)}
          </select>
        </label>
        <button type="button" className="ttd-wood-btn" disabled={busyOrLocked} data-testid="btn-talisman-pick-seal-material" onClick={onPickSealMaterial}>
          {uiText(lang, `Materials (${selectedSealMaterials.length})`, `Nguyên liệu (${selectedSealMaterials.length})`, `材料 (${selectedSealMaterials.length})`)}
        </button>
        {selectedSealMaterials.length > 0 && onClearSealMaterials !== undefined && (
          <button type="button" className="ttd-wood-btn" disabled={busyOrLocked} aria-label={uiText(lang, "Clear sealing materials", "Xóa nguyên liệu phong ấn", "清空封印材料")} data-testid="btn-talisman-clear-seal-materials" onClick={onClearSealMaterials}>
            <InlineSymbol id="cross_no" size={14} />
          </button>
        )}
        <span
          style={{ display: "inline-flex" }}
          {...createTooltipTriggerProps({
            entityKey: "ui:talisman:seal:begin",
            inlineFallback: buildInlineTooltip(
              "ui:talisman:seal:begin",
              uiText(lang, "Seal Phù Bảo", "Phong Ấn Phù Bảo", "封印符宝"),
              blockReason ?? uiText(lang, "Opens confirmation dialog with cost, lifespan, odds & stop triggers.", "Mở hộp thoại xác nhận chi phí, thọ nguyên, tỷ lệ và điều kiện dừng.", "打开包含消耗、寿元、成功率与中断条件的确认弹窗。"),
            ),
          })}
        >
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={busyOrLocked || blockReason !== null}
            data-testid="btn-talisman-seal-phu-bao"
            onClick={() => setConfirmOpen(true)}
          >
            {uiText(lang, "Seal Phù Bảo...", "Phong Ấn Phù Bảo...", "封印符宝...")}
          </button>
        </span>
      </div>
      {blockReason !== null && (
        <div data-testid="talisman-seal-block-reason" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)" }}>{blockReason}</div>
      )}

      {confirmOpen && sealPreview !== null && (
        <TalismanConfirmSealModal
          preview={sealPreview}
          busy={busyOrLocked}
          lang={lang}
          onCancel={() => setConfirmOpen(false)}
          onConfirm={executeSeal}
        />
      )}
    </div>
  );
}
