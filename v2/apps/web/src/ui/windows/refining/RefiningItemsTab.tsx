/**
 * Temper, Nurture, Tier-Raise & Natal Attunement bench for Refining (`refining/`, audit #37).
 *
 * Adds before -> after upgrade stat diff / affix lock preview and Masterwork Art Card
 * pool preview for reattuning Grade 3+ artifacts.
 */

import { useState } from "react";
import type { RefiningItemDto, RefiningRecipeDto } from "@ttd/bridge-types";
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
  resolveItemIcon,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { REFINING_SOCKET_STYLE } from "./refining_helpers.js";
import { buildRefiningItemOpCommand } from "./refining_logic.js";
import { computeUpgradeDiffPreview, type RefiningOutcomePayload } from "./refining_preview_logic.js";

export interface RefiningItemsTabProps {
  readonly items: readonly RefiningItemDto[];
  readonly recipes: readonly RefiningRecipeDto[];
  readonly selectedMaterials: readonly string[];
  readonly busyCmd: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "alchemy" | "refining" | "craft_masterwork",
    sfxCue?: "craft_forge" | "craft_pill",
    outcomeCtx?: Omit<RefiningOutcomePayload, "outcome" | "message" | "leveledUp" | "newLevel">,
  ) => Promise<void>;
}

