/**
 * Talisman Arsenal (Phù Khố) & Wards/Guards (Hộ Thân) tabs (`talismans/`, audit #36).
 *
 * Adds card-level Rosewood hover tooltips on EVERY pattern card and owned talisman card
 * (not only on action buttons).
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
  humanizeSlug,
  isDocumentColorblind,
  resolveElementIcon,
  uiText,
  type UiLang,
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
  getCachedTalismanConfig,
  resolveTalismanIcon,
} from "./talisman_helpers.js";
import { normalizeTalismanGuardRule } from "./talisman_logic.js";
import {
  buildPatternCardTooltipBody,
  drawBlockReason,
  resolveTalismanDrawQuote,
  type RunTalismanAction,
  type TalismanCrafterStats,
} from "./talisman_preview_logic.js";
export {
  TalismanSealControlBar,
  type TalismanSealControlBarProps,
} from "./TalismanSealControlBar.js";

export { buildTalismanGuardCommand, buildUnslotTalismanCommand, formatTalismanTierLabel };

/** Returns valid utility contexts for a talisman matching Rust `refining_talisman_guards.rs:526-532`. */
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
  readonly crafter: TalismanCrafterStats;
  /** Value of owned drawing materials at or above a rarity floor. */
  readonly ownedDrawMaterialLt: (minRarity: number) => number;
  readonly onRunAction: RunTalismanAction;
}

export type TalismanGuardsTabProps = Pick<TalismanArsenalTabProps, "data" | "patternScrolls" | "busyCmd" | "lang" | "onRunAction">;

/** Displays all known/locked talisman patterns with card-level hover tooltips. */
export function TalismanArsenalTab({
  data,
  patternScrolls,
  busyCmd,
  lang,
  crafter,
  ownedDrawMaterialLt,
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
        <div style={NOTICE_STYLE}>{uiText(lang, "No talisman patterns loaded.", "Chưa có phù đồ nào.", "暂无符图数据。")}</div>
      ) : (
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(260px, 1fr))", gap: 8 }}>
          {data.patterns.map((pat) => {
            const elemLabel = formatTalismanElementLabel(pat.element, lang);
            const tierText = formatTalismanRangeLabel(pat.is_scaled, pat.tier, pat.max_tier, realmIdx);
            const drawTier = Math.max(0, Math.min(Math.min(pat.max_tier, realmIdx), drawTiers[pat.pattern_id] ?? 0));
            const quote = resolveTalismanDrawQuote({ pattern: pat, tier: drawTier, realmIndex: realmIdx, config: getCachedTalismanConfig() });
            const drawBlock = drawBlockReason({ pattern: pat, quote, crafter, materialValueLt: ownedDrawMaterialLt(quote.minRarity), lang });
            return (
              <article
                key={pat.pattern_id}
                tabIndex={0}
                {...createTooltipTriggerProps({
                  entityKey: `ui:talisman:arsenal:card:${pat.pattern_id}`,
                  inlineFallback: buildInlineTooltip(
                    `ui:talisman:arsenal:card:${pat.pattern_id}`,
                    `${pat.name} (${tierText})`,
                    buildPatternCardTooltipBody(pat, elemLabel, tierText, lang),
                  ),
                })}
                style={TALISMAN_CARD_STYLE}
                data-testid={`talisman-pattern-${pat.pattern_id}`}
              >
                <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
                  <div style={{ display: "flex", alignItems: "center", gap: 8, minWidth: 0 }}>
                    <div style={TALISMAN_SOCKET_STYLE}>
                      <img src={resolveTalismanIcon(pat.pattern_id, pat.is_phu_bao, pat.element)} alt={pat.name} width={34} height={34} decoding="sync" style={{ objectFit: "contain" }} />
                    </div>
                    <div style={{ minWidth: 0 }}>
                      <strong style={{ color: pat.is_phu_bao ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)" }}>{pat.name}</strong>
                      <div style={{ display: "flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                        {pat.element.trim().length > 0 ? <img src={resolveElementIcon(pat.element, useCb)} alt="" aria-hidden="true" width={14} height={14} decoding="sync" /> : <InlineSymbol id="bullet_seal" size={14} />}
                        <span>{elemLabel} · {tierText}</span>
                      </div>
                    </div>
                  </div>
                  <span style={PILL_BADGE_STYLE}>{pat.is_phu_bao ? "Phù Bảo" : pat.known ? uiText(lang, "Known", "Đã học", "已掌握") : uiText(lang, "Locked", "Khóa", "未解锁")}</span>
                </div>
                <div style={FILTER_ROW_STYLE}>
                  {pat.is_scaled && !pat.is_phu_bao && (() => {
                    const maxT = Math.max(0, Math.min(pat.max_tier, realmIdx));
                    return (
                      <select
                        className="ttd-input"
                        style={{ flex: "none", width: 58 }}
                        value={drawTier}
                        aria-label={`Draw tier for ${pat.name}`}
                        data-testid={`select-talisman-tier-${pat.pattern_id}`}
                        onChange={(ev) => setDrawTiers((prev) => ({ ...prev, [pat.pattern_id]: Math.max(0, Math.min(maxT, Math.trunc(Number(ev.currentTarget.value) || 0))) }))}
                      >
                        {Array.from({ length: maxT + 1 }, (_, t) => <option key={t} value={t}>T{t + 1}</option>)}
                      </select>
                    );
                  })()}
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busyCmd || drawBlock !== null}
                    data-testid={`btn-draw-talisman-${pat.pattern_id}`}
                    onClick={() => void onRunAction({
                      commands: [{ kind: "run_turn_verb", verb: { kind: "draw_talisman" }, count: 1, target_id: pat.is_scaled ? `${pat.pattern_id}:${drawTier}` : pat.pattern_id }],
                      fxCue: "seal_glow",
                      sfxCue: "sfx_talisman_brush_seal",
                      targetName: pat.name,
                      repeatable: true,
                    })}
                  >
                    {uiText(lang, "Draw (1 season)", "Họa phù (1 quý)", "绘制 (1季)")}
                  </button>
                  {(() => {
                    const ownedMatching = pat.is_combat_slottable && data.talismans.some(
                      (t) => t.charges > 0 && !t.reserved && !t.consigned && t.is_phu_bao === pat.is_phu_bao
                        && (t.template_id !== null && t.template_id !== undefined && t.template_id.length > 0 ? t.template_id === pat.pattern_id : t.item_id === pat.pattern_id),
                    );
                    return (
                      <button type="button" className="ttd-btn ttd-btn-compact" disabled={busyCmd || !ownedMatching} data-testid={`btn-slot-talisman-${pat.pattern_id}`} onClick={() => void onRunAction({ commands: [{ kind: "craft_action", action: "slot_talisman", recipe_id: pat.pattern_id, qty: 1, target_item_id: null }], fxCue: "talisman", sfxCue: "craft_talisman" })}>
                        {uiText(lang, "Slot", "Gắn ô", "装配")}
                      </button>
                    );
                  })()}
                  {(() => {
                    const scroll = patternScrolls.find((s) => s.template_id === pat.pattern_id) ?? null;
                    return (
                      <button type="button" className="ttd-btn ttd-btn-compact" disabled={busyCmd || scroll === null} onClick={() => { if (scroll !== null) void onRunAction({ commands: [{ kind: "talisman_op", op: "learn_talisman_pattern", pattern_id: pat.pattern_id, item_id: scroll.id, slot_index: null, flag: null }] }); }}>
                        {uiText(lang, "Study", "Lĩnh ngộ", "研习")}
                      </button>
                    );
                  })()}
                </div>
                {pat.known && !pat.is_phu_bao && drawBlock !== null && (
                  <div data-testid={`talisman-draw-block-${pat.pattern_id}`} style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)" }}>{drawBlock}</div>
                )}
              </article>
            );
          })}
        </div>
      )}
    </section>
  );
}

