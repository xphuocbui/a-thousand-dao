/**
 * Extracted Sect Institutional Works, Policy Levers (with bounds/cost/effect hover tooltips),
 * Sovereign Priority Wonder/Work pins + `Clear Priority`, and 50/50 Conserved Treasury Co-Pay
 * toggle (`sect_window.gd:3298-3707`).
 */

import { useEffect, useState } from "react";
import type { SectView } from "@ttd/bridge-types";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import {
  dispatchWindowCommand,
  formatLt,
  formatNum,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { trSect } from "./sect_helpers.js";
import {
  attachTreasuryCopay,
  normalizeSovereignPriorityKey,
  resolveInitialSovereignPriority,
} from "./sect_gates.js";

const SOVEREIGN_PRIORITIES = [
  { id: "balanced", en: "Balanced", vi: "Cân bằng", zh: "均衡" },
  { id: "defense", en: "Defense", vi: "Phòng thủ", zh: "防御" },
  { id: "economy", en: "Economy", vi: "Kinh tế", zh: "经济" },
  { id: "recruitment", en: "Recruitment", vi: "Chiêu mộ", zh: "招徒" },
  { id: "cultivation", en: "Cultivation", vi: "Tu luyện", zh: "修炼" },
  { id: "expansion", en: "Expansion", vi: "Mở rộng", zh: "扩张" },
  { id: "diplomacy", en: "Diplomacy", vi: "Ngoại giao", zh: "外交" },
  { id: "war", en: "War", vi: "Chiến sự", zh: "备战" },
  { id: "treasury", en: "Treasury", vi: "Quốc khố", zh: "国库" },
] as const;

const LEVER_EFFECT_COPY: Readonly<Record<string, readonly [string, string, string]>> = {
  tax: [
    "Raises regional market tax rate (+2.5% per step) and treasury income; lowers merchant goodwill.",
    "Tăng thuế phường thị (+2,5% mỗi bậc) và thu quốc khố; giảm thiện cảm thương nhân.",
    "提升坊市税率（每档+2.5%）与国库收入，但会降低商旅好感。",
  ],
  expansion: [
    "Increases provincial claims and border ambition; Compact Keeper (Thiên Xu) is capped at 1.",
    "Tăng tham vọng mở rộng lãnh địa; Thiên Xu Tông (Thủ Ước) bị giới hạn tối đa bậc 1.",
    "提升领土扩张意愿；守约宗门（天枢宗）上限锁于 1 档。",
  ],
  openness: [
    "Lowers outsider fees at Great Projects and draws foreign trade caravans.",
    "Giảm phí khách ngoài tại Đại Công Trình và thu hút thương đội phương xa.",
    "降低外来修士使用大工程的费用，并吸引远方商队。",
  ],
  war_readiness: [
    "Boosts sect military mobilization and upkeep allocation during conflicts.",
    "Tăng năng lực huy động chiến sự và ngân sách quân bị khi giao tranh.",
    "提升宗门战备动员与战时军费配比。",
  ],
  recruitment: [
    "Lowers the standing threshold required for new cultivators to join this sect (−10 standing/step).",
    "Giảm ngưỡng uy tín yêu cầu để chiêu mộ đệ tử mới (−10 uy tín mỗi bậc).",
    "降低新弟子拜入所需的声望门槛（每档 -10 声望）。",
  ],
};

export interface SectWorksSectionProps {
  readonly sectId?: string;
  readonly sectKey?: string;
  readonly treasuryLt?: number;
  readonly works: readonly SectView["works"][number][];
  readonly levers: readonly SectView["levers"][number][];
  readonly pinnableWonders?: readonly SectView["pinnable_wonders"][number][];
  readonly pinnedWonderId?: string | null;
  readonly pinnedWorkKey?: string | null;
  readonly canLeadSect: boolean;
  readonly canAdjustLevers?: boolean;
  readonly isSectHead?: boolean;
  readonly treasuryCoPay?: boolean;
  readonly onChangeTreasuryCoPay?: (next: boolean) => void;
  readonly treasuryCopayEligible?: boolean;
  readonly treasuryCopayUsed?: boolean;
  readonly treasuryCopayFloorLt?: number;
  /** Server co-pay share (`0.5` = half) and the most the treasury may add this year (`T-066`). */
  readonly treasuryCopayShare?: number;
  readonly treasuryCopayMaxLt?: number;
  readonly leverStoneCost?: number;
  readonly leverContribCost?: number;
  readonly disabledAll: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<void>;
}

/** Renders active sect construction works, stance dials with tooltips, Sovereign Priority & Clear Priority, and Treasury Co-Pay. */
export function SectWorksSection({
  sectId = "",
  sectKey = "",
  treasuryLt = 0,
  works,
  levers,
  pinnableWonders = [],
  pinnedWonderId = null,
  pinnedWorkKey = null,
  canLeadSect,
  canAdjustLevers,
  isSectHead = false,
  treasuryCoPay: treasuryCoPayProp,
  onChangeTreasuryCoPay,
  treasuryCopayEligible,
  treasuryCopayUsed = false,
  treasuryCopayFloorLt,
  treasuryCopayShare,
  treasuryCopayMaxLt,
  leverStoneCost,
  leverContribCost,
  disabledAll,
  lang,
  onRunAction,
}: SectWorksSectionProps) {
  const initialPriority = resolveInitialSovereignPriority(pinnedWonderId, pinnedWorkKey);
  const [priority, setPriority] = useState<string>(initialPriority);
  const [localCoPay, setLocalCoPay] = useState(false);
  const treasuryCoPay = treasuryCoPayProp ?? localCoPay;
  const setTreasuryCoPay = (next: boolean): void => {
    setLocalCoPay(next);
    onChangeTreasuryCoPay?.(next);
  };

  useEffect(() => {
    setPriority(resolveInitialSovereignPriority(pinnedWonderId, pinnedWorkKey));
  }, [sectId, pinnedWonderId, pinnedWorkKey]);

  const allowLevers = canAdjustLevers ?? canLeadSect;
  const isCompactKeeper = sectKey.trim().toLowerCase() === "thien_xu";
  const solvencyFloorLt = treasuryCopayFloorLt ?? null;
  const copaySharePct = Math.round((treasuryCopayShare ?? 0.5) * 100);
  const copayEligible = !treasuryCopayUsed && treasuryCopayEligible === true;
  const floorText = solvencyFloorLt !== null ? formatLt(solvencyFloorLt, lang) : "—";
  const maxText = treasuryCopayMaxLt !== undefined ? formatLt(treasuryCopayMaxLt, lang) : "—";
  const leverCostText =
    leverStoneCost !== undefined && leverContribCost !== undefined
      ? trSect(
          lang,
          `Cost: ${formatNum(leverContribCost, 0)} contrib / ${formatLt(leverStoneCost, lang)}`,
          `Phí: ${formatNum(leverContribCost, 0)} cống hiến / ${formatLt(leverStoneCost, lang)}`,
          `消耗：${formatNum(leverContribCost, 0)} 贡献 / ${formatLt(leverStoneCost, lang)}`,
        )
      : null;
  const copayStateText = treasuryCopayUsed
    ? trSect(lang, "Already used this year (resets next year)", "Đã dùng trong năm nay (đặt lại năm sau)", "本年度已使用（次年重置）")
    : copayEligible
      ? trSect(lang, `Let the treasury pay ${copaySharePct}% of your next decree or treaty`, `Để ngân khố trả ${copaySharePct}% chi phí lệnh hoặc hiệp ước kế tiếp`, `下一次政令或外交由国库承担 ${copaySharePct}%`)
      : trSect(lang, "Needs Elder rank, good standing, and a treasury above its floor", "Cần chức Trưởng Lão, uy tín tốt và ngân khố trên mức sàn", "须长老以上职阶、声望良好，且国库高于底线");

  const knownOptionIds = new Set<string>([
    ...SOVEREIGN_PRIORITIES.map((p) => p.id),
    ...pinnableWonders.map((w) => w.id),
    ...works.map((w) => w.id),
  ]);
  const hasCustomPinned = priority.length > 0 && !knownOptionIds.has(priority);
  const hasPinnedTarget = (pinnedWonderId !== null && pinnedWonderId.trim().length > 0) || (pinnedWorkKey !== null && pinnedWorkKey.trim().length > 0);

  const copayTip = createTooltipTriggerProps<HTMLLabelElement>({
    entityKey: "ui:sect:treasury_copay",
    inlineFallback: buildInlineTooltip(
      "ui:sect:treasury_copay",
      trSect(lang, "Conserved Treasury Co-Pay", "Đồng Chi Ngân Khố", "国库共担"),
      trSect(
        lang,
        `Once a year the treasury can pay ${copaySharePct}% of a diplomacy or lever cost, as long as it keeps at least ${floorText}.`,
        `Mỗi năm một lần, ngân khố có thể trả ${copaySharePct}% chi phí ngoại giao hoặc đòn bẩy, miễn là còn giữ ít nhất ${floorText}.`,
        `每年一次，国库可承担外交或政令开销的 ${copaySharePct}%，但须至少留存 ${floorText}。`,
      ),
    ),
  });

  return (
    <section style={PANEL_CARD_STYLE}>
      <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
        {trSect(lang, "INSTITUTIONAL WORKS & POLICY", "CÔNG TRÌNH & CHÍNH SÁCH", "宗门营造与政令")}
      </div>
      {works.length === 0 && levers.length === 0 ? (
        <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
          {trSect(lang, "No active construction works or editable levers.", "Hiện chưa có công trình hay chính sách.", "暂无在建工程或政令。")}
        </div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          {works.map((work) => {
            const pct = work.due_lt > 0 ? Math.min(100, (work.saved_lt / work.due_lt) * 100) : 0;
            const isPinned = pinnedWorkKey === work.id;
            return (
              <div key={work.id} style={{ display: "flex", flexDirection: "column", gap: 3 }}>
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
                  <strong>{work.label}</strong>
                  <div style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
                    <span style={{ color: "var(--ttd-ink-gilt)" }}>{formatLt(work.saved_lt, lang)} / {formatLt(work.due_lt, lang)}</span>
                    {isSectHead && (
                      <button
                        type="button"
                        className={isPinned ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-btn ttd-btn-compact"}
                        disabled={disabledAll}
                        data-testid={`btn-sect-pin-work-${work.id}`}
                        onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "world_misc_op", op: "pin_sovereign_priority", target_id: sectId || work.id, aux_id: normalizeSovereignPriorityKey(work.id), flag: null }))}
                      >
                        {isPinned ? trSect(lang, "Pinned", "Đã ghim", "已置顶") : trSect(lang, "Pin", "Ghim", "置顶")}
                      </button>
                    )}
                  </div>
                </div>
                <div style={{ height: 6, backgroundColor: "var(--ttd-lacquer-deep)", borderRadius: 2, overflow: "hidden" }}>
                  <div style={{ width: `${pct}%`, height: "100%", backgroundColor: "var(--ttd-cult-bar-fill)" }} />
                </div>
              </div>
            );
          })}

          {levers.map((lever) => {
            const effMax = isCompactKeeper && lever.id.toLowerCase() === "expansion" ? Math.min(lever.max, 1) : lever.max;
            const copy = LEVER_EFFECT_COPY[lever.id.toLowerCase()];
            const effectLine = copy ? trSect(lang, copy[0], copy[1], copy[2]) : trSect(lang, "Adjusts sect administrative posture.", "Điều chỉnh chính sách tông môn.", "调整宗门政令姿态。");
            const dialTipText = `${trSect(lang, `Bounds: ${lever.min}..${effMax}`, `Giới hạn: ${lever.min}..${effMax}`, `范围：${lever.min}..${effMax}`)}${isCompactKeeper && lever.id.toLowerCase() === "expansion" ? trSect(lang, " (Compact Keeper cap 1)", " (Thủ Ước tối đa 1)", "（守约上限 1）") : ""} · ${leverCostText !== null ? `${leverCostText} · ` : ""}${effectLine}`;
            const dialTip = createTooltipTriggerProps<HTMLSpanElement>({
              entityKey: `ui:sect:lever:${lever.id}`,
              inlineFallback: buildInlineTooltip(`ui:sect:lever:${lever.id}`, lever.label, dialTipText, `${formatNum(lever.value, 0)} / ${effMax}`),
            });
            const decTip = createTooltipTriggerProps<HTMLButtonElement>({
              entityKey: `ui:sect:lever-dec:${lever.id}`,
              inlineFallback: buildInlineTooltip(`ui:sect:lever-dec:${lever.id}`, `${lever.label} (−1)`, dialTipText),
            });
            const incTip = createTooltipTriggerProps<HTMLButtonElement>({
              entityKey: `ui:sect:lever-inc:${lever.id}`,
              inlineFallback: buildInlineTooltip(`ui:sect:lever-inc:${lever.id}`, `${lever.label} (+1)`, dialTipText),
            });

            return (
              <div key={lever.id} style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, fontSize: "var(--ttd-text-compact)" }}>
                <span {...dialTip} style={{ cursor: "help", textDecoration: "underline dotted var(--ttd-sepia-line)" }}>{lever.label}</span>
                <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={disabledAll || !allowLevers || lever.value <= lever.min}
                    data-testid={`btn-sect-lever-dec-${lever.id}`}
                    {...decTip}
                    onClick={() => void onRunAction(() => dispatchWindowCommand(attachTreasuryCopay({ kind: "sect_lever", lever_id: lever.id, value: -1 }, treasuryCoPay && copayEligible)))}
                  >
                    −
                  </button>
                  <span {...dialTip} style={{ minWidth: 38, textAlign: "center", fontWeight: 700, color: "var(--ttd-ink-gilt)", cursor: "help" }}>
                    {formatNum(lever.value, 2)}
                  </span>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={disabledAll || !allowLevers || lever.value >= effMax}
                    data-testid={`btn-sect-lever-inc-${lever.id}`}
                    {...incTip}
                    onClick={() => void onRunAction(() => dispatchWindowCommand(attachTreasuryCopay({ kind: "sect_lever", lever_id: lever.id, value: 1 }, treasuryCoPay && copayEligible)))}
                  >
                    +
                  </button>
                </div>
              </div>
            );
          })}
        </div>
      )}

      {canLeadSect && (
        <div style={{ display: "flex", flexDirection: "column", gap: 7, marginTop: 6, paddingTop: 6, borderTop: "1px solid var(--ttd-parchment-border)", fontSize: "var(--ttd-text-xs)" }}>
          {/* Separate Wonder Pin Chips + Dropdown + Explicit Clear Priority */}
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", flexWrap: "wrap", gap: 6 }}>
            <span style={{ fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
              {trSect(lang, "Sovereign Priority", "Ưu Tiên Tông Chủ", "宗主方针")}
              {hasPinnedTarget && (
                <span style={{ marginLeft: 6, color: "var(--ttd-jade)", fontWeight: 600 }}>
                  ({pinnedWonderId || pinnedWorkKey})
                </span>
              )}
            </span>
            <div style={{ display: "flex", alignItems: "center", gap: 4, flexWrap: "wrap" }}>
              <select
                className="ttd-input"
                style={{ flex: "none", width: 156, fontSize: "var(--ttd-text-xs)", padding: "2px 4px" }}
                value={priority}
                disabled={disabledAll || !isSectHead}
                aria-label={trSect(lang, "Sovereign priority", "Ưu tiên tông chủ", "宗主方针")}
                data-testid="sect-sovereign-priority-select"
                onChange={(ev) => setPriority(ev.currentTarget.value)}
              >
                <optgroup label={trSect(lang, "Focus Tracks", "Phương Hướng", "发展方向")}>
                  {SOVEREIGN_PRIORITIES.map((p) => <option key={p.id} value={p.id}>{trSect(lang, p.en, p.vi, p.zh)}</option>)}
                </optgroup>
                {pinnableWonders.length > 0 && (
                  <optgroup label={trSect(lang, "Great Projects", "Đại Công Trình", "宗门奇观")}>
                    {pinnableWonders.map((w) => <option key={w.id} value={w.id}>{w.label}</option>)}
                  </optgroup>
                )}
                {works.length > 0 && (
                  <optgroup label={trSect(lang, "Sect Works", "Công Trình Tông Môn", "宗门工程")}>
                    {works.map((w) => <option key={w.id} value={w.id}>{w.label}</option>)}
                  </optgroup>
                )}
                {hasCustomPinned && <option value={priority}>{priority}</option>}
              </select>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-active"
                disabled={disabledAll || !isSectHead}
                data-testid="btn-sect-pin-sovereign-priority"
                onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "world_misc_op", op: "pin_sovereign_priority", target_id: sectId.length > 0 ? sectId : priority, aux_id: normalizeSovereignPriorityKey(priority), flag: null }))}
              >
                {trSect(lang, "Pin Priority", "Định Ưu Tiên", "定下优先级")}
              </button>
              <button
                type="button"
                className="ttd-wood-btn"
                disabled={disabledAll || !isSectHead}
                data-testid="btn-sect-clear-priority"
                onClick={() => {
                  setPriority("balanced");
                  void onRunAction(() => dispatchWindowCommand({ kind: "world_misc_op", op: "pin_sovereign_priority", target_id: sectId, aux_id: "", flag: null }));
                }}
              >
                {trSect(lang, "Clear Priority", "Bỏ ghim", "清除优先")}
              </button>
            </div>
          </div>

          {/* 50/50 Conserved Treasury Co-Pay Toggle (`sect_window.gd:3620-3705`) */}
          <div
            data-testid="sect-treasury-copay-box"
            style={{
              padding: "6px 8px",
              borderRadius: 2,
              border: "1px solid var(--ttd-brass-dim)",
              backgroundColor: "var(--ttd-parchment-well)",
              display: "flex",
              flexDirection: "column",
              gap: 4,
            }}
          >
            <strong style={{ color: "var(--ttd-ink-gilt)" }}>
              {trSect(lang, "Conserved Treasury Co-Pay (once a year)", "Đồng Chi Ngân Khố (mỗi năm một lần)", "国库共担（每年一次）")}
            </strong>
            <div style={{ color: "var(--ttd-ink-muted)" }}>
              {trSect(
                lang,
                `Treasury ${formatLt(treasuryLt, lang)}, keeps at least ${floorText}. Can add up to ${maxText}.`,
                `Ngân khố ${formatLt(treasuryLt, lang)}, giữ lại ít nhất ${floorText}. Có thể góp tối đa ${maxText}.`,
                `国库 ${formatLt(treasuryLt, lang)}，至少留存 ${floorText}，最多可出 ${maxText}。`,
              )}
            </div>
            <label {...copayTip} style={{ display: "inline-flex", alignItems: "center", gap: 6, cursor: copayEligible ? "pointer" : "not-allowed", opacity: copayEligible ? 1 : 0.65 }}>
              <input
                type="checkbox"
                checked={treasuryCoPay && copayEligible}
                disabled={disabledAll || !copayEligible}
                data-testid="sect-treasury-copay-toggle"
                onChange={(ev) => setTreasuryCoPay(ev.currentTarget.checked)}
              />
              <span>
                {copayStateText}
              </span>
            </label>
          </div>
        </div>
      )}
    </section>
  );
}
