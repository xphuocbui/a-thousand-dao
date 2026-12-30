/**
 * Main page vertical plaque button stack for `GameMenuOverlay.tsx` (`V20` M-GM-01..04).
 * Matches v1 `27_menu.png`: vertical dark wood plaques with 16x16 painted icons,
 * right-aligned antique-brass hotkey hints, and recessed `New Game` inset.
 * Named exports only so `overlay_registry.ts` skips this helper file.
 */

import type { CSSProperties } from "react";
import { uiText, type UiLang } from "../components/index.js";
import { buildInlineTooltip, useTooltipTrigger } from "../tooltip/use_tooltip_trigger.js";

export interface GameMenuMainPageProps {
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly hasWorld: boolean;
  readonly hasEmbodiedPlayer: boolean;
  readonly canMutateWorld: boolean;
  /** Server-side peaceful-retirement gate (`succession_detail.can_retire_peacefully`); defaults to open. */
  readonly canRetire?: boolean;
  /** The gate is still being read: keep the button closed but do not claim a reason yet. */
  readonly retireGatePending?: boolean;
  readonly obsActive: boolean;
  readonly confirmRetire: boolean;
  readonly confirmDetach: boolean;
  readonly confirmQuit?: boolean;
  readonly hasDesktopQuit: boolean;
  readonly detachTestId: string;
  readonly onResume: () => void;
  readonly onOpenSave: () => void;
  readonly onOpenLoad: () => void;
  readonly onToggleObserver: () => void;
  readonly onDetachObserver: () => void;
  readonly onCancelDetach: () => void;
  readonly onOpenSettings: () => void;
  readonly onOpenWiki: () => void;
  readonly onOpenHelp: () => void;
  readonly onRetire: () => void;
  readonly onCancelRetire: () => void;
  readonly onNewGame: () => void;
  readonly onQuitDesktop: (saveFirst?: boolean) => void;
  readonly onCancelQuit?: () => void;
}

const MENU_BTN_STYLE: CSSProperties = {
  width: "100%",
  flex: "none",
  minHeight: 38,
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 10,
  padding: "4px 12px",
  textAlign: "left",
  fontWeight: 600,
  fontSize: "var(--ttd-text-small)",
};

const LABEL_GROUP_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 9,
  minWidth: 0,
};

const HOTKEY_HINT_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-compact)",
  color: "var(--ttd-brass-bright)",
  fontWeight: 600,
  flexShrink: 0,
};

const NEW_GAME_BOX_STYLE: CSSProperties = {
  padding: 6,
  borderRadius: 2,
  border: "1px solid var(--ttd-parchment-border)",
  backgroundColor: "var(--ttd-parchment-base)",
  display: "flex",
  flexDirection: "column",
  gap: 6,
};

/** Result of executing the guarded Desktop Save & Quit flow (`T-134` / `RC24-015`). */
export interface SaveAndQuitFlowResult {
  readonly saved: boolean;
  readonly quitCalled: boolean;
}

/** Localized error banner message when Desktop Save & Quit aborts on save failure (`T-134`). */
export function formatSaveAndQuitAbortedMessage(
  lang: UiLang,
  slotId: string,
  detail?: string | null,
): string {
  const clean = typeof detail === "string" ? detail.trim() : "";
  const enSuffix = clean.length > 0 ? ` (${clean})` : "";
  const zhSuffix = clean.length > 0 ? `（${clean}）` : "";
  return uiText(
    lang,
    `Save & Quit aborted — failed to save ${slotId}${enSuffix}. Your session remains open.`,
    `Đã hủy Lưu & Thoát — không thể lưu ${slotId}${enSuffix}. Phiên chơi vẫn được giữ nguyên.`,
    `已取消保存并退出——无法保存 ${slotId}${zhSuffix}。当前会话保持开启。`,
  );
}

/**
 * Executes Desktop Save & Quit safely: NEVER calls `quitDesktop()` in `.finally()`; if the
 * dedicated exit save fails or throws, keeps the app open and invokes `onSaveFailed()`.
 */