/** Displays owned talismans with card-level hover tooltips, utility toggles, and guard rules. */
export function TalismanGuardsTab({
  data,
  busyCmd,
  lang,
  onRunAction,
}: TalismanGuardsTabProps) {
  const [contexts, setContexts] = useState<Readonly<Record<string, string>>>({});
  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Wards, Guards & Owned Talismans", "Hộ Thân & Phù Đang Giữ", "护身与持有符箓")}</span>
        <span style={SUBTLE_LABEL_STYLE}>{data.talismans.length}</span>
      </h3>
      {data.talismans.length === 0 ? (
        <div style={NOTICE_STYLE} data-testid="talismans-owned-empty">{uiText(lang, "No crafted talismans in inventory yet.", "Chưa có lá phù nào trong hành trang.", "行囊中暂无已绘制的符箓。")}</div>
      ) : (
        <div style={LIST_STACK_STYLE}>
          {data.talismans.map((tal) => {
            const chargePct = tal.max_charges > 0 ? Math.max(0, Math.min(100, Math.round((tal.charges / tal.max_charges) * 100))) : 0;
            const allowedUtilCtxs = getAllowedUtilityContextsForTalisman(tal);
            const rawCtx = contexts[tal.item_id] ?? tal.active_contexts[0] ?? allowedUtilCtxs[0] ?? "";
            const utilCtx = allowedUtilCtxs.includes(rawCtx) ? rawCtx : (allowedUtilCtxs[0] ?? "");
            const isCtxActive = utilCtx.length > 0 && (tal.active_contexts.length > 0 ? tal.active_contexts.includes(utilCtx) : tal.active);
            const beltSlotIndex = tal.slot_index;
            const isSlotted = tal.slotted || beltSlotIndex !== null;
            const isLocked = tal.reserved || tal.consigned;
            const stackQty = Math.max(1, Math.round(tal.qty));
            return (
              <article
                key={tal.item_id}
                tabIndex={0}
                {...createTooltipTriggerProps({
                  entityKey: `ui:talisman:guards:card:${tal.item_id}`,
                  inlineFallback: buildInlineTooltip(
                    `ui:talisman:guards:card:${tal.item_id}`,
                    `${tal.name} (${formatTalismanTierLabel(tal.tier)})`,
                    uiText(
                      lang,
                      `${tal.is_phu_bao ? "Phù Bảo" : humanizeSlug(tal.use_kind || "talisman")} · Charges ${Math.round(tal.charges)}/${Math.round(tal.max_charges)} · Guard: ${humanizeSlug(normalizeTalismanGuardRule(tal.guard_rule))}${isSlotted ? " · Slotted" : ""}${isLocked ? " · Locked" : ""}`,
                      `${tal.is_phu_bao ? "Phù Bảo" : humanizeSlug(tal.use_kind || "talisman")} · Số lần ${Math.round(tal.charges)}/${Math.round(tal.max_charges)} · Quy tắc: ${humanizeSlug(normalizeTalismanGuardRule(tal.guard_rule))}${isSlotted ? " · Đang gắn" : ""}`,
                      `${tal.is_phu_bao ? "符宝" : humanizeSlug(tal.use_kind || "talisman")} · 次数 ${Math.round(tal.charges)}/${Math.round(tal.max_charges)} · 触发：${humanizeSlug(normalizeTalismanGuardRule(tal.guard_rule))}`,
                    ),
                  ),
                })}
                style={TALISMAN_CARD_STYLE}
                data-testid={`talisman-item-${tal.item_id}`}
              >
                <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
                  <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                    <div style={TALISMAN_SOCKET_STYLE}>
                      <img src={resolveTalismanIcon(tal.template_id ?? tal.item_id, tal.is_phu_bao)} alt={tal.name} width={34} height={34} decoding="sync" style={{ objectFit: "contain" }} />
                    </div>
                    <div>
                      <strong style={{ color: tal.is_phu_bao ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)" }}>{tal.name}{stackQty > 1 ? ` ×${stackQty}` : ""}</strong>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                        {tal.is_phu_bao ? "Phù Bảo" : uiText(lang, "Talisman", "Bùa chú", "符箓")} · {formatTalismanTierLabel(tal.tier)}
                        {beltSlotIndex !== null && beltSlotIndex !== undefined ? ` · #${beltSlotIndex + 1}` : ""}
                        {tal.active_contexts.length > 0 ? ` · ${tal.active_contexts.map(humanizeSlug).join(", ")}` : ""}
                      </div>
                    </div>
                  </div>
                  <span style={PILL_BADGE_STYLE}>{Math.round(tal.charges)}/{Math.round(tal.max_charges)}</span>
                </div>
                <div className="ttd-kit-bar-trough" style={{ height: 9 }}>
                  <div style={{ height: "100%", width: `${chargePct}%`, backgroundColor: isCtxActive ? "var(--ttd-cult-bar-fill)" : "var(--ttd-brass-bright)", borderRadius: 2 }} />
                </div>
                <div style={FILTER_ROW_STYLE}>
                  {allowedUtilCtxs.length > 0 && (
                    <>
                      <select className="ttd-input" style={{ flex: "none", width: 126 }} value={utilCtx} aria-label={`Utility context for ${tal.name}`} onChange={(ev) => setContexts((prev) => ({ ...prev, [tal.item_id]: ev.target.value }))}>
                        {allowedUtilCtxs.map((ctx) => <option key={ctx} value={ctx}>{humanizeSlug(ctx)}{tal.active_contexts.includes(ctx) ? ` (${uiText(lang, "On", "Bật", "开")})` : ""}</option>)}
                      </select>
                      <button type="button" className={`ttd-btn ttd-btn-compact ${isCtxActive ? "ttd-btn-active" : ""}`} disabled={busyCmd || isLocked} data-testid={`btn-talisman-utility-toggle-${tal.item_id}`} onClick={() => void onRunAction({ commands: [{ kind: "talisman_op", op: "toggle_utility_talisman", pattern_id: utilCtx, item_id: tal.item_id, slot_index: beltSlotIndex ?? null, flag: !isCtxActive }], fxCue: "talisman" })}>
                        {isCtxActive ? uiText(lang, "Active", "Đang bật", "启用") : uiText(lang, "Standby", "Tạm nghỉ", "待机")}
                      </button>
                    </>
                  )}
                  {isSlotted && (
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busyCmd || isLocked} data-testid={`btn-unslot-talisman-${tal.item_id}`} onClick={() => void onRunAction({ commands: [buildUnslotTalismanCommand(tal)] })}>
                      {uiText(lang, "Unslot", "Tháo ô", "卸下")}
                    </button>
                  )}
                  {(tal.is_phu_bao || tal.use_kind === "combat_art" || tal.use_kind === "evade" || tal.template_id === "than_hanh") && (
                    <select className="ttd-input" disabled={busyCmd || isLocked} value={normalizeTalismanGuardRule(tal.guard_rule)} aria-label={`Guard rule for ${tal.name}`} data-testid={`select-talisman-guard-${tal.item_id}`} onChange={(ev) => void onRunAction({ commands: [buildTalismanGuardCommand(tal, ev.target.value)] })}>
                      {GUARD_OPTIONS.map((g) => <option key={g} value={g}>{humanizeSlug(g)}</option>)}
                    </select>
                  )}
                </div>
              </article>
            );
          })}
        </div>
      )}
    </section>
  );
}
