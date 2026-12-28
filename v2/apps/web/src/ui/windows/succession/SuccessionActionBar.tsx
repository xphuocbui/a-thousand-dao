/**
 * Sticky v1 bottom action bar for Succession (`V19` SU-03).
 *
 * Left: primary heir/mantle commit CTAs (`Pass Mantle`, `Default Heir`)
 * Right: `Keep Watching World` (`Detach to Observer` w/ `badge_observer_eye.png`),
 * `Retire Peacefully`, `Finalize Sandbox Death`, and `End this playthrough`.
 */

import {
  FILTER_ROW_STYLE,
  dispatchWindowCommand,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import type { RebirthConfigState } from "./SuccessionRebirthPanel.js";
import { doesModeBlockContinue, resolveRetireNavigationFlags } from "./succession_logic.js";

function attachRebirthOverrides<T extends object>(
  cmd: T,
  config: RebirthConfigState,
): T & {
  readonly rebirth_name: string | null;
  readonly rebirth_gender: string;
  readonly rebirth_birth_mode: string;
  readonly rebirth_origin_id: string | null;
  readonly rebirth_custom_talents: Record<string, number> | null;
  readonly rebirth_custom_purities: Record<string, number> | null;
  readonly rebirth_custom_variants: string[] | null;
} {
  const isCustom = config.birthMode === "tu_dinh";
  const customPurities: Record<string, number> = {};
  if (isCustom) {
    for (const [k, v] of Object.entries(config.purities)) {
      if (typeof v === "number" && Number.isFinite(v)) customPurities[k] = v;
    }
  }
  return {
    ...cmd,
    rebirth_name: config.name.trim() || null,
    rebirth_gender: config.gender,
    rebirth_birth_mode: config.birthMode,
    rebirth_origin_id: config.originId.trim() || null,
    rebirth_custom_talents: isCustom ? { ...config.stats } : null,
    rebirth_custom_purities: isCustom ? customPurities : null,
    rebirth_custom_variants: isCustom ? [...config.variants] : null,
  };
}

export { doesModeBlockContinue, resolveRetireNavigationFlags };

export type SuccessionArmedAction =
  | "succeed"
  | "default_heir"
  | "retire"
  | "end_playthrough"
  | "detach"
  | "sandbox";

export interface SuccessionActionBarProps {
  readonly postDeath: boolean;
  readonly sandboxActive: boolean;
  readonly canDetachObserver: boolean;
  readonly canRetirePeacefully: boolean;
  readonly playthroughMode?: string | null;
  readonly heirCount: number;
  readonly activeHeirId: string | null;
  readonly activeHeirName: string | null;
  readonly activeHeirKarmaCost: number | null;
  readonly defaultHeirKarmaCost?: number | null;
  readonly karmaTotal: number | null;
  readonly insufficientKarma: boolean;
  readonly inheritAbode?: boolean;
  readonly reattuneAbode?: boolean;
  readonly priorityItemIds?: readonly string[];
  readonly extraPerks?: number;
  readonly rebirthSelected?: boolean;
  readonly rebirthConfig?: RebirthConfigState;
  readonly armedAction: SuccessionArmedAction | null;
  readonly onArm: (action: SuccessionArmedAction | null) => void;
  readonly busyCmd: boolean;
  readonly actionDisabled: boolean;
  readonly lang: UiLang;
  readonly onLivingExit: () => void;
  readonly onRequestKeepWatching?: () => void;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    pulseSamsara?: boolean,
    exitOnSuccess?: boolean,
    openTitleOnSuccess?: boolean,
  ) => Promise<void>;
}

