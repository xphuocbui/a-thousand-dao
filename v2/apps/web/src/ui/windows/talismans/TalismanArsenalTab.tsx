/**
 * Talisman Arsenal (Phù Khố) & Wards/Guards (Hộ Thân) tabs for Talisman Hall.
 */

import { useState } from "react";
import type { ItemCardDto, TalismanDetailView, TalismanItemDto } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  humanizeSlug,
  isDocumentColorblind,
  resolveElementIcon,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  GUARD_OPTIONS,
  TALISMAN_CARD_STYLE,
  TALISMAN_SOCKET_STYLE,
  VALID_UTILITY_CONTEXTS,
  buildTalismanGuardCommand,
  buildUnslotTalismanCommand,
  formatTalismanTierLabel,
  resolveTalismanIcon,
} from "./talisman_helpers.js";
import { normalizeTalismanGuardRule } from "./talisman_logic.js";
import { buildRefiningMultiCommand, clampMultiJobTier, getAllowedMultiJobTiers } from "../refining/refining_logic.js";

export { buildTalismanGuardCommand, buildUnslotTalismanCommand, formatTalismanTierLabel };

/** Returns valid utility contexts for a talisman matching Rust `refining_talisman_guards.rs:526-532` (`RC15-8B-P1-03`). */
export function getAllowedUtilityContextsForTalisman(
  tal: Pick<TalismanItemDto, "is_phu_bao" | "template_id" | "use_kind">,
): readonly string[] {
  if (tal.is_phu_bao) return [];
  const tpl = (tal.template_id ?? "").trim().toLowerCase();
  const uk = (tal.use_kind ?? "").trim().toLowerCase();
  return VALID_UTILITY_CONTEXTS.filter((ctx) => {
    if (ctx === "breakthrough") return tpl === "pha_canh" || uk === "breakthrough";
    if (ctx === "evade") return uk === "evade";
    if (ctx === "conceal") return uk === "conceal";
    if (ctx === "travel") return uk === "travel" || uk === "conceal";
    if (ctx === "event") return uk === "evade" || uk === "conceal" || uk === "event";
    return uk === ctx;
  });
}

export interface TalismanArsenalTabProps {
  readonly data: TalismanDetailView;
  readonly patternScrolls: readonly ItemCardDto[];
  readonly busyCmd: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "seal_glow" | "talisman",
    sfxCue?: "craft_talisman" | "sfx_talisman_brush_seal",
    opts?: { readonly verifyDrawCount?: boolean },
  ) => Promise<void>;
}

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
  readonly onRunAction: TalismanArsenalTabProps["onRunAction"];
}

/** Sealing job step/resume/cancel or new Phù Bảo sealing controls (`RC15-8B-P1-03`). */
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
        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-commit"
          disabled={busyOrLocked || isSealingPaused}
          title={isSealingPaused ? uiText(lang, "Resume the paused sealing job before stepping.", "Hãy tiếp tục công việc phong ấn trước khi bước kế.", "请先恢复暂停的封印工序。") : undefined}
          data-testid="btn-talisman-step-sealing"
          onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "refining_op", op: "multi_step", item_id: null, recipe_id: data.active_sealing_job, tier: null, material_ids: [], extra_key: null }), "seal_glow", "sfx_talisman_brush_seal")}
        >
          {uiText(lang, "Step Sealing (1 Season)", "Tiến Hành Phong Ấn (1 Quý)", "推进封印（1季）")}
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={busyOrLocked || !isSealingPaused}
          title={!isSealingPaused ? uiText(lang, "Only available while the sealing job is paused.", "Chỉ khả dụng khi công việc phong ấn đang tạm dừng.", "仅在封印任务暂停时可用。") : undefined}
          data-testid="btn-talisman-continue-sealing"
          onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "refining_op", op: "multi_continue", item_id: null, recipe_id: data.active_sealing_job, tier: null, material_ids: [], extra_key: null }), "seal_glow", "sfx_talisman_brush_seal")}
        >
          {uiText(lang, "Resume Sealing", "Tiếp Tục Phong Ấn", "继续封印")}
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={busyOrLocked}
          data-testid="btn-talisman-cancel-sealing"
          onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "talisman_op", op: "cancel_sealing_job", pattern_id: data.active_sealing_job, item_id: null, slot_index: null, flag: null }))}
        >
          {uiText(lang, "Cancel Sealing Job", "Hủy Công Việc Phong Ấn", "取消封印")}
        </button>
      </div>
    );
  }
  return (
    <div style={FILTER_ROW_STYLE}>
      <select
        className="ttd-input"
        style={{ flex: "none", width: 64 }}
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
      <select
        className="ttd-input"
        style={{ flex: "none", maxWidth: 180 }}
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
      <select
        className="ttd-input"
        style={{ flex: "none", maxWidth: 170 }}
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
      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        disabled={busyOrLocked}
        data-testid="btn-talisman-pick-seal-material"
        onClick={onPickSealMaterial}
      >
        {uiText(lang, `Materials (${selectedSealMaterials.length})`, `Nguyên liệu (${selectedSealMaterials.length})`, `材料 (${selectedSealMaterials.length})`)}
      </button>
      {selectedSealMaterials.length > 0 && onClearSealMaterials !== undefined && (
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={busyOrLocked}
          data-testid="btn-talisman-clear-seal-materials"
          onClick={onClearSealMaterials}
        >
          ✕
        </button>
      )}
      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        disabled={busyOrLocked}
        data-testid="btn-talisman-seal-phu-bao"
        title={uiText(
          lang,
          "Seals a combat art or combat talisman into a Phù Bảo (leave materials empty for auto-pick).",
          "Phong ấn pháp thuật hoặc chiến phù thành Phù Bảo (để trống nguyên liệu để tự chọn).",
          "将法术或战斗符箓封印为符宝（材料留空将自动挑选）。",
        )}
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
    </div>
  );
}

