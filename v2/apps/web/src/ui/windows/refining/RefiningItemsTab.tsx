/**
 * Temper, Nurture, Tier-Raise & Natal Attunement bench for Refining (`refining/`).
 */

import type { RefiningItemDto, RefiningRecipeDto } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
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
                    style={{ objectFit: "contain" }}
                  />
                </div>
                <div>
                  <strong style={{ color: it.is_natal ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)" }}>
                    {it.name} {it.is_natal ? "✦" : ""}
                  </strong>
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {uiText(lang, "Artifact", "Pháp bảo", "法宝")} · T{displayTier}{atMaxTier ? " (Max)" : ""} · G{it.grade}
                  </div>
                </div>
              </div>
              <div style={FILTER_ROW_STYLE}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busyCmd || atMaxTier}
                  title={
                    atMaxTier
                      ? uiText(lang, "Artifact is already at maximum tier.", "Pháp bảo đã đạt bậc tối đa.", "法宝已达最高品阶。")
                      : undefined
                  }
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
                {it.is_natal && (
                  <span
                    style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass-bright)" }}
                    data-testid={`badge-refining-natal-nurture-${it.item_id}`}
                    title={uiText(
                      lang,
                      "Natal artifacts are nurtured passively each season.",
                      "Pháp bảo bản mệnh tự động ôn dưỡng mỗi quý.",
                      "本命法宝每季自动温养。",
                    )}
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
                  const blockedMaxTier = op === "commission_tier_raise" && atMaxTier;
                  const alreadyNatal = op === "attune_natal" && it.is_natal;
                  const blockedReattune = op === "reattune_masterwork_art" && it.grade < 3;
                  const blockedTemper = op === "temper_affixes" && (it.affix_count ?? 1) === 0;
                  return (
                    <button
                      key={op}
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busyCmd || blockedMaxTier || alreadyNatal || blockedReattune || blockedTemper}
                      data-testid={`btn-refining-${op}-${it.item_id}`}
                      title={
                        blockedMaxTier
                          ? uiText(lang, "Artifact is already at maximum tier.", "Pháp bảo đã đạt bậc tối đa.", "法宝已达最高品阶。")
                          : alreadyNatal
                            ? uiText(lang, "Already bound as your natal artifact.", "Đã là pháp bảo bản mệnh.", "已是本命法宝。")
                            : blockedReattune
                              ? uiText(lang, "Requires a Grade 3+ masterwork artifact.", "Cần pháp bảo danh phẩm từ Phẩm 3 trở lên.", "需要3品及以上绝品法宝。")
                              : blockedTemper
                                ? uiText(lang, "Artifact has no rolled affixes to temper.", "Pháp bảo chưa có từ điều để tôi luyện.", "法宝尚无可供淬炼的词条。")
                                : undefined
                      }
                      onClick={() =>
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
                        )
                      }
                    >
                      {uiText(lang, en, vi, zh)}
                    </button>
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