/** Renders the Temper & Nurture item upgrade bench with upgrade diff and masterwork art preview. */
export function RefiningItemsTab({
  items,
  recipes,
  selectedMaterials,
  busyCmd,
  lang,
  onRunAction,
}: RefiningItemsTabProps) {
  const [armedNatalId, setArmedNatalId] = useState<string | null>(null);
  const [selectedPreviewId, setSelectedPreviewId] = useState<string>("");

  const activePreviewItem = items.find((it) => it.item_id === selectedPreviewId) ?? items[0] ?? null;
  const diffPreview = activePreviewItem !== null ? computeUpgradeDiffPreview(activePreviewItem, recipes) : null;

  return (
    <section style={SECTION_STYLE} data-testid="refining-items-panel">
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Owned Artifacts & Upgrade Bench", "Pháp Bảo & Đài Nâng Cấp", "已持有法宝与强化台")}</span>
        <span style={SUBTLE_LABEL_STYLE}>{items.length}</span>
      </h3>

      {activePreviewItem !== null && diffPreview !== null && (
        <div
          data-testid="refining-upgrade-diff-card"
          style={{
            display: "grid",
            gridTemplateColumns: "repeat(auto-fit, minmax(220px, 1fr))",
            gap: 8,
            padding: "8px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-dim)",
            backgroundColor: "var(--ttd-parchment-base)",
            fontSize: "var(--ttd-text-xs)",
          }}
        >
          <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
            <strong style={{ color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
              {uiText(lang, "Before -> After Upgrade Diff", "Biến Thiên Trước -> Sau", "强化前后对比")}
            </strong>
            <span>
              <strong>{activePreviewItem.name}</strong>: T{activePreviewItem.tier} {"->"} <strong>T{diffPreview.nextTierDisplay}</strong> · G{activePreviewItem.grade} {"->"} <strong>G{diffPreview.nextGradeDisplay}</strong> (cap G{diffPreview.gradeCapDisplay})
            </span>
            <span style={{ color: "var(--ttd-ink-muted)" }}>
              {uiText(
                lang,
                `Affix locks: ${activePreviewItem.affix_count ?? 0} rolled affix(es) · Diff ${diffPreview.difficulty}`,
                `Khóa từ điều: ${activePreviewItem.affix_count ?? 0} dòng · Độ khó ${diffPreview.difficulty}`,
                `词条锁定：${activePreviewItem.affix_count ?? 0} 条 · 难度 ${diffPreview.difficulty}`,
              )}
            </span>
          </div>
          <div style={{ display: "flex", flexDirection: "column", gap: 3 }} data-testid="refining-masterwork-art-preview">
            <strong style={{ color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
              {uiText(lang, "Masterwork Art Card Preview", "Xem Trước Tuyệt Kỹ Danh Phẩm", "绝品招式卡池预览")}
            </strong>
            <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
              {diffPreview.candidateArts.length === 0 ? (
                <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Reattune rerolls canonical pool arts for Grade 3+ items.", "Điều âm gieo lại tuyệt kỹ cho pháp bảo phẩm 3+.", "调音可为3品及以上法宝重铸绝品招式。")}</span>
              ) : (
                diffPreview.candidateArts.map((name) => (
                  <span key={name} style={PILL_BADGE_STYLE}>{name}</span>
                ))
              )}
            </div>
          </div>
        </div>
      )}

      {items.length === 0 ? (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "No eligible items found in inventory.", "Chưa có vật phẩm phù hợp trong hành trang.", "行囊中暂无可用法宝。")}
        </div>
      ) : (
        <div style={LIST_STACK_STYLE}>
          {items.map((it) => {
            const displayTier = Math.max(1, Math.min(5, it.tier + 1));
            const atMaxTier = it.tier >= 4;
            const isSelected = activePreviewItem?.item_id === it.item_id;
            return (
              <div
                key={it.item_id}
                onClick={() => setSelectedPreviewId(it.item_id)}
                style={{
                  display: "flex",
                  flexWrap: "wrap",
                  alignItems: "center",
                  justifyContent: "space-between",
                  gap: 8,
                  padding: "8px 10px",
                  border: `1.5px solid ${it.is_natal || isSelected ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"}`,
                  borderRadius: 4,
                  backgroundColor: isSelected ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-light)",
                  fontSize: "var(--ttd-text-compact)",
                  cursor: "pointer",
                }}
              >
                <div style={{ display: "flex", alignItems: "center", gap: 9, minWidth: 190 }}>
                  <div style={REFINING_SOCKET_STYLE}>
                    <img src={resolveItemIcon(it.template_id ?? it.item_id, "artifact", null, it.grade)} alt={it.name} width={32} height={32} decoding="sync" style={{ objectFit: "contain" }} />
                  </div>
                  <div>
                    <strong style={{ color: it.is_natal ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)", display: "inline-flex", alignItems: "center", gap: 4 }}>
                      {it.name}
                      {it.is_natal && <InlineSymbol id="spark_gem" size={14} />}
                    </strong>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      {uiText(lang, "Artifact", "Pháp bảo", "法宝")} · T{it.tier}{atMaxTier ? " (Max)" : ""} · G{it.grade} · {it.affix_count ?? 0} {uiText(lang, "affixes", "dòng", "词条")}
                    </div>
                  </div>
                </div>
                <div style={FILTER_ROW_STYLE}>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busyCmd || atMaxTier || it.is_zero_stat}
                    onClick={(ev) => {
                      ev.stopPropagation();
                      void onRunAction(
                        () => dispatchWindowCommand(
                          selectedMaterials.length > 0
                            ? { kind: "refining_op", op: "tier_raise", item_id: it.item_id, recipe_id: null, tier: Math.min(5, displayTier + 1), material_ids: [...selectedMaterials], extra_key: null }
                            : { kind: "craft_action", action: "tier_raise", recipe_id: it.item_id, qty: 1, target_item_id: it.item_id },
                        ),
                        "craft_masterwork",
                        "craft_forge",
                        { itemName: it.name, tierLabel: `T${Math.min(4, it.tier + 1)}`, rolledStats: [`G${it.grade}`], oddsPct: 70, fuelBurnedLt: 0, commissionFeeLt: 0, xpGained: 40, oldLevel: 0 },
                      );
                    }}
                  >
                    {atMaxTier ? uiText(lang, "Max Tier", "Đỉnh Bậc", "已满阶") : uiText(lang, "Tier Raise", "Thăng bậc", "升阶")}
                  </button>
                  {it.is_natal && (
                    <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass-bright)" }} data-testid={`badge-refining-natal-nurture-${it.item_id}`}>
                      {uiText(lang, "Nurtured each season", "Ôn dưỡng mỗi quý", "每季温养")}
                    </span>
                  )}
                  {(
                    [
                      ["commission_tier_raise", "Commission", "Ủy thác", "委托升阶"],
                      ["temper_affixes", "Temper", "Tôi luyện", "淬炼词条"],
                      ["elevate_grade", "Elevate", "Thăng phẩm", "提品"],
                      ["reattune_masterwork_art", "Reattune", "Điều âm", "调音"],
                      ["attune_natal", "Attune Natal", "Bản mệnh", "祭炼本命"],
                    ] as const
                  ).map(([op, en, vi, zh]) => {
                    const isNamedOrUnique = it.is_named || it.is_unique;
                    const blockedMaxTier = op === "commission_tier_raise" && (atMaxTier || it.is_zero_stat || selectedMaterials.length === 0);
                    const alreadyNatal = op === "attune_natal" && it.is_natal;
                    const blockedNotEquipped = op === "attune_natal" && !it.equipped;
                    const blockedNamed = isNamedOrUnique && (op === "temper_affixes" || op === "elevate_grade" || op === "reattune_masterwork_art");
                    const blockedZeroStat = it.is_zero_stat && (op === "commission_tier_raise" || op === "reattune_masterwork_art");
                    const blockedElevateCap = op === "elevate_grade" && it.grade >= Math.min(4, it.tier + 2);
                    const blockedReattune = op === "reattune_masterwork_art" && it.grade < 3;
                    const blockedTemper = op === "temper_affixes" && (it.affix_count ?? 1) === 0;
                    const isArmedNatal = op === "attune_natal" && armedNatalId === it.item_id;
                    const isDisabled = busyCmd || blockedMaxTier || alreadyNatal || blockedNotEquipped || blockedNamed || blockedZeroStat || blockedElevateCap || blockedReattune || blockedTemper;
                    return (
                      <span
                        key={op}
                        style={{ display: "inline-flex" }}
                        {...createTooltipTriggerProps<HTMLSpanElement>({
                          entityKey: `ui:refining:op:${op}:${it.item_id}`,
                          inlineFallback: buildInlineTooltip(
                            `ui:refining:op:${op}:${it.item_id}`,
                            uiText(lang, en, vi, zh),
                            blockedNamed ? uiText(lang, "Named/unique relics cannot be altered.", "Danh bảo không thể cải tạo.", "名器不可改造。")
                              : blockedNotEquipped ? uiText(lang, "Equip before attuning as natal.", "Trang bị trước khi tế luyện.", "请先装备。")
                                : blockedReattune ? uiText(lang, "Requires Grade 3+ artifact.", "Cần phẩm 3+.", "需3品及以上。")
                                  : uiText(lang, `Apply ${en} to ${it.name}.`, `Thực hiện ${vi} trên ${it.name}.`, `对${it.name}执行${zh}。`),
                          ),
                        })}
                      >
                        <button
                          type="button"
                          className={`ttd-btn ttd-btn-compact ${isArmedNatal ? "ttd-btn-commit" : ""}`}
                          disabled={isDisabled}
                          data-testid={`btn-refining-${op}-${it.item_id}`}
                          onClick={(ev) => {
                            ev.stopPropagation();
                            if (op === "attune_natal" && !isArmedNatal) { setArmedNatalId(it.item_id); return; }
                            if (isArmedNatal) setArmedNatalId(null);
                            void onRunAction(
                              () => dispatchWindowCommand(buildRefiningItemOpCommand({ op, itemId: it.item_id, zeroBasedTier: it.tier, selectedMaterials })),
                              "refining",
                              "craft_forge",
                              { itemName: it.name, tierLabel: `T${it.tier}`, rolledStats: [], oddsPct: op === "attune_natal" ? 100 : 70, fuelBurnedLt: 0, commissionFeeLt: 0, xpGained: op === "attune_natal" ? 0 : 25, isNatal: op === "attune_natal", oldLevel: 0 },
                            );
                          }}
                        >
                          {isArmedNatal ? uiText(lang, "Confirm Natal?", "Xác nhận bản mệnh?", "确认祭炼？") : uiText(lang, en, vi, zh)}
                        </button>
                      </span>
                    );
                  })}
                </div>
              </div>
            );
          })}
        </div>
      )}
    </section>
  );
}