/** Displays all known/locked talisman patterns with real painted icons and study/slot actions. */
export function TalismanArsenalTab({
  data,
  patternScrolls,
  busyCmd,
  lang,
  onRunAction,
}: TalismanArsenalTabProps) {
  const useCb = isDocumentColorblind();
  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Talisman Arsenal & Patterns", "Phù Khố & Đồ Phổ")}</span>
        <span style={SUBTLE_LABEL_STYLE}>{data.patterns.length}</span>
      </h3>
      {data.patterns.length === 0 ? (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "No talisman patterns loaded.", "Chưa có phù đồ nào.")}
        </div>
      ) : (
        <div
          style={{
            display: "grid",
            gridTemplateColumns: "repeat(auto-fill, minmax(260px, 1fr))",
            gap: 8,
          }}
        >
          {data.patterns.map((pat) => (
            <div key={pat.pattern_id} style={TALISMAN_CARD_STYLE} data-testid={`talisman-pattern-${pat.pattern_id}`}>
              <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
                <div style={{ display: "flex", alignItems: "center", gap: 8, minWidth: 0 }}>
                  <div style={TALISMAN_SOCKET_STYLE}>
                    <img
                      src={resolveTalismanIcon(pat.pattern_id, pat.is_phu_bao, pat.element)}
                      alt={pat.name}
                      width={34}
                      height={34}
                      style={{ objectFit: "contain" }}
                    />
                  </div>
                  <div style={{ minWidth: 0 }}>
                    <strong style={{ color: pat.is_phu_bao ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)" }}>
                      {pat.name}
                    </strong>
                    <div style={{ display: "flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      <img src={resolveElementIcon(pat.element, useCb)} alt="" aria-hidden="true" width={12} height={12} />
                      <span>{humanizeSlug(pat.element)} · {formatTalismanTierLabel(pat.tier)}</span>
                    </div>
                  </div>
                </div>
                <span style={PILL_BADGE_STYLE}>
                  {pat.is_phu_bao ? "Phù Bảo" : pat.known ? uiText(lang, "Known", "Đã học") : uiText(lang, "Locked", "Khóa")}
                </span>
              </div>
              <div style={FILTER_ROW_STYLE}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busyCmd || !pat.known || pat.is_phu_bao}
                  title={
                    pat.is_phu_bao
                      ? uiText(lang, "Use Seal Phù Bảo to craft a Phù Bảo.", "Hãy dùng Phong Ấn Phù Bảo.")
                      : !pat.known
                        ? uiText(lang, "Study the matching pattern scroll first.", "Cần lĩnh ngộ quyển phù đồ trước.")
                        : uiText(lang, "Spends 1 season.", "Tốn 1 quý.")
                  }
                  onClick={() =>
                    void onRunAction(
                      () =>
                        dispatchWindowCommand({
                          kind: "run_turn_verb",
                          verb: { kind: "draw_talisman" },
                          count: 1,
                          target_id: pat.pattern_id,
                        }),
                      "seal_glow",
                      "sfx_talisman_brush_seal",
                      { verifyDrawCount: true },
                    )
                  }
                >
                  {uiText(lang, "Draw (1s)", "Họa phù")}
                </button>
                {(() => {
                  const ownedMatching = data.talismans.some(
                    (t) =>
                      t.charges > 0 &&
                      !t.reserved &&
                      !t.consigned &&
                      (t.template_id === pat.pattern_id ||
                        t.item_id === pat.pattern_id ||
                        t.name.toLowerCase() === pat.name.toLowerCase()),
                  );
                  return (
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busyCmd || !ownedMatching}
                      title={
                        !ownedMatching
                          ? uiText(lang, "No owned talisman of this pattern to slot.", "Chưa có lá phù này trong hành trang để gắn.")
                          : undefined
                      }
                      onClick={() =>
                        void onRunAction(
                          () =>
                            dispatchWindowCommand({
                              kind: "craft_action",
                              action: "slot_talisman",
                              recipe_id: pat.pattern_id,
                              qty: 1,
                              target_item_id: null,
                            }),
                          "talisman",
                          "craft_talisman",
                        )
                      }
                    >
                      {uiText(lang, "Slot", "Gắn ô")}
                    </button>
                  );
                })()}
                {(() => {
                  const scroll =
                    patternScrolls.find((s) => s.template_id === pat.pattern_id) ?? null;
                  return (
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busyCmd || scroll === null}
                      title={
                        scroll === null
                          ? uiText(lang, "Requires owning the matching pattern scroll.", "Cần sở hữu quyển phù đồ tương ứng.")
                          : undefined
                      }
                      onClick={() => {
                        if (scroll === null) return;
                        void onRunAction(() =>
                          dispatchWindowCommand({
                            kind: "talisman_op",
                            op: "learn_talisman_pattern",
                            pattern_id: pat.pattern_id,
                            item_id: scroll.id,
                            slot_index: null,
                            flag: null,
                          }),
                        );
                      }}
                    >
                      {uiText(lang, "Study", "Lĩnh ngộ")}
                    </button>
                  );
                })()}
              </div>
            </div>
          ))}
        </div>
      )}
    </section>
  );
}

