/**
 * Talisman Arsenal (Phù Khố) & Wards/Guards (Hộ Thân) tabs for Talisman Hall.
 */

import { useState } from "react";
import type { ItemCardDto, TalismanDetailView, TalismanItemDto } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  InlineSymbol,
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
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  GUARD_OPTIONS,
  TALISMAN_CARD_STYLE,
  TALISMAN_SOCKET_STYLE,
  VALID_UTILITY_CONTEXTS,
  buildTalismanGuardCommand,
  buildUnslotTalismanCommand,
  formatTalismanElementLabel,
  formatTalismanRangeLabel,
  formatTalismanTierLabel,
  resolveTalismanIcon,
} from "./talisman_helpers.js";
import { normalizeTalismanGuardRule } from "./talisman_logic.js";
export {
  TalismanSealControlBar,
  type TalismanSealControlBarProps,
} from "./TalismanSealControlBar.js";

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

/** Displays all known/locked talisman patterns with real painted icons and study/slot actions. */
export function TalismanArsenalTab({
  data,
  patternScrolls,
  busyCmd,
  lang,
  onRunAction,
}: TalismanArsenalTabProps) {
  const useCb = isDocumentColorblind();
  const [drawTiers, setDrawTiers] = useState<Readonly<Record<string, number>>>({});
  const realmIdx = Math.max(0, Math.trunc(data.player_realm_index ?? 0));
  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Talisman Arsenal & Patterns", "Phù Khố & Đồ Phổ", "符库与符图")}</span>
        <span style={SUBTLE_LABEL_STYLE}>{data.patterns.length}</span>
      </h3>
      {data.patterns.length === 0 ? (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "No talisman patterns loaded.", "Chưa có phù đồ nào.", "暂无符图数据。")}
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
                      decoding="sync"
                      style={{ objectFit: "contain" }}
                    />
                  </div>
                  <div style={{ minWidth: 0 }}>
                    <strong style={{ color: pat.is_phu_bao ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)" }}>
                      {pat.name}
                    </strong>
                    <div style={{ display: "flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      {pat.element.trim().length > 0 ? (
                        <img src={resolveElementIcon(pat.element, useCb)} alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
                      ) : (
                        <InlineSymbol id="bullet_seal" size={14} />
                      )}
                      <span>
                        {formatTalismanElementLabel(pat.element, lang)} ·{" "}
                        {formatTalismanRangeLabel(pat.is_scaled, pat.tier, pat.max_tier, realmIdx)}
                      </span>
                    </div>
                  </div>
                </div>
                <span style={PILL_BADGE_STYLE}>
                  {pat.is_phu_bao ? "Phù Bảo" : pat.known ? uiText(lang, "Known", "Đã học", "已掌握") : uiText(lang, "Locked", "Khóa", "未解锁")}
                </span>
              </div>
              <div style={FILTER_ROW_STYLE}>
                {pat.is_scaled && !pat.is_phu_bao && (() => {
                  const maxT = Math.max(0, Math.min(pat.max_tier, realmIdx));
                  const selT = Math.max(0, Math.min(maxT, drawTiers[pat.pattern_id] ?? 0));
                  return (
                    <select
                      className="ttd-input"
                      style={{ flex: "none", width: 58 }}
                      value={selT}
                      aria-label={`Draw tier for ${pat.name}`}
                      data-testid={`select-talisman-tier-${pat.pattern_id}`}
                      onChange={(ev) => {
                        const next = Math.max(0, Math.min(maxT, Math.trunc(Number(ev.currentTarget.value) || 0)));
                        setDrawTiers((prev) => ({ ...prev, [pat.pattern_id]: next }));
                      }}
                    >
                      {Array.from({ length: maxT + 1 }, (_, t) => (
                        <option key={t} value={t}>T{t + 1}</option>
                      ))}
                    </select>
                  );
                })()}
                <span
                  style={{ display: "inline-flex" }}
                  {...createTooltipTriggerProps({
                    entityKey: `ui:talisman:draw:${pat.pattern_id}`,
                    inlineFallback: buildInlineTooltip(
                      `ui:talisman:draw:${pat.pattern_id}`,
                      uiText(lang, `Draw ${pat.name}`, `Họa ${pat.name}`, `绘制${pat.name}`),
                      pat.is_phu_bao
                        ? uiText(lang, "Use Seal Phù Bảo to craft a Phù Bảo.", "Hãy dùng Phong Ấn Phù Bảo.", "请使用封印符宝。")
                        : !pat.known
                          ? uiText(lang, "Study the matching pattern scroll first.", "Cần lĩnh ngộ quyển phù đồ trước.", "请先研习对应符图。")
                          : uiText(lang, "Spends 1 season.", "Tốn 1 quý.", "消耗1季。"),
                    ),
                  })}
                >
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busyCmd || !pat.known || pat.is_phu_bao}
                    onClick={() => {
                      const maxT = Math.max(0, Math.min(pat.max_tier, realmIdx));
                      const selT = Math.max(0, Math.min(maxT, drawTiers[pat.pattern_id] ?? 0));
                      void onRunAction(
                        () =>
                          dispatchWindowCommand({
                            kind: "run_turn_verb",
                            verb: { kind: "draw_talisman" },
                            count: 1,
                            target_id: pat.is_scaled ? `${pat.pattern_id}:${selT}` : pat.pattern_id,
                          }),
                        "seal_glow",
                        "sfx_talisman_brush_seal",
                        { verifyDrawCount: true },
                      );
                    }}
                  >
                    {uiText(lang, "Draw (1 season)", "Họa phù (1 quý)", "绘制 (1季)")}
                  </button>
                </span>
                {(() => {
                  const ownedMatching =
                    pat.is_combat_slottable &&
                    data.talismans.some(
                      (t) =>
                        t.charges > 0 &&
                        !t.reserved &&
                        !t.consigned &&
                        t.is_phu_bao === pat.is_phu_bao &&
                        (t.template_id !== null && t.template_id !== undefined && t.template_id.length > 0
                          ? t.template_id === pat.pattern_id
                          : t.item_id === pat.pattern_id),
                    );
                  return (
                    <span
                      style={{ display: "inline-flex" }}
                      {...createTooltipTriggerProps({
                        entityKey: `ui:talisman:slot:${pat.pattern_id}`,
                        inlineFallback: buildInlineTooltip(
                          `ui:talisman:slot:${pat.pattern_id}`,
                          uiText(lang, "Slot Talisman", "Gắn Ô Phù", "装配符箓"),
                          !pat.is_combat_slottable
                            ? uiText(lang, "Non-combat talismans cannot be slotted into combat pouches.", "Phù phi chiến đấu không thể gắn ô.", "非战斗符箓不可装入战斗符袋。")
                            : !ownedMatching
                              ? uiText(lang, "No owned talisman of this pattern to slot.", "Chưa có lá phù này trong hành trang để gắn.", "行囊中暂无此符可装配。")
                              : uiText(lang, "Place this talisman into your combat belt pouch.", "Đặt lá phù này vào túi chiến đấu.", "将此符装入战斗符袋。"),
                        ),
                      })}
                    >
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busyCmd || !ownedMatching}
                        data-testid={`btn-slot-talisman-${pat.pattern_id}`}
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
                        {uiText(lang, "Slot", "Gắn ô", "装配")}
                      </button>
                    </span>
                  );
                })()}
                {(() => {
                  const scroll =
                    patternScrolls.find((s) => s.template_id === pat.pattern_id) ?? null;
                  return (
                    <span
                      style={{ display: "inline-flex" }}
                      {...createTooltipTriggerProps({
                        entityKey: `ui:talisman:study:${pat.pattern_id}`,
                        inlineFallback: buildInlineTooltip(
                          `ui:talisman:study:${pat.pattern_id}`,
                          uiText(lang, "Study Pattern Scroll", "Lĩnh Ngộ Phù Đồ", "研习符图"),
                          scroll === null
                            ? uiText(lang, "Requires owning the matching pattern scroll.", "Cần sở hữu quyển phù đồ tương ứng.", "需持有对应符图卷轴。")
                            : uiText(lang, `Learn ${pat.name} from ${scroll.name}.`, `Lĩnh ngộ ${pat.name} từ ${scroll.name}.`, `研习${scroll.name}以掌握${pat.name}。`),
                        ),
                      })}
                    >
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busyCmd || scroll === null}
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
                        {uiText(lang, "Study", "Lĩnh ngộ", "研习")}
                      </button>
                    </span>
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
        <span>{uiText(lang, "Wards, Guards & Owned Talismans", "Hộ Thân & Phù Đang Giữ", "护身与持有符箓")}</span>
        <span style={SUBTLE_LABEL_STYLE}>{data.talismans.length}</span>
      </h3>
      {data.talismans.length === 0 ? (
        <div style={NOTICE_STYLE} data-testid="talismans-owned-empty">
          {uiText(lang, "No crafted talismans in inventory yet.", "Chưa có lá phù nào trong hành trang.", "行囊中暂无已绘制的符箓。")}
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
                        decoding="sync"
                        style={{ objectFit: "contain" }}
                      />
                    </div>
                    <div>
                      <strong style={{ color: tal.is_phu_bao ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)" }}>
                        {tal.name}{stackQty > 1 ? ` ×${stackQty}` : ""}
                      </strong>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                        {tal.is_phu_bao ? "Phù Bảo" : uiText(lang, "Talisman", "Bùa chú", "符箓")}
                        {beltSlotIndex !== null && beltSlotIndex !== undefined ? ` · #${beltSlotIndex + 1}` : ""}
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
                            {humanizeSlug(ctx)}{tal.active_contexts.includes(ctx) ? ` (${uiText(lang, "On", "Bật", "开")})` : ""}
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
                                slot_index: beltSlotIndex ?? null,
                                flag: !isCtxActive,
                              }),
                            "talisman",
                          )
                        }
                      >
                        {isCtxActive ? uiText(lang, "Active", "Đang bật", "启用") : uiText(lang, "Standby", "Tạm nghỉ", "待机")}
                      </button>
                    </>
                  )}
                  {isSlotted && (
                    <span
                      style={{ display: "inline-flex" }}
                      {...createTooltipTriggerProps({
                        entityKey: `ui:talisman:unslot:${tal.item_id}`,
                        inlineFallback: buildInlineTooltip(
                          `ui:talisman:unslot:${tal.item_id}`,
                          uiText(lang, "Unslot Talisman", "Tháo Ô Phù", "卸下符箓"),
                          isLocked
                            ? uiText(lang, "Reserved or consigned items cannot be unslotted.", "Vật phẩm đang phong ấn hoặc ký gửi không thể tháo ô.", "已预留或寄售的符箓无法卸下。")
                            : uiText(lang, "Remove this talisman from its combat belt slot.", "Tháo lá phù này khỏi ô hộ thân.", "从战斗符袋卸下此符箓。"),
                        ),
                      })}
                    >
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busyCmd || isLocked}
                        data-testid={`btn-unslot-talisman-${tal.item_id}`}
                        onClick={() =>
                          void onRunAction(() => dispatchWindowCommand(buildUnslotTalismanCommand(tal)))
                        }
                      >
                        {uiText(lang, "Unslot", "Tháo ô", "卸下")}
                      </button>
                    </span>
                  )}
                  {(tal.is_phu_bao ||
                    tal.use_kind === "combat_art" ||
                    tal.use_kind === "evade" ||
                    tal.template_id === "than_hanh") && (
                    <select
                      className="ttd-input"
                      disabled={busyCmd || isLocked}
                      value={normalizeTalismanGuardRule(tal.guard_rule)}
                      aria-label={`Guard rule for ${tal.name}`}
                      data-testid={`select-talisman-guard-${tal.item_id}`}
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
                  )}
                </div>
              </div>
            );
          })}
        </div>
      )}
    </section>
  );
}
