/**
 * Sealing job step/resume/cancel and new Phù Bảo sealing controls extracted from
 * `TalismanArsenalTab.tsx` to keep production files well under the 600 LOC cap.
 */

import type { TalismanDetailView, TalismanItemDto } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  InlineSymbol,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { buildRefiningMultiCommand, clampMultiJobTier, getAllowedMultiJobTiers } from "../refining/refining_logic.js";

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
  readonly onPickSealMaterial: () => void;
  readonly onClearSealMaterials?: () => void;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "seal_glow" | "talisman",
    sfxCue?: "craft_talisman" | "sfx_talisman_brush_seal",
    opts?: { readonly verifyDrawCount?: boolean },
  ) => Promise<void>;
}

/** Sealing job step/resume/cancel or new Phù Bảo sealing controls (`RC15-8B-P1-03`, `RC16-8B-P1-07`). */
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
  onPickSealMaterial,
  onClearSealMaterials,
  onRunAction,
}: TalismanSealControlBarProps) {
  if (data.active_sealing_job !== null) {
    return (
      <div style={FILTER_ROW_STYLE}>
        <span
          style={{ display: "inline-flex" }}
          {...createTooltipTriggerProps({
            entityKey: "ui:talisman:seal:step",
            inlineFallback: buildInlineTooltip(
              "ui:talisman:seal:step",
              uiText(lang, "Step Sealing", "Tiến Hành Phong Ấn", "推进封印"),
              isSealingPaused
                ? uiText(lang, "Resume the paused sealing job before stepping.", "Hãy tiếp tục công việc phong ấn trước khi bước kế.", "请先恢复暂停的封印工序。")
                : uiText(lang, "Advance the active Phù Bảo sealing ritual by 1 season.", "Tiến thêm 1 quý trong nghi thức phong ấn Phù Bảo.", "将当前符宝封印工序推进1季。"),
            ),
          })}
        >
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={busyOrLocked || isSealingPaused}
            data-testid="btn-talisman-step-sealing"
            onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "refining_op", op: "multi_step", item_id: null, recipe_id: data.active_sealing_job, tier: null, material_ids: [], extra_key: null }), "seal_glow", "sfx_talisman_brush_seal")}
          >
            {uiText(lang, "Step Sealing (1 Season)", "Tiến Hành Phong Ấn (1 Quý)", "推进封印（1季）")}
          </button>
        </span>
        <span
          style={{ display: "inline-flex" }}
          {...createTooltipTriggerProps({
            entityKey: "ui:talisman:seal:resume",
            inlineFallback: buildInlineTooltip(
              "ui:talisman:seal:resume",
              uiText(lang, "Resume Sealing", "Tiếp Tục Phong Ấn", "继续封印"),
              !isSealingPaused
                ? uiText(lang, "Only available while the sealing job is paused.", "Chỉ khả dụng khi công việc phong ấn đang tạm dừng.", "仅在封印任务暂停时可用。")
                : uiText(lang, "Resume the paused Phù Bảo sealing ritual.", "Tiếp tục nghi thức phong ấn đang tạm dừng.", "恢复暂停的符宝封印。"),
            ),
          })}
        >
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={busyOrLocked || !isSealingPaused}
            data-testid="btn-talisman-continue-sealing"
            onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "refining_op", op: "multi_continue", item_id: null, recipe_id: data.active_sealing_job, tier: null, material_ids: [], extra_key: null }), "seal_glow", "sfx_talisman_brush_seal")}
          >
            {uiText(lang, "Resume Sealing", "Tiếp Tục Phong Ấn", "继续封印")}
          </button>
        </span>
        <button
          type="button"
          className="ttd-wood-btn"
          disabled={busyOrLocked}
          data-testid="btn-talisman-cancel-sealing"
          onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "talisman_op", op: "cancel_sealing_job", pattern_id: data.active_sealing_job, item_id: null, slot_index: null, flag: null }))}
        >
          {uiText(lang, "Cancel Sealing Job", "Hủy Công Việc Phong Ấn", "取消封印")}
        </button>
      </div>
    );
  }
  const meetsRealmReq = (data.player_realm_index ?? 0) >= 2;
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
      </div>
      <div style={{ ...FILTER_ROW_STYLE, alignItems: "flex-end" }}>
        <label style={{ display: "flex", flexDirection: "column", gap: 2 }}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Seal Tier", "Bậc Phong Ấn", "封印品阶")}</span>
          <select
            className="ttd-input"
            style={{ flex: "none", width: 70 }}
            value={selectedSealTier}
            disabled={busyOrLocked}
            aria-label={uiText(lang, "Phù Bảo sealing tier", "Bậc phong ấn Phù Bảo", "符宝封印品阶")}
            data-testid="talismans-seal-tier-select"
            onChange={(ev) => onSelectSealTier(clampMultiJobTier("seal_phu_bao", Number(ev.target.value)))}
          >
            {getAllowedMultiJobTiers("seal_phu_bao").map((t) => (
              <option key={t} value={t}>T{t}</option>
            ))}
          </select>
        </label>
        <label style={{ display: "flex", flexDirection: "column", gap: 2 }}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Source Talisman", "Lá Phù Gốc", "底符来源")}</span>
          <select
            className="ttd-input"
            style={{ flex: "none", maxWidth: 185 }}
            value={activeSealTalismanId}
            disabled={busyOrLocked}
            aria-label={uiText(lang, "Talisman to seal", "Lá phù để phong ấn", "选择封印符箓")}
            data-testid="talismans-seal-source-select"
            onChange={(ev) => onSelectSealTalisman(ev.target.value)}
          >
            <option value="">{uiText(lang, "Art-only / Auto-pick", "Chỉ pháp thuật / Tự chọn", "仅法术 / 自动选择")}</option>
            {sealableTalismans.map((tal) => (
              <option key={tal.item_id} value={tal.item_id}>{tal.name}</option>
            ))}
          </select>
        </label>
        <label style={{ display: "flex", flexDirection: "column", gap: 2 }}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Sealed Art", "Pháp Thuật Phong Ấn", "封印法术")}</span>
          <select
            className="ttd-input"
            style={{ flex: "none", maxWidth: 180 }}
            value={activeSealArtId}
            disabled={busyOrLocked}
            aria-label={uiText(lang, "Sealed combat art", "Pháp thuật phong ấn", "封印法术")}
            data-testid="talismans-seal-art-select"
            onChange={(ev) => onSelectSealArt(ev.target.value)}
          >
            <option value="">
              {sealableArts.length === 0
                ? uiText(lang, "No known sealable arts", "Chưa có pháp thuật phong ấn", "无已学可封印法术")
                : uiText(lang, "Auto-select known art", "Tự chọn pháp thuật", "自动选择法术")}
            </option>
            {sealableArts.map((a) => (
              <option key={a.id} value={a.id}>{a.name}</option>
            ))}
          </select>
        </label>
        <button
          type="button"
          className="ttd-wood-btn"
          disabled={busyOrLocked}
          data-testid="btn-talisman-pick-seal-material"
          onClick={onPickSealMaterial}
        >
          {uiText(lang, `Materials (${selectedSealMaterials.length})`, `Nguyên liệu (${selectedSealMaterials.length})`, `材料 (${selectedSealMaterials.length})`)}
        </button>
        {selectedSealMaterials.length > 0 && onClearSealMaterials !== undefined && (
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={busyOrLocked}
            aria-label={uiText(lang, "Clear sealing materials", "Xóa nguyên liệu phong ấn", "清空封印材料")}
            data-testid="btn-talisman-clear-seal-materials"
            onClick={onClearSealMaterials}
          >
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
              data.sealing_exhaustion_seasons > 0
                ? uiText(
                    lang,
                    `Sealing exhaustion: ${data.sealing_exhaustion_seasons} season(s) remaining.`,
                    `Suy kiệt phong ấn: còn ${data.sealing_exhaustion_seasons} mùa.`,
                    `封印疲惫：剩余 ${data.sealing_exhaustion_seasons} 季。`,
                  )
                : uiText(
                    lang,
                    "Seals a combat art or combat talisman into a Phù Bảo (requires Golden Core+; leave materials empty for auto-pick).",
                    "Phong ấn pháp thuật hoặc chiến phù thành Phù Bảo (cần Kết Đan+; để trống nguyên liệu để tự chọn).",
                    "将法术或战斗符箓封印为符宝（需结丹及以上；材料留空将自动挑选）。",
                  ),
            ),
          })}
        >
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={busyOrLocked || data.sealing_exhaustion_seasons > 0}
            data-testid="btn-talisman-seal-phu-bao"
            onClick={() =>
              void onRunAction(
                () =>
                  dispatchWindowCommand(
                    buildRefiningMultiCommand({
                      op: "multi_begin",
                      activeJob: null,
                      jobKind: "seal_phu_bao",
                      selectedTalismanId: activeSealTalismanId,
                      selectedTier: selectedSealTier,
                      selectedMaterials: selectedSealMaterials,
                      sealArtKey: activeSealArtId.length > 0 ? activeSealArtId : null,
                    }),
                  ),
                "seal_glow",
                "sfx_talisman_brush_seal",
              )
            }
          >
            {uiText(lang, "Seal Phù Bảo", "Phong Ấn Phù Bảo", "封印符宝")}
          </button>
        </span>
      </div>
    </div>
  );
}