/** Displays owned talismans, charge meters, utility toggles, and guard trigger rules. */
export function TalismanGuardsTab({
  data,
  busyCmd,
  lang,
  onRunAction,
}: TalismanArsenalTabProps) {
  const [contexts, setContexts] = useState<Readonly<Record<string, string>>>({});
  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Wards, Guards & Owned Talismans", "Hộ Thân & Phù Đang Giữ")}</span>
        <span style={SUBTLE_LABEL_STYLE}>{data.talismans.length}</span>
      </h3>
      {data.talismans.length === 0 ? (
        <div style={NOTICE_STYLE} data-testid="talismans-owned-empty">
          {uiText(lang, "No crafted talismans in inventory yet.", "Chưa có lá phù nào trong hành trang.")}
        </div>
      ) : (
        <div style={LIST_STACK_STYLE}>
          {data.talismans.map((tal) => {
            const chargePct =
              tal.max_charges > 0
                ? Math.max(0, Math.min(100, Math.round((tal.charges / tal.max_charges) * 100)))
                : 0;
            const allowedUtilCtxs = getAllowedUtilityContextsForTalisman(tal);
            const rawCtx = contexts[tal.item_id] ?? tal.active_contexts[0] ?? allowedUtilCtxs[0] ?? "";
            const utilCtx = allowedUtilCtxs.includes(rawCtx) ? rawCtx : (allowedUtilCtxs[0] ?? "");
            const isCtxActive = utilCtx.length > 0 && (tal.active_contexts.length > 0 ? tal.active_contexts.includes(utilCtx) : tal.active);
            const beltSlotIndex = tal.slot_index;
            const isSlotted = tal.slotted || beltSlotIndex !== null;
            const isLocked = tal.reserved || tal.consigned;
            const stackQty = Math.max(1, Math.round(tal.qty));
            return (
              <div key={tal.item_id} style={TALISMAN_CARD_STYLE} data-testid={`talisman-item-${tal.item_id}`}>
                <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
                  <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                    <div style={TALISMAN_SOCKET_STYLE}>
                      <img
                        src={resolveTalismanIcon(tal.template_id ?? tal.item_id, tal.is_phu_bao)}
                        alt={tal.name}
                        width={34}
                        height={34}
                        style={{ objectFit: "contain" }}
                      />
                    </div>
                    <div>
                      <strong style={{ color: tal.is_phu_bao ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)" }}>
                        {tal.name}{stackQty > 1 ? ` ×${stackQty}` : ""}
                      </strong>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                        {tal.is_phu_bao ? "Phù Bảo" : uiText(lang, "Talisman", "Bùa chú")}
                        {beltSlotIndex !== null ? ` · #${beltSlotIndex + 1}` : ""}
                        {tal.active_contexts.length > 0
                          ? ` · ${tal.active_contexts.map(humanizeSlug).join(", ")}`
                          : ""}
                      </div>
                    </div>
                  </div>
                  <span style={PILL_BADGE_STYLE}>
                    {Math.round(tal.charges)}/{Math.round(tal.max_charges)}
                  </span>
                </div>
                <div className="ttd-kit-bar-trough" style={{ height: 9 }}>
                  <div
                    style={{
                      height: "100%",
                      width: `${chargePct}%`,
                      backgroundColor: isCtxActive ? "var(--ttd-cult-bar-fill)" : "var(--ttd-brass-bright)",
                      borderRadius: 2,
                    }}
                  />
                </div>
                <div style={FILTER_ROW_STYLE}>
                  {allowedUtilCtxs.length > 0 && (
                    <>
                      <select
                        className="ttd-input"
                        style={{ flex: "none", width: 126 }}
                        value={utilCtx}
                        aria-label={`Utility context for ${tal.name}`}
                        onChange={(ev) => setContexts((prev) => ({ ...prev, [tal.item_id]: ev.target.value }))}
                      >
                        {allowedUtilCtxs.map((ctx) => (
                          <option key={ctx} value={ctx}>
                            {humanizeSlug(ctx)}{tal.active_contexts.includes(ctx) ? " ✓" : ""}
                          </option>
                        ))}
                      </select>
                      <button
                        type="button"
                        className={`ttd-btn ttd-btn-compact ${isCtxActive ? "ttd-btn-active" : ""}`}
                        disabled={busyCmd || isLocked}
                        data-testid={`btn-talisman-utility-toggle-${tal.item_id}`}
                        onClick={() =>
                          void onRunAction(
                            () =>
                              dispatchWindowCommand({
                                kind: "talisman_op",
                                op: "toggle_utility_talisman",
                                pattern_id: utilCtx,
                                item_id: tal.item_id,
                                slot_index: beltSlotIndex,
                                flag: !isCtxActive,
                              }),
                            "talisman",
                          )
                        }
                      >
                        {isCtxActive ? uiText(lang, "Active", "Đang bật") : uiText(lang, "Standby", "Tạm nghỉ")}
                      </button>
                    </>
                  )}
                  {isSlotted && (
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busyCmd || isLocked}
                      title={
                        isLocked
                          ? uiText(lang, "Reserved or consigned items cannot be unslotted.", "Vật phẩm đang phong ấn hoặc ký gửi không thể tháo ô.")
                          : uiText(lang, "Remove this talisman from its combat belt slot.", "Tháo lá phù này khỏi ô hộ thân.")
                      }
                      data-testid={`btn-unslot-talisman-${tal.item_id}`}
                      onClick={() =>
                        void onRunAction(() => dispatchWindowCommand(buildUnslotTalismanCommand(tal)))
                      }
                    >
                      {uiText(lang, "Unslot", "Tháo ô", "卸下")}
                    </button>
                  )}
                  <select
                    className="ttd-input"
                    disabled={busyCmd || isLocked}
                    value={normalizeTalismanGuardRule(tal.guard_rule)}
                    aria-label={`Guard rule for ${tal.name}`}
                    onChange={(ev) =>
                      void onRunAction(() =>
                        dispatchWindowCommand(buildTalismanGuardCommand(tal, ev.target.value)),
                      )
                    }
                  >
                    {GUARD_OPTIONS.map((g) => (
                      <option key={g} value={g}>
                        {humanizeSlug(g)}
                      </option>
                    ))}
                  </select>
                </div>
              </div>
            );
          })}
        </div>
      )}
    </section>
  );
}
