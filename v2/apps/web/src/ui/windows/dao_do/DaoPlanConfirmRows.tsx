/**
 * Inline confirm rows of the Dao Do toolbar (`T-033`): commit the active tab's plan, and Keep / Discard / Cancel
 * before a pending plan is left behind. Same rows for all three tabs.
 */

import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import type { L10nStore } from "../../../l10n/l10n.js";
import { describeTabPlan, describeWholePlan, formatPlanPoints, type DaoPlanOverview, type DaoTabPlan } from "./dao_plan_summary.js";

interface RowText {
  readonly locale: SupportedUiLocale;
  readonly l10n: L10nStore | undefined;
}

export function DaoApplyConfirmRow({
  plan, disabled, locale, l10n, onConfirm, onCancel,
}: RowText & {
  readonly plan: DaoTabPlan;
  readonly disabled: boolean;
  readonly onConfirm: () => void;
  readonly onCancel: () => void;
}) {
  const target = (plan.targetName ?? "").trim();
  const steps = describeTabPlan(plan, locale);
  const what = target.length > 0 ? trUiText(locale, `${steps} (${target})`, `${steps} (${target})`, `${steps}「${target}」`, l10n) : steps;
  const fee = plan.reallocateFeeLt ?? 0;
  const points = formatPlanPoints(plan.pointCost, locale);
  const cost = fee > 0 ? trUiText(locale, `${points} + ${fee} LT`, `${points} + ${fee} LT`, `${points} + ${fee} 灵石`, l10n) : points;
  return (
    <div className="dao-confirm-row" role="alert" data-testid="dao-apply-confirm-row">
      <span>
        {trUiText(locale, `Commit ${what} for ${cost}?`, `Xác nhận ${what} với ${cost}?`, `确认提交${what}（${cost}）？`, l10n)}
        {plan.deltaLines.length > 0 && <span className="dao-muted"> {plan.deltaLines.slice(0, 4).join(" · ")}</span>}
        {plan.blockReason.length > 0 && <strong className="dao-hover-warn"> {plan.blockReason}</strong>}
      </span>
      <div className="dao-row">
        <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={disabled || plan.blockReason.length > 0} data-testid="btn-dao-allocate-confirm" onClick={onConfirm}>
          {trUiText(locale, "Confirm Apply", "Xác nhận", "确认应用", l10n)}
        </button>
        <button type="button" className="ttd-btn ttd-btn-compact" data-testid="btn-dao-allocate-cancel" onClick={onCancel}>
          {trUiText(locale, "Cancel", "Hủy", "取消", l10n)}
        </button>
      </div>
    </div>
  );
}

export function DaoLeaveConfirmRow({
  kind, plan, overview, discardDisabled = false, locale, l10n, onKeep, onDiscard, onCancel,
}: RowText & {
  readonly kind: "tab" | "leave";
  readonly plan: DaoTabPlan;
  readonly overview: DaoPlanOverview;
  /** True while a command runs: the plan cannot be dropped then, but it can still be kept. */
  readonly discardDisabled?: boolean;
  readonly onKeep: () => void;
  readonly onDiscard: () => void;
  readonly onCancel: () => void;
}) {
  const what = kind === "leave" ? describeWholePlan(overview, locale) : `${describeTabPlan(plan, locale)} · ${formatPlanPoints(plan.pointCost, locale)}`;
  return (
    <div className="dao-confirm-row" role="alert" data-testid="dao-tab-confirm-row" data-confirm-kind={kind}>
      <span>
        {kind === "leave"
          ? trUiText(locale, `Your plan is not applied yet: ${what}. Keep it for next time?`, `Kế hoạch chưa áp dụng: ${what}. Giữ lại cho lần sau?`, `规划尚未应用：${what}。保留到下次吗？`, l10n)
          : trUiText(locale, `This tab has a plan you have not applied: ${what}.`, `Thẻ này có kế hoạch chưa áp dụng: ${what}.`, `当前标签页有未应用的规划：${what}。`, l10n)}
      </span>
      <div className="dao-row">
        <button type="button" className="ttd-btn ttd-btn-compact" data-testid="btn-confirm-keep-plan" onClick={onKeep}>
          {trUiText(locale, "Keep", "Giữ lại", "保留", l10n)}
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-commit"
          disabled={discardDisabled}
          title={discardDisabled ? trUiText(locale, "Wait for the current action to finish before discarding.", "Chờ thao tác hiện tại hoàn tất trước khi hủy bỏ.", "请等待当前操作完成后再放弃。", l10n) : undefined}
          data-testid="btn-confirm-discard-plan"
          onClick={onDiscard}
        >
          {trUiText(locale, "Discard", "Hủy bỏ", "放弃", l10n)}
        </button>
        <button type="button" className="ttd-btn ttd-btn-compact" data-testid="btn-confirm-cancel-leave" onClick={onCancel}>
          {trUiText(locale, "Cancel", "Hủy", "取消", l10n)}
        </button>
      </div>
    </div>
  );
}