/** Pinned sticky bottom action bar mounted inside `<FullScreenParchmentShell footer={...}>`. */
export function SuccessionActionBar({
  postDeath,
  sandboxActive,
  canDetachObserver,
  canRetirePeacefully,
  playthroughMode,
  heirCount,
  activeHeirId,
  activeHeirName,
  activeHeirKarmaCost,
  defaultHeirKarmaCost = null,
  karmaTotal,
  insufficientKarma,
  inheritAbode = true,
  reattuneAbode = false,
  priorityItemIds = [],
  extraPerks = 0,
  rebirthSelected = false,
  rebirthConfig,
  armedAction,
  onArm,
  busyCmd,
  actionDisabled,
  lang,
  onLivingExit,
  onRequestKeepWatching,
  onRunAction,
}: SuccessionActionBarProps) {
  const modeBlocksContinue = doesModeBlockContinue(playthroughMode);
  const isSandboxMode = playthroughMode === "sandbox" || sandboxActive;
  const defaultHeirInsufficientKarma =
    karmaTotal !== null && defaultHeirKarmaCost !== null && karmaTotal < defaultHeirKarmaCost;
  const showSucceedHint =
    postDeath &&
    (modeBlocksContinue || heirCount === 0 || insufficientKarma || karmaTotal === null);

  const succeedDisabled =
    actionDisabled ||
    !postDeath ||
    (activeHeirId === null && !rebirthSelected) ||
    insufficientKarma ||
    modeBlocksContinue;
  const succeedReason = !postDeath
    ? uiText(lang, "Passing the mantle becomes available once this life concludes.", "Truyền vị chỉ mở sau khi kiếp này khép lại.", "此世终结后方可传位给继承人。")
    : modeBlocksContinue
      ? uiText(lang, `Heir succession is unavailable in ${playthroughMode ?? "this"} mode.`, "Chế độ chơi hiện tại không cho phép truyền vị.", "当前模式不支持继承传位。")
      : activeHeirId === null && !rebirthSelected
        ? uiText(lang, "Select an eligible heir in the left column or choose a rebirth option.", "Hãy chọn người kế vị ở cột trái hoặc chọn luân hồi.", "请先在左侧选择继承人或转世选项。")
        : insufficientKarma
          ? uiText(lang, `Insufficient Karma (${karmaTotal} / ${activeHeirKarmaCost}) to pass the mantle.`, `Không đủ nghiệp lực (${karmaTotal} / ${activeHeirKarmaCost}).`, `业力不足（${karmaTotal} / ${activeHeirKarmaCost}）。`)
          : null;
  const succeedTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:succession:pass-mantle",
    inlineFallback: succeedReason !== null ? buildInlineTooltip("ui:succession:pass-mantle", uiText(lang, "Pass Mantle Locked", "Chưa Thể Truyền Vị", "暂不可传位"), succeedReason) : undefined,
    disabled: succeedReason === null,
  });
  const defaultHeirDisabled = actionDisabled || !postDeath || heirCount === 0 || modeBlocksContinue || defaultHeirInsufficientKarma;
  const defaultHeirReason = !postDeath
    ? uiText(lang, "Available only after death to pass the mantle to the eldest living heir.", "Chỉ khả dụng sau khi viên tịch để truyền vị cho trưởng tử/đệ tử.", "仅于身陨后可用，传位予最长在世继承人。")
    : defaultHeirInsufficientKarma
      ? uiText(lang, "Insufficient Karma for the default heir.", "Không đủ nghiệp lực cho người kế vị mặc định.", "业力不足以传位予默认继承人。")
      : modeBlocksContinue
        ? uiText(lang, "Heir succession is disabled in this mode.", "Chế độ này không hỗ trợ kế vị.", "当前模式不支持继承。")
        : null;
  const defaultHeirTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:succession:default-heir",
    inlineFallback: defaultHeirReason !== null ? buildInlineTooltip("ui:succession:default-heir", uiText(lang, "Default Heir Locked", "Kế Vị Mặc Định Đang Khóa", "默认继承未解锁"), defaultHeirReason) : undefined,
    disabled: defaultHeirReason === null,
  });
  const retireTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:succession:retire",
    inlineFallback: !canRetirePeacefully
      ? buildInlineTooltip(
          "ui:succession:retire",
          uiText(lang, "Peaceful Retirement Locked", "Chưa Đủ Điều Kiện Quy Ẩn", "暂不可安然归隐"),
          uiText(lang, "Reach elder years or peak mortal cultivation to retire peacefully.", "Cần đạt tuổi già hoặc đỉnh cảnh giới phàm trần để quy ẩn thanh nhàn.", "须达暮年或凡境巅峰方可安然归隐。"),
        )
      : undefined,
    disabled: canRetirePeacefully,
  });

  return (
    <div style={{ width: "100%", display: "flex", flexDirection: "column", gap: 6 }}>
      {showSucceedHint && (
        <div
          style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", fontStyle: "italic" }}
          data-testid="succession-eligibility-note"
        >
          {modeBlocksContinue
            ? isSandboxMode
              ? uiText(
                  lang,
                  "Sandbox mode does not allow heir succession. Choose Finalize Sandbox Death or Detach to Observer.",
                  "Chế độ Sandbox không cho phép truyền vị. Hãy chọn Kết Thúc Sandbox hoặc Chuyển Sang Quan Sát.",
                  "沙盒模式不支持继承传位。请选择结算沙盒身陨或转为观察模式。",
                )
              : uiText(
                  lang,
                  `Heir succession requires Continue mode (current: ${playthroughMode}). Choose End Playthrough to return to Title.`,
                  `Truyền vị chỉ mở trong chế độ Tiếp Tục (hiện tại: ${playthroughMode}).`,
                  `继承需要续玩模式（当前：${playthroughMode}）。`,
                )
            : heirCount === 0
              ? uiText(
                  lang,
                  "No eligible heirs exist. End Playthrough to begin a new life or detach to Observer mode.",
                  "Không có người kế vị hợp lệ. Hãy kết thúc kiếp này hoặc chuyển sang Quan Sát.",
                  "无可用继承人。请结束本局开启新世，或转为观察模式。",
                )
              : insufficientKarma
                ? uiText(
                    lang,
                    `Insufficient Karma (${karmaTotal} / ${activeHeirKarmaCost}) for this heir.`,
                    `Không đủ nghiệp lực (${karmaTotal} / ${activeHeirKarmaCost}).`,
                    `业力不足（${karmaTotal} / ${activeHeirKarmaCost}）。`,
                  )
                : uiText(
                    lang,
                    "Karma balance & heir cost are verified by the server when passing the mantle.",
                    "Nghiệp lực và chi phí truyền vị được máy chủ kiểm tra khi xác nhận.",
                    "业力余额与传承消耗将于传位时由服务器校验。",
                  )}
        </div>
      )}

      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
        {armedAction !== null ? (
          <div style={FILTER_ROW_STYLE}>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={actionDisabled}
              data-testid={`btn-succession-confirm-${armedAction}`}
              onClick={() => {
                const act = armedAction;
                onArm(null);
                const succeedExtras = {
                  inherit_abode: inheritAbode,
                  reattune_abode: inheritAbode ? reattuneAbode : false,
                  priority_item_ids: priorityItemIds.length > 0 ? [...priorityItemIds] : null,
                  extra_perks: extraPerks > 0 ? extraPerks : null,
                };
                if (act === "succeed") {
                  const baseCmd = {
                    kind: "succeed_life" as const,
                    heir_id: rebirthSelected ? null : activeHeirId,
                    ...succeedExtras,
                  };
                  const cmd =
                    rebirthSelected && rebirthConfig !== undefined
                      ? attachRebirthOverrides(baseCmd, rebirthConfig)
                      : baseCmd;
                  void onRunAction(() => dispatchWindowCommand(cmd), true, true, false);
                } else if (act === "default_heir") {
                  void onRunAction(
                    () => dispatchWindowCommand({
                      kind: "succeed_life",
                      heir_id: null,
                      ...succeedExtras,
                    }),
                    true,
                    true,
                    false,
                  );
                } else if (act === "retire") {
                  const nav = resolveRetireNavigationFlags(playthroughMode);
                  void onRunAction(
                    () => dispatchWindowCommand({ kind: "end_playthrough", retire_peacefully: true }),
                    false,
                    nav.exitOnSuccess,
                    nav.openTitleOnSuccess,
                  );
                } else if (act === "end_playthrough") {
                  void onRunAction(() => dispatchWindowCommand({ kind: "end_playthrough", retire_peacefully: false }), false, true, true);
                } else if (act === "detach") {
                  void onRunAction(() => dispatchWindowCommand({ kind: "set_observer_mode", enabled: true, detach: true }), false, true, false);
                } else if (act === "sandbox") {
                  void onRunAction(() => dispatchWindowCommand({ kind: "finalize_sandbox_death" }), false, true, false);
                }
              }}
            >
              {armedAction === "succeed" && rebirthSelected
                ? uiText(lang, "Confirm: Begin Rebirth / Continue", "Xác nhận: Luân Hồi / Tiếp Tục", "确认：开启转世传承")
                : armedAction === "succeed" && activeHeirName !== null
                  ? uiText(lang, `Confirm: Pass Mantle to ${activeHeirName}`, `Xác nhận: Truyền vị cho ${activeHeirName}`, `确认：传位给 ${activeHeirName}`)
                  : armedAction === "default_heir"
                  ? uiText(lang, "Confirm: Pass Mantle to Default Heir", "Xác nhận: Kế vị mặc định", "确认：由默认继承人继位")
                  : armedAction === "retire"
                    ? uiText(lang, "Confirm: Retire Peacefully & End Life", "Xác nhận: Quy ẩn thanh nhàn", "确认：安然归隐并结束此世")
                    : armedAction === "end_playthrough"
                      ? uiText(lang, "Confirm: End Playthrough & New Life", "Xác nhận: Kết thúc & Kiếp mới", "确认：结束本局并重开新世")
                      : armedAction === "detach"
                        ? uiText(lang, "Confirm: Detach to Observer Mode", "Xác nhận: Chuyển sang Quan Sát", "确认：转为观察模式")
                        : uiText(lang, "Confirm: Finalize Sandbox Death", "Xác nhận: Kết thúc kiếp Sandbox", "确认：结算沙盒身陨")}
            </button>
            <button type="button" className="ttd-v1-footer-btn" disabled={busyCmd} onClick={() => onArm(null)}>
              {uiText(lang, "Cancel", "Hủy", "取消")}
            </button>
          </div>
        ) : (
          <>
            {/* Left Commit Group */}
            <div style={FILTER_ROW_STYLE}>
              <span style={{ display: "inline-flex" }} {...succeedTip}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={succeedDisabled}
                  data-testid="btn-succession-succeed"
                  onClick={() => onArm("succeed")}
                >
                  {rebirthSelected
                    ? uiText(lang, "Confirm Rebirth", "Xác Nhận Luân Hồi", "确认转世")
                    : activeHeirId !== null
                      ? activeHeirKarmaCost !== null
                        ? uiText(lang, `Pass Mantle (Karma ${activeHeirKarmaCost})`, `Truyền Vị (Nghiệp ${activeHeirKarmaCost})`, `传位（业力 ${activeHeirKarmaCost}）`)
                        : uiText(lang, "Pass Mantle to Heir", "Truyền Vị Cho Người Kế Thừa", "传位给继承人")
                      : uiText(lang, "Select an heir or rebirth option", "Chọn người kế vị hoặc luân hồi", "选择继承人或转世")}
                </button>
              </span>
              {heirCount > 0 && (
                <span style={{ display: "inline-flex" }} {...defaultHeirTip}>
                  <button
                    type="button"
                    className="ttd-v1-footer-btn"
                    disabled={defaultHeirDisabled}
                    data-testid="btn-succession-default-heir"
                    onClick={() => onArm("default_heir")}
                  >
                    {uiText(lang, "Default Heir (Eldest / Living)", "Kế Vị Mặc Định (Trưởng / Sống)", "默认继承（长嗣/在世）")}
                  </button>
                </span>
              )}
            </div>

            {/* Right Observer / End / Retire Group */}
            <div style={FILTER_ROW_STYLE}>
              {canDetachObserver && (
                <button
                  type="button"
                  className="ttd-v1-footer-btn"
                  disabled={actionDisabled}
                  data-testid="btn-succession-detach-observer"
                  onClick={() => {
                    if (onRequestKeepWatching !== undefined) {
                      onRequestKeepWatching();
                    } else {
                      onArm("detach");
                    }
                  }}
                >
                  <img src="/assets/icons/ui/badge_observer_eye.png" alt="" aria-hidden="true" width={15} height={15} decoding="sync" />
                  <span>{uiText(lang, "Keep Watching World (Detach to Observer)", "Tiếp Tục Quan Sát Thế Gian", "继续观世（观察模式）")}</span>
                </button>
              )}
              {!postDeath && (
                <span style={{ display: "inline-flex" }} {...retireTip}>
                  <button
                    type="button"
                    className="ttd-v1-footer-btn"
                    disabled={actionDisabled || !canRetirePeacefully}
                    data-testid="btn-succession-retire"
                    onClick={() => onArm("retire")}
                  >
                    {uiText(lang, "Retire Peacefully", "Quy Ẩn Thanh Nhàn", "安然归隐")}
                  </button>
                </span>
              )}
              {!postDeath && (
                <button
                  type="button"
                  className="ttd-v1-footer-btn"
                  data-testid="btn-succession-close-alive"
                  onClick={onLivingExit}
                >
                  {uiText(lang, "Close", "Đóng", "关闭")}
                </button>
              )}
              {sandboxActive && postDeath && (
                <button
                  type="button"
                  className="ttd-v1-footer-btn"
                  disabled={actionDisabled}
                  data-testid="btn-succession-finalize-sandbox"
                  onClick={() => onArm("sandbox")}
                >
                  {uiText(lang, "Finalize Sandbox Death", "Kết Thúc Sandbox", "结算沙盒身陨")}
                </button>
              )}
              {postDeath && (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={actionDisabled}
                  data-testid="btn-succession-end-playthrough"
                  onClick={() => onArm("end_playthrough")}
                >
                  {uiText(lang, "End this playthrough", "Kết Thúc Lượt Chơi Này", "结束本局")}
                </button>
              )}
            </div>
          </>
        )}
      </div>
    </div>
  );
}
