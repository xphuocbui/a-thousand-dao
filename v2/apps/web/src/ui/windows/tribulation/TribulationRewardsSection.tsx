/**
 * Extracted rewards & preparation checklist sections for `tribulation/route.tsx`
 * (`W21-12-09`, `W21-12-13`):
 * - Removes duplicate `prep_notes` (already shown in `TribulationConfirmGrid` Quadrant 2).
 * - Surfaces owned/ready counts & Rosewood destination tooltips on all 4 prep cards.
 * - Wires tooltips onto Post-Tribulation Reward cards and Claim CTA.
 */

import type { TribulationDetailView } from "@ttd/bridge-types";
import {
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  navigateToWindow,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { TRIBULATION_PREP_CHECKLIST, type TribulationPrepItem } from "./tribulation_helpers.js";

export interface TribulationPrepCounts {
  readonly breakthroughPills: number;
  readonly phaCanhCount: number;
  readonly defenseTalismans: number;
}

export interface TribulationLowerSectionsProps {
  readonly data: TribulationDetailView;
  readonly lang: UiLang;
  readonly activeReward: string;
  readonly onSelectReward: (rewardId: string) => void;
  readonly prepCounts?: TribulationPrepCounts;
  readonly busyCmd: boolean;
  readonly locked: boolean;
  readonly onRunCommand: (
    fn: () => Promise<WindowCommandResult>,
    kind: "attempt" | "ascension" | "meditate" | "reward" | "retire",
  ) => Promise<void>;
}

function prepWindowName(kind: TribulationPrepItem["targetKind"], lang: UiLang): string {
  switch (kind) {
    case "inventory": return uiText(lang, "the Inventory", "Hành Trang", "行囊");
    case "talismans": return uiText(lang, "the Talismans window", "cửa sổ Phù Lục", "符箓窗口");
    case "abode": return uiText(lang, "the Cave Abode", "Động Phủ", "洞府");
    case "dao_do": return uiText(lang, "the Đạo Đồ", "Đạo Đồ", "道图");
  }
}

function resolvePrepCardBadge(
  itemId: string,
  counts: TribulationPrepCounts | undefined,
  lang: UiLang,
): string {
  if (counts === undefined) return uiText(lang, "Open ›", "Mở ›", "前往 ›");
  if (itemId === "pill") {
    return uiText(lang, `${counts.breakthroughPills} owned`, `Có ${counts.breakthroughPills}`, `持有 ${counts.breakthroughPills}`);
  }
  if (itemId === "ward_talisman") {
    return uiText(lang, `${counts.defenseTalismans} ready`, `Sẵn ${counts.defenseTalismans}`, `就绪 ${counts.defenseTalismans}`);
  }
  if (itemId === "mind_talisman") {
    return uiText(lang, `${counts.phaCanhCount} ready`, `Sẵn ${counts.phaCanhCount}`, `就绪 ${counts.phaCanhCount}`);
  }
  return uiText(lang, "Abode ›", "Động phủ ›", "洞府 ›");
}

/** Preparation checklist & post-tribulation rewards sections (zero duplicate prep_notes). */
export function TribulationLowerSections({
  data,
  lang,
  activeReward,
  onSelectReward,
  prepCounts,
  busyCmd,
  locked,
  onRunCommand,
}: TribulationLowerSectionsProps) {
  const claimTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:tribulation:claim-reward",
    inlineFallback: buildInlineTooltip(
      "ui:tribulation:claim-reward",
      uiText(lang, "Post-Tribulation Reward", "Thưởng Sau Độ Kiếp", "渡劫赐福"),
      !data.pending
        ? uiText(lang, "Survive a pending heavenly tribulation to claim a reward.", "Cần vượt qua thiên kiếp đang chờ để nhận phần thưởng.", "渡过当前天劫后方可领取天道赐福。")
        : uiText(lang, "Claim the selected heavenly reward and resume normal play.", "Nhận phần thưởng thiên kiếp đã chọn và tiếp tục hành trình.", "领取所选天劫赐福并恢复正常游玩。"),
    ),
  });

  return (
    <>
      <section style={SECTION_STYLE}>
        <h3 style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "Preparation Pills & Wards", "Chuẩn Bị Đan Phù & Hộ Trận", "丹药与护身筹备")}</span>
        </h3>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(210px, 1fr))", gap: 8 }}>
          {TRIBULATION_PREP_CHECKLIST.map((item) => {
            const label = uiText(lang, item.en, item.vi, item.zh);
            const badge = resolvePrepCardBadge(item.id, prepCounts, lang);
            const cardTip = createTooltipTriggerProps<HTMLButtonElement>({
              entityKey: `ui:tribulation:prep:${item.id}`,
              inlineFallback: buildInlineTooltip(
                `ui:tribulation:prep:${item.id}`,
                label,
                uiText(
                  lang,
                  `Opens ${prepWindowName(item.targetKind, lang)} to check or prepare supplies (${badge}).`,
                  `Mở ${prepWindowName(item.targetKind, lang)} để kiểm tra hoặc chuẩn bị (${badge}).`,
                  `前往${prepWindowName(item.targetKind, lang)}检查或筹备渡劫物资（${badge}）。`,
                ),
              ),
            });
            return (
              <button
                key={item.id}
                type="button"
                data-testid={`tribulation-prep-card-${item.id}`}
                onClick={() => navigateToWindow(item.targetKind, "")}
                {...cardTip}
                style={{
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "space-between",
                  gap: 8,
                  padding: "7px 9px",
                  borderRadius: 4,
                  border: "1px solid var(--ttd-parchment-border)",
                  backgroundColor: "var(--ttd-parchment-light)",
                  color: "var(--ttd-ink-dark)",
                  fontSize: "var(--ttd-text-compact)",
                  textAlign: "left",
                  cursor: "pointer",
                }}
              >
                <span style={{ display: "inline-flex", alignItems: "center", gap: 8, minWidth: 0 }}>
                  <img
                    src={item.iconUrl}
                    alt=""
                    aria-hidden="true"
                    width={28}
                    height={28}
                    decoding="sync"
                    style={{ flexShrink: 0, objectFit: "contain", borderRadius: 3, backgroundColor: "var(--ttd-lacquer-deep)", padding: 2 }}
                  />
                  <strong style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{label}</strong>
                </span>
                <span style={{ ...PILL_BADGE_STYLE, flexShrink: 0 }}>{badge}</span>
              </button>
            );
          })}
        </div>
      </section>

      <section style={SECTION_STYLE}>
        <h3 style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "Post-Tribulation Rewards", "Thưởng Sau Độ Kiếp", "渡劫赐福")}</span>
          <span style={SUBTLE_LABEL_STYLE}>{data.rewards.length}</span>
        </h3>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(220px, 1fr))", gap: 8 }}>
          {data.rewards.map((reward) => {
            const selected = activeReward === reward.reward_id;
            const rewardTip = createTooltipTriggerProps<HTMLButtonElement>({
              entityKey: `ui:tribulation:reward:${reward.reward_id}`,
              inlineFallback: buildInlineTooltip(`ui:tribulation:reward:${reward.reward_id}`, reward.title, reward.summary),
            });
            return (
              <button
                key={reward.reward_id}
                type="button"
                data-testid={`tribulation-reward-${reward.reward_id}`}
                onClick={() => onSelectReward(reward.reward_id)}
                {...rewardTip}
                style={{
                  display: "flex",
                  flexDirection: "column",
                  gap: 4,
                  padding: 10,
                  borderRadius: 4,
                  border: `1.5px solid ${selected ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"}`,
                  backgroundColor: selected ? "var(--ttd-parchment-recess)" : "var(--ttd-parchment-light)",
                  color: "var(--ttd-ink-dark)",
                  fontFamily: "var(--ttd-font-body)",
                  textAlign: "left",
                  cursor: "pointer",
                }}
              >
                <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }}>
                  {reward.title}
                </strong>
                <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
                  {reward.summary}
                </span>
              </button>
            );
          })}
        </div>
        <div>
          <span style={{ display: "inline-flex" }} {...claimTip}>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={busyCmd || locked || !data.pending || activeReward.length === 0}
              data-testid="btn-tribulation-claim-reward"
              onClick={() =>
                void onRunCommand(
                  () =>
                    dispatchWindowCommand({
                      kind: "choose_tribulation_reward",
                      reward_id: activeReward,
                    }),
                  "reward",
                )
              }
            >
              {data.pending
                ? uiText(lang, "Choose Selected Reward", "Chọn Phần Thưởng", "领取所选赐福")
                : uiText(lang, "No Pending Reward", "Chưa Có Phần Thưởng", "暂无待领赐福")}
            </button>
          </span>
        </div>
      </section>
    </>
  );
}
