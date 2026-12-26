/**
 * Extracted post-death and living action bar for `succession/route.tsx`.
 *
 * Fixes RC508-P0-08 (always renders armed `end_playthrough { retire_peacefully: false }`
 * exit when `post_death`, plus explanation when `succeed_life` is unavailable),
 * RC508-P1-36 (explicit server-checked karma note when `karma_total`/`karma_cost` are absent),
 * and RC508-P3-20 (shows selected heir name on `btn-succession-confirm-succeed`).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import {
  FILTER_ROW_STYLE,
  dispatchWindowCommand,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";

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
  readonly armedAction: SuccessionArmedAction | null;
  readonly onArm: (action: SuccessionArmedAction | null) => void;
  readonly busyCmd: boolean;
  readonly actionDisabled: boolean;
  readonly lang: UiLang;
  readonly onLivingExit: () => void;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    pulseSamsara?: boolean,
    exitOnSuccess?: boolean,
    openTitleOnSuccess?: boolean,
  ) => Promise<void>;
}

import { doesModeBlockContinue } from "./succession_logic.js";
export { doesModeBlockContinue };

/** Armed action controls for Succession & post-death recovery exits. */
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
  armedAction,
  onArm,
  busyCmd,
  actionDisabled,
  lang,
  onLivingExit,
  onRunAction,
}: SuccessionActionBarProps) {
  const modeBlocksContinue = doesModeBlockContinue(playthroughMode);
  const isSandboxMode = playthroughMode === "sandbox" || sandboxActive;
  const defaultHeirInsufficientKarma =
    karmaTotal !== null && defaultHeirKarmaCost !== null && karmaTotal < defaultHeirKarmaCost;
  const showSucceedHint =
    postDeath &&
    (modeBlocksContinue || heirCount === 0 || insufficientKarma || karmaTotal === null);

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
      {showSucceedHint && (
        <div
          style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}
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
                  `Heir succession requires Continue mode (current: ${playthroughMode}). Choose End Playthrough / Begin New Life to return to Title.`,
                  `Truyền vị chỉ mở trong chế độ Tiếp Tục (hiện tại: ${playthroughMode}). Chọn Kết Thúc / Bắt Đầu Kiếp Mới để về màn hình chính.`,
                  `继承需要续玩模式（当前：${playthroughMode}）。可选择结束本局/重开新世返回标题。`,
                )
            : heirCount === 0
              ? uiText(
                  lang,
                  "No eligible heirs exist. End Playthrough to begin a new life or detach to Observer mode.",
                  "Không có người kế vị hợp lệ. Hãy kết thúc kiếp này để bắt đầu lại hoặc chuyển sang Quan Sát.",
                  "无可用继承人。请结束本局开启新世，或转为观察模式。",
                )
              : insufficientKarma
                ? uiText(
                    lang,
                    `Insufficient Karma (${karmaTotal} / ${activeHeirKarmaCost}) for this heir. Select another heir or End Playthrough.`,
                    `Không đủ nghiệp lực (${karmaTotal} / ${activeHeirKarmaCost}). Hãy chọn người khác hoặc kết thúc kiếp này.`,
                    `业力不足（${karmaTotal} / ${activeHeirKarmaCost}）。请选择其他继承人或结束本局。`,
                  )
                : uiText(
                    lang,
                    "Karma balance & heir cost are verified by the server when passing the mantle.",
                    "Nghiệp lực và chi phí truyền vị được máy chủ kiểm tra khi xác nhận.",
                    "业力余额与传承消耗将于传位时由服务器校验。",
                  )}
        </div>
      )}

      <div style={FILTER_ROW_STYLE}>
        {armedAction !== null ? (
          <>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={actionDisabled}
              data-testid={`btn-succession-confirm-${armedAction}`}
              onClick={() => {
                const act = armedAction;
                onArm(null);
                if (act === "succeed") {
                  void onRunAction(() => dispatchWindowCommand({ kind: "succeed_life", heir_id: activeHeirId }), true, true, false);
                } else if (act === "default_heir") {
                  void onRunAction(() => dispatchWindowCommand({ kind: "succeed_life", heir_id: null }), true, true, false);
                } else if (act === "retire") {
                  void onRunAction(() => dispatchWindowCommand({ kind: "end_playthrough", retire_peacefully: true }), false, true, true);
                } else if (act === "end_playthrough") {
                  void onRunAction(() => dispatchWindowCommand({ kind: "end_playthrough", retire_peacefully: false }), false, true, true);
                } else if (act === "detach") {
                  void onRunAction(() => dispatchWindowCommand({ kind: "set_observer_mode", enabled: true, detach: true }), false, true, false);
                } else if (act === "sandbox") {
                  void onRunAction(() => dispatchWindowCommand({ kind: "finalize_sandbox_death" }), false, true, false);
                }
              }}
            >
              {armedAction === "succeed" && activeHeirName !== null
                ? uiText(
                    lang,
                    `Confirm: Pass Mantle to ${activeHeirName}`,
                    `Xác nhận: Truyền vị cho ${activeHeirName}`,
                    `确认：传位给 ${activeHeirName}`,
                  )
                : armedAction === "default_heir"
                  ? uiText(
                      lang,
                      "Confirm: Pass Mantle to Default Heir",
                      "Xác nhận: Kế vị mặc định",
                      "确认：由默认继承人继位",
                    )
                  : armedAction === "retire"
                    ? uiText(
                        lang,
                        "Confirm: Retire Peacefully & End Life",
                        "Xác nhận: Quy ẩn thanh nhàn",
                        "确认：安然归隐并结束此世",
                      )
                    : armedAction === "end_playthrough"
                      ? uiText(
                          lang,
                          "Confirm: End Playthrough & New Life",
                          "Xác nhận: Kết thúc & Kiếp mới",
                          "确认：结束本局并重开新世",
                        )
                      : armedAction === "detach"
                        ? uiText(
                            lang,
                            "Confirm: Detach to Observer Mode",
                            "Xác nhận: Chuyển sang Quan Sát",
                            "确认：转为观察模式",
                          )
                        : uiText(
                            lang,
                            "Confirm: Finalize Sandbox Death",
                            "Xác nhận: Kết thúc kiếp Sandbox",
                            "确认：结算沙盒身陨",
                          )}
            </button>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={busyCmd} onClick={() => onArm(null)}>
              {uiText(lang, "Cancel", "Hủy", "取消")}
            </button>
          </>
        ) : (
          <>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={actionDisabled || !postDeath || activeHeirId === null || insufficientKarma || modeBlocksContinue}
              title={
                !postDeath
                  ? uiText(lang, "Succession activates only after the current life ends.", "Truyền thừa chỉ mở sau khi kết thúc kiếp hiện tại.", "须于此世终结后开启传承。")
                  : modeBlocksContinue
                    ? uiText(lang, "Current playthrough mode does not permit heir succession.", "Chế độ hiện tại không cho phép truyền vị.", "当前模式不支持继承传位。")
                    : insufficientKarma
                      ? uiText(lang, `Insufficient Karma (${karmaTotal} / ${activeHeirKarmaCost}).`, `Không đủ nghiệp lực (${karmaTotal} / ${activeHeirKarmaCost}).`, `业力不足 (${karmaTotal} / ${activeHeirKarmaCost})。`)
                      : undefined
              }
              data-testid="btn-succession-succeed"
              onClick={() => onArm("succeed")}
            >
              {activeHeirId !== null
                ? activeHeirKarmaCost !== null
                  ? uiText(lang, `Pass Mantle (Karma ${activeHeirKarmaCost})`, `Truyền Vị (Nghiệp ${activeHeirKarmaCost})`, `传位（业力 ${activeHeirKarmaCost}）`)
                  : uiText(lang, "Pass Mantle to Heir", "Truyền Vị Cho Người Kế Thừa", "传位给继承人")
                : uiText(lang, "No Eligible Heir", "Chưa Có Người Kế Vị", "暂无继承人")}
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={actionDisabled || !postDeath || heirCount === 0 || modeBlocksContinue || defaultHeirInsufficientKarma}
              title={
                !postDeath
                  ? uiText(lang, "Available only after death; selects eldest living heir.", "Chỉ mở sau khi mất; chọn người kế vị trưởng.", "仅身陨后可用；默认选择长嗣。")
                  : modeBlocksContinue
                    ? uiText(lang, "Current playthrough mode does not permit heir succession.", "Chế độ hiện tại không cho phép truyền vị.", "当前模式不支持继承传位。")
                    : heirCount === 0
                      ? uiText(lang, "No eligible heirs found for default succession.", "Không có truyền nhân hợp lệ để kế vị.", "暂无符合条件的默认继承人。")
                      : defaultHeirInsufficientKarma
                        ? uiText(lang, `Insufficient Karma (${karmaTotal} / ${defaultHeirKarmaCost}) for default heir.`, `Không đủ nghiệp lực (${karmaTotal} / ${defaultHeirKarmaCost}) cho người kế vị mặc định.`, `业力不足（${karmaTotal} / ${defaultHeirKarmaCost}），无法启用默认继承。`)
                        : uiText(lang, "Passes estate to eldest living heir.", "Truyền di sản cho người kế vị trưởng.", "将遗泽传给最长在世继承人。")
              }
              data-testid="btn-succession-default-heir"
              onClick={() => onArm("default_heir")}
            >
              {uiText(lang, "Default Heir (Eldest / Living)", "Kế Vị Mặc Định (Trưởng / Sống)", "默认继承（长嗣/在世）")}
            </button>
            {postDeath && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={actionDisabled}
                data-testid="btn-succession-end-playthrough"
                onClick={() => onArm("end_playthrough")}
              >
                {uiText(lang, "End Playthrough / Begin New Life", "Kết Thúc / Bắt Đầu Kiếp Mới", "结束本局 / 开启新世")}
              </button>
            )}
            {!postDeath && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={actionDisabled || !canRetirePeacefully}
                title={
                  !canRetirePeacefully
                    ? uiText(
                        lang,
                        "Peaceful retirement requires Deity Transformation (realm 4+) and level 110+.",
                        "Quy ẩn yêu cầu Hóa Thần (cảnh giới 4+) và cấp 110+.",
                        "归隐须达化神境（第4境以上）且等级达110级以上。",
                      )
                    : undefined
                }
                data-testid="btn-succession-retire"
                onClick={() => onArm("retire")}
              >
                {uiText(lang, "Retire Peacefully", "Quy Ẩn Thanh Nhàn", "安然归隐")}
              </button>
            )}
            {!postDeath && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                data-testid="btn-succession-close-alive"
                onClick={onLivingExit}
              >
                {uiText(lang, "Close", "Đóng", "关闭")}
              </button>
            )}
            {canDetachObserver && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={actionDisabled}
                data-testid="btn-succession-detach-observer"
                onClick={() => onArm("detach")}
              >
                {uiText(lang, "Detach to Observer", "Chuyển Sang Quan Sát", "转为观察模式")}
              </button>
            )}
            {sandboxActive && postDeath && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={actionDisabled}
                data-testid="btn-succession-finalize-sandbox"
                onClick={() => onArm("sandbox")}
              >
                {uiText(lang, "Finalize Sandbox Death", "Kết Thúc Sandbox", "结算沙盒身陨")}
              </button>
            )}
          </>
        )}
      </div>
    </div>
  );
}