export async function executeSaveAndQuitFlow(opts: {
  readonly saveExitSlot: () => Promise<boolean>;
  readonly quitDesktop: () => void;
  readonly onSaveFailed: () => void;
}): Promise<SaveAndQuitFlowResult> {
  let saved: boolean;
  try {
    saved = await opts.saveExitSlot();
  } catch {
    saved = false;
  }
  if (!saved) {
    opts.onSaveFailed();
    return { saved: false, quitCalled: false };
  }
  opts.quitDesktop();
  return { saved: true, quitCalled: true };
}

/** Vertical plaque action stack matching v1 `game_menu.gd` main page. */
export function GameMenuMainPage({
  lang,
  busy,
  hasWorld,
  hasEmbodiedPlayer,
  canMutateWorld,
  canRetire = true,
  retireGatePending = false,
  obsActive,
  confirmRetire,
  confirmDetach,
  confirmQuit = false,
  hasDesktopQuit,
  detachTestId,
  onResume,
  onOpenSave,
  onOpenLoad,
  onToggleObserver,
  onDetachObserver,
  onCancelDetach,
  onOpenSettings,
  onOpenWiki,
  onOpenHelp,
  onRetire,
  onCancelRetire,
  onNewGame,
  onQuitDesktop,
  onCancelQuit,
}: GameMenuMainPageProps) {
  const detachTipProps = useTooltipTrigger<HTMLSpanElement>({
    entityKey: "ui:game_menu:detach_observer",
    inlineFallback: buildInlineTooltip(
      "ui:game_menu:detach_observer",
      uiText(lang, "Ascend to Observer View", "Thăng Hoa sang Quan Sát", "升格观想视角"),
      uiText(
        lang,
        "Detach from mortal body to advance seasons as pure observer.",
        "Tách khỏi thân phàm để qua mùa ở chế độ Quan Sát.",
        "脱离肉身以纯观想视角推进季节。",
      ),
    ),
    placement: "bottom-left",
  });
  const retireTipProps = useTooltipTrigger<HTMLSpanElement>({
    entityKey: "ui:game_menu:retire",
    inlineFallback: buildInlineTooltip(
      "ui:game_menu:retire",
      uiText(lang, "Retire Peacefully", "Ẩn Cư", "退隐归山"),
      uiText(
        lang,
        "Close this life in peace. Requires the pinnacle of Deity Transformation, the last rung of cultivation.",
        "Khép lại kiếp này trong an yên. Cần đạt Hóa Thần Đại Viên Mãn, bậc cuối của con đường tu luyện.",
        "安然了结此生。需达到化神大圆满，即修行之路的终点。",
      ),
    ),
    placement: "bottom-left",
  });

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6, position: "relative", zIndex: 1 }}>
      <button
        type="button"
        className="ttd-btn"
        style={MENU_BTN_STYLE}
        disabled={busy}
        data-testid="btn-game-menu-resume"
        onClick={onResume}
      >
        <span style={LABEL_GROUP_STYLE}>
          <img src="/assets/icons/symbols/sym_check_ok.png" alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
          <span>{uiText(lang, "Resume", "Tiếp tục", "继续")}</span>
        </span>
        <span style={HOTKEY_HINT_STYLE}>Esc</span>
      </button>

      <button
        type="button"
        className="ttd-btn"
        style={MENU_BTN_STYLE}
        disabled={busy}
        data-testid="game-menu-tab-saves"
        onClick={onOpenSave}
      >
        <span style={LABEL_GROUP_STYLE}>
          <img src="/assets/icons/symbols/sym_scroll.png" alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
          <span>{uiText(lang, "Save game", "Lưu trò chơi", "保存游戏")}</span>
        </span>
        <span style={HOTKEY_HINT_STYLE}>Ctrl+S</span>
      </button>

      <button
        type="button"
        className="ttd-btn"
        style={MENU_BTN_STYLE}
        disabled={busy}
        data-testid="btn-game-menu-load"
        onClick={onOpenLoad}
      >
        <span style={LABEL_GROUP_STYLE}>
          <img src="/assets/icons/ui/win_codex.png" alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
          <span>{uiText(lang, "Load game", "Tải trò chơi", "读取存档")}</span>
        </span>
        <span style={HOTKEY_HINT_STYLE}>Ctrl+L</span>
      </button>

      <div style={{ display: "flex", alignItems: "stretch", gap: 6 }}>
        {hasEmbodiedPlayer ? (
          <>
            <span style={{ display: "flex", flex: 1, minWidth: 0 }} {...detachTipProps}>
              <button
                type="button"
                className={`ttd-btn ${confirmDetach ? "ttd-btn-commit" : ""}`}
                style={{ ...MENU_BTN_STYLE, flex: 1, width: "100%" }}
                disabled={!canMutateWorld}
                data-testid={detachTestId}
                onClick={onDetachObserver}
              >
                <span style={LABEL_GROUP_STYLE}>
                  <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
                  <span>
                    {confirmDetach
                      ? uiText(lang, "Confirm Ascend to Observer?", "Xác nhận sang Quan Sát?", "确认脱离进入观想？")
                      : uiText(lang, "Ascend to Observer View", "Thăng Hoa sang Quan Sát", "升格观想视角")}
                  </span>
                </span>
              </button>
            </span>
            {confirmDetach && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                style={{ minHeight: 38 }}
                disabled={busy}
                onClick={onCancelDetach}
              >
                {uiText(lang, "Cancel", "Hủy", "取消")}
              </button>
            )}
            <button
              type="button"
              className={`ttd-btn ttd-btn-compact ${obsActive ? "ttd-btn-active" : ""}`}
              style={{ minHeight: 38, padding: "4px 10px", fontSize: "var(--ttd-text-xs)" }}
              disabled={busy || !hasWorld}
              data-testid="btn-game-menu-observer-peek"
              onClick={onToggleObserver}
            >
              {obsActive
                ? uiText(lang, "Read-only Observer: ON", "Quan sát (chỉ đọc): BẬT", "只读观想：开")
                : uiText(lang, "Read-only Observer: OFF", "Quan sát (chỉ đọc): TẮT", "只读观想：关")}
            </button>
          </>
        ) : (
          <button
            type="button"
            className={`ttd-btn ${obsActive ? "ttd-btn-active" : ""}`}
            style={MENU_BTN_STYLE}
            disabled={busy || !hasWorld}
            data-testid="btn-game-menu-observer-peek"
            onClick={onToggleObserver}
          >
            <span style={LABEL_GROUP_STYLE}>
              <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
              <span>
                {obsActive
                  ? uiText(lang, "Observer: ON", "Quan sát: BẬT", "观想：开")
                  : uiText(lang, "Observer: OFF", "Quan sát: TẮT", "观想：关")}
              </span>
            </span>
          </button>
        )}
      </div>

      <button
        type="button"
        className="ttd-btn"
        style={MENU_BTN_STYLE}
        disabled={busy}
        data-testid="btn-game-menu-settings"
        onClick={onOpenSettings}
      >
        <span style={LABEL_GROUP_STYLE}>
          <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
          <span>{uiText(lang, "Settings", "Cài đặt", "设置")}</span>
        </span>
      </button>

      <div style={{ display: "flex", alignItems: "stretch", gap: 6 }}>
        <button
          type="button"
          className="ttd-btn"
          style={{ ...MENU_BTN_STYLE, flex: 1, width: "auto" }}
          disabled={busy}
          data-testid="btn-game-menu-wiki"
          onClick={onOpenWiki}
        >
          <span style={LABEL_GROUP_STYLE}>
            <img src="/assets/icons/ui/win_wiki.png" alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
            <span>{uiText(lang, "Wiki", "Bách khoa", "百科")}</span>
          </span>
          <span style={HOTKEY_HINT_STYLE}>F1</span>
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={{ minHeight: 38, padding: "4px 10px", fontSize: "var(--ttd-text-xs)" }}
          disabled={busy}
          data-testid="game-menu-tab-help"
          onClick={onOpenHelp}
        >
          {uiText(lang, "Hotkeys", "Phím tắt", "快捷键")}
        </button>
      </div>

      {hasWorld && hasEmbodiedPlayer && (
        <div style={{ display: "flex", alignItems: "stretch", gap: 6 }}>
          <span style={{ display: "flex", flex: 1, minWidth: 0 }} {...retireTipProps}>
            <button
              type="button"
              className={`ttd-btn ${confirmRetire ? "ttd-btn-commit" : ""}`}
              style={{ ...MENU_BTN_STYLE, flex: 1, width: "100%" }}
              disabled={!canMutateWorld || !canRetire}
              data-testid="btn-game-menu-retire"
              onClick={onRetire}
            >
              <span style={LABEL_GROUP_STYLE}>
                <img src="/assets/icons/ui/badge_memorial_tablet.png" alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
                <span>
                  {confirmRetire
                    ? uiText(lang, "Confirm Retire? This life ends here.", "Xác nhận ẩn cư? Kiếp này khép lại tại đây.", "确认退隐？此生将就此落幕。")
                    : uiText(lang, "Retire Peacefully", "Ẩn Cư", "退隐归山")}
                </span>
              </span>
              {!canRetire && !retireGatePending && (
                <span style={{ ...HOTKEY_HINT_STYLE, color: "var(--ttd-ink-muted)", fontSize: "var(--ttd-text-xs)" }} data-testid="game-menu-retire-gate">
                  {uiText(lang, "Requires Deity Transformation pinnacle", "Cần Hóa Thần Đại Viên Mãn", "需化神大圆满")}
                </span>
              )}
            </button>
          </span>
          {confirmRetire && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              style={{ minHeight: 38 }}
              disabled={busy}
              onClick={onCancelRetire}
            >
              {uiText(lang, "Cancel", "Hủy", "取消")}
            </button>
          )}
        </div>
      )}

      {hasDesktopQuit && (
        confirmQuit ? (
          <div style={{ display: "flex", alignItems: "stretch", gap: 6 }} data-testid="game-menu-quit-confirm">
            <button
              type="button"
              className="ttd-btn ttd-btn-commit"
              style={{ ...MENU_BTN_STYLE, flex: 1, width: "auto" }}
              disabled={busy || !canMutateWorld}
              data-testid="btn-game-menu-save-and-quit"
              onClick={() => onQuitDesktop(true)}
            >
              <span>{uiText(lang, "Save & Quit", "Lưu & Thoát", "保存并退出")}</span>
            </button>
            <button
              type="button"
              className="ttd-btn"
              style={{ ...MENU_BTN_STYLE, flex: 1, width: "auto" }}
              disabled={busy}
              data-testid="btn-game-menu-quit-nosave"
              onClick={() => onQuitDesktop(false)}
            >
              <span>{uiText(lang, "Quit without saving", "Thoát không lưu", "不保存退出")}</span>
            </button>
            {onCancelQuit !== undefined && (
              <button type="button" className="ttd-btn ttd-btn-compact" style={{ minHeight: 38 }} disabled={busy} data-testid="btn-game-menu-quit-cancel" onClick={onCancelQuit}>
                {uiText(lang, "Cancel", "Hủy", "取消")}
              </button>
            )}
          </div>
        ) : (
          <button
            type="button"
            className="ttd-btn"
            style={MENU_BTN_STYLE}
            disabled={busy}
            data-testid="btn-game-menu-quit"
            onClick={() => onQuitDesktop()}
          >
            <span style={LABEL_GROUP_STYLE}>
              <img src="/assets/icons/symbols/sym_cross_no.png" alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
              <span>{uiText(lang, "Quit to desktop", "Thoát ra màn hình nền", "退出到桌面")}</span>
            </span>
          </button>
        )
      )}

      <div style={NEW_GAME_BOX_STYLE}>
        <button
          type="button"
          className="ttd-btn"
          style={MENU_BTN_STYLE}
          disabled={busy}
          data-testid="btn-game-menu-return-title"
          onClick={onNewGame}
        >
          <span style={LABEL_GROUP_STYLE}>
            <img src="/assets/icons/symbols/sym_breakthrough.png" alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
            <span>{uiText(lang, "New Game", "Cuộc Đời Mới", "新游戏")}</span>
          </span>
        </button>
      </div>
    </div>
  );
}
