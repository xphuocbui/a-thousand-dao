/**
 * Temper, Nurture, Tier-Raise & Natal Attunement bench for Refining (`refining/`).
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
  ) => Promise<void>;
}

/** Renders the Temper & Nurture item upgrade bench with real painted artifact sockets. */
export function RefiningItemsTab({
  items,
  selectedMaterials,
  busyCmd,
  lang,
  onRunAction,
}: RefiningItemsTabProps) {
  const [armedNatalId, setArmedNatalId] = useState<string | null>(null);
  return (
    <section style={SECTION_STYLE} data-testid="refining-items-panel">
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Owned Artifacts & Upgrade Bench", "Pháp Bảo & Đài Nâng Cấp", "已持有法宝与强化台")}</span>
        <span style={SUBTLE_LABEL_STYLE}>{items.length}</span>
      </h3>
      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
        {uiText(
          lang,
          "Reattune rerolls the artifact's masterwork combat art from its canonical pool.",
          "Điều âm sẽ gieo lại tuyệt kỹ danh phẩm từ kho công pháp hợp lệ của pháp bảo.",
          "调音将从法宝对应的绝品功法池中重新领悟招式。",
        )}
      </div>
      {items.length === 0 ? (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "No eligible items found in inventory.", "Chưa có vật phẩm phù hợp trong hành trang.", "行囊中暂无可用法宝。")}
        </div>
      ) : (
        <div style={LIST_STACK_STYLE}>
          {items.map((it) => {
            const displayTier = Math.max(1, Math.min(5, it.tier + 1));
            const atMaxTier = it.tier >= 4;
            return (
            <div
              key={it.item_id}
              style={{
                display: "flex",
                flexWrap: "wrap",
                alignItems: "center",
                justifyContent: "space-between",
                gap: 8,
                padding: "8px 10px",
                border: `1px solid ${it.is_natal ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"}`,
                borderRadius: 4,
                backgroundColor: "var(--ttd-parchment-light)",
                fontSize: "var(--ttd-text-compact)",
              }}
            >
              <div style={{ display: "flex", alignItems: "center", gap: 9, minWidth: 190 }}>
                <div style={REFINING_SOCKET_STYLE}>
                  <img
                    src={resolveItemIcon(it.template_id ?? it.item_id, "artifact", null, it.grade)}
                    alt={it.name}
                    width={32}
                    height={32}
                    decoding="sync"
                    style={{ objectFit: "contain" }}
                  />
                </div>
                <div>
                  <strong style={{ color: it.is_natal ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)", display: "inline-flex", alignItems: "center", gap: 4 }}>
                    {it.name}
                    {it.is_natal && <InlineSymbol id="spark_gem" size={14} />}
                  </strong>
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {uiText(lang, "Artifact", "Pháp bảo", "法宝")} · T{displayTier}{atMaxTier ? " (Max)" : ""} · G{it.grade}
                  </div>
                </div>
              </div>
              <div style={FILTER_ROW_STYLE}>
                <span
                  style={{ display: "inline-flex" }}
                  {...createTooltipTriggerProps<HTMLSpanElement>({
                    entityKey: `ui:refining:raise:${it.item_id}`,
                    inlineFallback: buildInlineTooltip(
                      `ui:refining:raise:${it.item_id}`,
                      uiText(lang, "Tier Raise", "Thăng Bậc", "升阶"),
                      atMaxTier
                        ? uiText(lang, "Artifact is already at maximum tier.", "Pháp bảo đã đạt bậc tối đa.", "法宝已达最高品阶。")
                        : it.is_zero_stat
                          ? uiText(lang, "Zero-stat jewelry cannot be tier-raised.", "Trang sức không chỉ số không thể thăng bậc.", "无属性饰品无法升阶。")
                          : uiText(lang, `Raise ${it.name} toward T${Math.min(5, displayTier + 1)}.`, `Thăng bậc ${it.name} lên T${Math.min(5, displayTier + 1)}.`, `将${it.name}升至T${Math.min(5, displayTier + 1)}。`),
                    ),
                  })}
                >
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busyCmd || atMaxTier || it.is_zero_stat}
                    onClick={() =>
                      void onRunAction(
                        () =>
                          dispatchWindowCommand(
                            selectedMaterials.length > 0
                              ? {
                                  kind: "refining_op",
                                  op: "tier_raise",
                                  item_id: it.item_id,
                                  recipe_id: null,
                                  tier: Math.min(5, displayTier + 1),
                                  material_ids: [...selectedMaterials],
                                  extra_key: null,
                                }
                              : {
                                  kind: "craft_action",
                                  action: "tier_raise",
                                  recipe_id: it.item_id,
                                  qty: 1,
                                  target_item_id: it.item_id,
                                },
                          ),
                        "craft_masterwork",
                        "craft_forge",
                      )
                    }
                  >
                    {atMaxTier
                      ? uiText(lang, "Max Tier", "Đỉnh Bậc", "已满阶")
                      : uiText(lang, "Tier Raise", "Thăng bậc", "升阶")}
                  </button>
                </span>
                {it.is_natal && (
                  <span
                    style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass-bright)" }}
                    data-testid={`badge-refining-natal-nurture-${it.item_id}`}
                    tabIndex={0}
                    {...createTooltipTriggerProps({
                      entityKey: `ui:refining:natal:${it.item_id}`,
                      inlineFallback: buildInlineTooltip(
                        `ui:refining:natal:${it.item_id}`,
                        uiText(lang, "Natal Artifact Nurture", "Ôn Dưỡng Bản Mệnh", "本命温养"),
                        uiText(
                          lang,
                          "Natal artifacts are nurtured passively each season.",
                          "Pháp bảo bản mệnh tự động ôn dưỡng mỗi quý.",
                          "本命法宝每季自动温养。",
                        ),
                      ),
                    })}
                  >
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
                  const blockedNamed =
                    isNamedOrUnique &&
                    (op === "temper_affixes" || op === "elevate_grade" || op === "reattune_masterwork_art");
                  const blockedZeroStat =
                    it.is_zero_stat &&
                    (op === "commission_tier_raise" || op === "reattune_masterwork_art");
                  const blockedElevateCap = op === "elevate_grade" && it.grade >= Math.min(4, it.tier + 2);
                  const blockedReattune = op === "reattune_masterwork_art" && it.grade < 3;
                  const blockedTemper = op === "temper_affixes" && (it.affix_count ?? 1) === 0;
                  const isArmedNatal = op === "attune_natal" && armedNatalId === it.item_id;
                  const isDisabled =
                    busyCmd ||
                    blockedMaxTier ||
                    alreadyNatal ||
                    blockedNotEquipped ||
                    blockedNamed ||
                    blockedZeroStat ||
                    blockedElevateCap ||
                    blockedReattune ||
                    blockedTemper;
                  return (
                    <span
                      key={op}
                      style={{ display: "inline-flex" }}
                      {...createTooltipTriggerProps<HTMLSpanElement>({
                        entityKey: `ui:refining:op:${op}:${it.item_id}`,
                        inlineFallback: buildInlineTooltip(
                          `ui:refining:op:${op}:${it.item_id}`,
                          uiText(lang, en, vi, zh),
                          blockedNamed
                            ? uiText(lang, "Named/unique relics cannot be altered.", "Danh bảo/kỳ vật duy nhất không thể cải tạo.", "名器/唯一法宝不可改造。")
                            : blockedZeroStat
                              ? uiText(lang, "Zero-stat jewelry cannot be upgraded.", "Trang sức không chỉ số không thể nâng cấp.", "无属性饰品无法强化。")
                              : blockedNotEquipped
                                ? uiText(lang, "Equip this artifact before attuning it as natal.", "Hãy trang bị pháp bảo trước khi tế luyện bản mệnh.", "请先装备此法宝再祭炼本命。")
                                : op === "commission_tier_raise" && selectedMaterials.length === 0
                                  ? uiText(lang, "Select materials first to commission.", "Hãy chọn nguyên liệu trước khi ủy thác.", "请先选择材料再委托。")
                                  : blockedElevateCap
                                    ? uiText(lang, "Grade is at the cap for this tier.", "Phẩm cấp đã chạm trần của bậc này.", "已达本阶品质上限。")
                                    : blockedMaxTier
                                      ? uiText(lang, "Artifact is already at maximum tier.", "Pháp bảo đã đạt bậc tối đa.", "法宝已达最高品阶。")
                                      : alreadyNatal
                                        ? uiText(lang, "Already bound as your natal artifact.", "Đã là pháp bảo bản mệnh.", "已是本命法宝。")
                                        : blockedReattune
                                          ? uiText(lang, "Requires a Grade 3+ masterwork artifact.", "Cần pháp bảo danh phẩm từ Phẩm 3 trở lên.", "需要3品及以上绝品法宝。")
                                          : blockedTemper
                                            ? uiText(lang, "Artifact has no rolled affixes to temper.", "Pháp bảo chưa có từ điều để tôi luyện.", "法宝尚无可供淬炼的词条。")
                                            : uiText(lang, `Apply ${en} to ${it.name}.`, `Thực hiện ${vi} trên ${it.name}.`, `对${it.name}执行${zh}。`),
                        ),
                      })}
                    >
                      <button
                        type="button"
                        className={`ttd-btn ttd-btn-compact ${isArmedNatal ? "ttd-btn-commit" : ""}`}
                        disabled={isDisabled}
                        data-testid={`btn-refining-${op}-${it.item_id}`}
                        onClick={() => {
                          if (op === "attune_natal" && !isArmedNatal) {
                            setArmedNatalId(it.item_id);
                            return;
                          }
                          if (isArmedNatal) setArmedNatalId(null);
                          void onRunAction(
                            () =>
                              dispatchWindowCommand(
                                buildRefiningItemOpCommand({
                                  op,
                                  itemId: it.item_id,
                                  zeroBasedTier: it.tier,
                                  selectedMaterials,
                                }),
                              ),
                            "refining",
                            "craft_forge",
                          );
                        }}
                      >
                        {isArmedNatal
                          ? uiText(lang, "Confirm Natal?", "Xác nhận bản mệnh?", "确认祭炼？")
                          : uiText(lang, en, vi, zh)}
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
