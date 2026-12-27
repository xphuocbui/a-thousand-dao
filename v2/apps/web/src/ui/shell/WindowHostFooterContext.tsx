/**
 * Shared portal slots, dynamic title store, Province WorksWing state, and
 * extracted host chrome bars for `ShellWindowHosts` and `<FullScreenParchmentShell>`
 * (`IC-W20-04`).
 *
 * Allows Stage S1 window routes (`vc-07..vc-13`) to mount pinned footers,
 * exterior pull-tabs, dynamic titles, and province drawer width toggles
 * without editing `ShellWindowHosts.tsx`.
 */

import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useSyncExternalStore,
  type CSSProperties,
  type ReactNode,
} from "react";
import { createPortal } from "react-dom";
import { uiText, type UiLang } from "../components/panel_styles.js";
import { buildInlineTooltip, useTooltipTrigger } from "../tooltip/use_tooltip_trigger.js";

const ActiveFullScreenKindContext = createContext<string | null>(null);

/** Publishes the currently mounted `FullScreenHost` kind (`fight`, `dao_do`, `abode`, etc.) to shell HUD children. */
export function ActiveFullScreenKindProvider({
  kind,
  children,
}: {
  readonly kind: string | null;
  readonly children: ReactNode;
}) {
  return (
    <ActiveFullScreenKindContext.Provider value={kind}>
      {children}
    </ActiveFullScreenKindContext.Provider>
  );
}

/** Reads the currently visible `FullScreenHost` window kind, or `null` when on the map / drawer surface. */
export function useActiveFullScreenKind(): string | null {
  return useContext(ActiveFullScreenKindContext);
}

interface WindowHostSlotsValue {
  readonly footerSlotEl: HTMLElement | null;
  readonly exteriorSlotEl: HTMLElement | null;
}

const WindowHostSlotsContext = createContext<WindowHostSlotsValue>({
  footerSlotEl: null,
  exteriorSlotEl: null,
});

const WindowHostKindContext = createContext<string | null>(null);

const dynamicTitles = new Map<string, string>();
const titleListeners = new Set<() => void>();

function emitTitleChange(): void {
  for (const listener of titleListeners) {
    listener();
  }
}

function subscribeTitles(listener: () => void): () => void {
  titleListeners.add(listener);
  return () => {
    titleListeners.delete(listener);
  };
}

/** Imperatively updates or clears a dynamic header title for a window or full-screen `kind`. */
export function setWindowDynamicTitle(kind: string, title: string | null): void {
  const trimmed = title !== null ? title.trim() : "";
  if (trimmed.length === 0) {
    if (dynamicTitles.delete(kind)) {
      emitTitleChange();
    }
    return;
  }
  if (dynamicTitles.get(kind) === trimmed) {
    return;
  }
  dynamicTitles.set(kind, trimmed);
  emitTitleChange();
}

/** Reads the current dynamic header title override for `kind`, if any. */
export function getWindowDynamicTitle(kind: string): string | null {
  return dynamicTitles.get(kind) ?? null;
}

/** Subscribes to the active dynamic title override for a given window `kind`. */
export function useWindowDynamicTitleForKind(kind: string | null): string | null {
  return useSyncExternalStore(
    subscribeTitles,
    () => (kind !== null ? dynamicTitles.get(kind) ?? null : null),
    () => null,
  );
}

/**
 * Sets the host header title while mounted and clears it on unmount.
 * Accepts either `useWindowDynamicTitle(title)` (uses active host kind from context)
 * or `useWindowDynamicTitle(kind, title)` (targets an explicit window kind).
 */
export function useWindowDynamicTitle(title: string | null): void;
export function useWindowDynamicTitle(kind: string, title: string | null): void;
export function useWindowDynamicTitle(
  first: string | null,
  second?: string | null,
): void {
  const activeKind = useContext(WindowHostKindContext);
  const explicitKind = second !== undefined;
  const targetKind = explicitKind ? first : activeKind;
  const resolvedTitle = explicitKind ? second : first;

  useEffect(() => {
    if (targetKind === null || targetKind.length === 0) {
      return undefined;
    }
    setWindowDynamicTitle(targetKind, resolvedTitle);
    return () => {
      setWindowDynamicTitle(targetKind, null);
    };
  }, [targetKind, resolvedTitle]);
}

let provinceWorksWingOpen = false;
const worksWingListeners = new Set<() => void>();

function emitWorksWingChange(): void {
  for (const listener of worksWingListeners) {
    listener();
  }
}

function subscribeWorksWing(listener: () => void): () => void {
  worksWingListeners.add(listener);
  return () => {
    worksWingListeners.delete(listener);
  };
}

/** Reads whether the `provinces` WorksWing expansion drawer is open (`462px <-> 832px`). */
export function getProvinceWorksWingOpen(): boolean {
  return provinceWorksWingOpen;
}

/** Imperatively sets the `provinces` WorksWing open state. */
export function setProvinceWorksWingOpen(next: boolean): void {
  if (provinceWorksWingOpen === next) {
    return;
  }
  provinceWorksWingOpen = next;
  emitWorksWingChange();
}

export interface ProvinceWorksWingState {
  readonly open: boolean;
  readonly setOpen: (next: boolean) => void;
  readonly toggle: () => void;
}

/** Subscribes to and toggles the shared `provinces` drawer WorksWing (`462px <-> 832px`). */
export function useProvinceWorksWing(): ProvinceWorksWingState {
  const open = useSyncExternalStore(
    subscribeWorksWing,
    getProvinceWorksWingOpen,
    () => false,
  );
  const setOpen = useCallback((next: boolean) => {
    setProvinceWorksWingOpen(next);
  }, []);
  const toggle = useCallback(() => {
    setProvinceWorksWingOpen(!provinceWorksWingOpen);
  }, []);
  return { open, setOpen, toggle };
}

export interface WindowHostFooterSlotProviderProps {
  readonly footerSlotEl: HTMLElement | null;
  readonly exteriorSlotEl?: HTMLElement | null;
  readonly kind?: string | null;
  readonly children: ReactNode;
}

/** Provides portal target elements and active window `kind` to hosted routes. */
export function WindowHostFooterSlotProvider({
  footerSlotEl,
  exteriorSlotEl = null,
  kind = null,
  children,
}: WindowHostFooterSlotProviderProps) {
  const parentKind = useContext(WindowHostKindContext);
  const effectiveKind = kind ?? parentKind;
  return (
    <WindowHostKindContext.Provider value={effectiveKind}>
      <WindowHostSlotsContext.Provider value={{ footerSlotEl, exteriorSlotEl }}>
        {children}
      </WindowHostSlotsContext.Provider>
    </WindowHostKindContext.Provider>
  );
}

/** Portals pinned footer controls into `#ttd-window-footer-slot` inside `WindowHost` or `<FullScreenParchmentShell>`. */
export function WindowHostFooter({ children }: { readonly children: ReactNode }) {
  const { footerSlotEl } = useContext(WindowHostSlotsContext);
  if (footerSlotEl === null) {
    return null;
  }
  return createPortal(children, footerSlotEl);
}

/** Portals unclipped exterior controls (e.g. `provinces` `WorksWingToggle`) into `#ttd-window-exterior-slot`. */
export function WindowHostExterior({ children }: { readonly children: ReactNode }) {
  const { exteriorSlotEl } = useContext(WindowHostSlotsContext);
  if (exteriorSlotEl === null) {
    return null;
  }
  return createPortal(children, exteriorSlotEl);
}

const ICON_SOCKET_STYLE: CSSProperties = {
  width: 28,
  height: 28,
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  borderRadius: 2,
  backgroundColor: "var(--ttd-lacquer-deep)",
  border: "1px solid var(--ttd-brass-bright)",
  flexShrink: 0,
};

export interface WindowDrawerHeaderBarProps {
  readonly activeLocale: UiLang;
  readonly title: string;
  readonly iconUrl: string;
  readonly canBack: boolean;
  readonly canForward: boolean;
  readonly onBack: () => void;
  readonly onForward: () => void;
  readonly onClose: () => void;
}

/** Carved Song-Ming header ribbon with 30x30 `<`, `>`, `×` controls and brass icon socket. */
export function WindowDrawerHeaderBar({
  activeLocale,
  title,
  iconUrl,
  canBack,
  canForward,
  onBack,
  onForward,
  onClose,
}: WindowDrawerHeaderBarProps) {
  const backLabel = uiText(activeLocale, "Back", "Quay lại", "后退");
  const forwardLabel = uiText(activeLocale, "Forward", "Tiến tới", "前进");
  const closeLabel = uiText(activeLocale, "Close", "Đóng", "关闭");
  const backTipProps = useTooltipTrigger<HTMLSpanElement>({
    entityKey: "ui:window:back",
    inlineFallback: buildInlineTooltip(
      "ui:window:back",
      backLabel,
      uiText(activeLocale, "Previous window (Alt+Left)", "Cửa sổ trước (Alt+Left)", "上一个窗口 (Alt+Left)"),
    ),
    disabled: !canBack,
    placement: "bottom-left",
  });
  const forwardTipProps = useTooltipTrigger<HTMLSpanElement>({
    entityKey: "ui:window:forward",
    inlineFallback: buildInlineTooltip(
      "ui:window:forward",
      forwardLabel,
      uiText(activeLocale, "Next window (Alt+Right)", "Cửa sổ tiếp theo (Alt+Right)", "下一个窗口 (Alt+Right)"),
    ),
    disabled: !canForward,
    placement: "bottom-left",
  });
  const closeTipProps = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:window:close",
    inlineFallback: buildInlineTooltip(
      "ui:window:close",
      closeLabel,
      uiText(activeLocale, "Close window (Esc)", "Đóng cửa sổ (Esc)", "关闭窗口 (Esc)"),
    ),
    placement: "bottom-left",
  });

  return (
    <div className="ttd-window-header ttd-kit-header-ribbon">
      <span style={{ display: "inline-flex" }} {...backTipProps}>
        <button
          type="button"
          className="ttd-chrome-btn"
          disabled={!canBack}
          onClick={onBack}
          data-testid="btn-window-back"
          aria-label={backLabel}
        >
          &lt;
        </button>
      </span>
      <span style={{ display: "inline-flex" }} {...forwardTipProps}>
        <button
          type="button"
          className="ttd-chrome-btn"
          disabled={!canForward}
          onClick={onForward}
          data-testid="btn-window-forward"
          aria-label={forwardLabel}
        >
          &gt;
        </button>
      </span>
      <span aria-hidden="true" style={ICON_SOCKET_STYLE}>
        <img src={iconUrl} alt="" width={22} height={22} style={{ objectFit: "contain" }} />
      </span>
      <strong
        className="ttd-heading-on-wood"
        style={{
          flex: 1,
          fontFamily: "var(--ttd-font-heading)",
          color: "var(--ttd-gold-text)",
          fontSize: "var(--ttd-text-heading)",
          fontWeight: 600,
          letterSpacing: "0.02em",
          overflow: "hidden",
          textOverflow: "ellipsis",
          whiteSpace: "nowrap",
        }}
        data-testid="window-host-title"
      >
        {title}
      </strong>
      <button
        type="button"
        className="ttd-chrome-btn"
        onClick={onClose}
        data-testid="btn-window-close"
        aria-label={closeLabel}
        {...closeTipProps}
      >
        ×
      </button>
    </div>
  );
}

export interface FullScreenTopBarProps {
  readonly activeLocale: UiLang;
  readonly title: string;
  readonly iconUrl: string;
  readonly showBack: boolean;
  readonly showWiki: boolean;
  readonly onBack: () => void;
  readonly onOpenWiki: () => void;
}

/** Single v1 lacquer-header (`--ttd-lacquer-header`) FullScreenTopBar for the 6 parchment full screens (`IC-W20-03`). */
export function FullScreenTopBar({
  activeLocale,
  title,
  iconUrl,
  showBack,
  showWiki,
  onBack,
  onOpenWiki,
}: FullScreenTopBarProps) {
  return (
    <div
      className="ttd-window-header"
      style={{
        display: "grid",
        gridTemplateColumns: "1fr auto 1fr",
        alignItems: "center",
        padding: "6px 14px",
        gap: 10,
        backgroundColor: "var(--ttd-lacquer-header)",
      }}
    >
      <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
        {showBack && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            onClick={onBack}
            data-testid="btn-fullscreen-back"
          >
            ← {uiText(activeLocale, "Back to map", "Quay lại bản đồ", "返回地图")}
          </button>
        )}
      </div>
      <div style={{ display: "flex", alignItems: "center", justifyContent: "center", gap: 8, minWidth: 0 }}>
        <span aria-hidden="true" style={ICON_SOCKET_STYLE}>
          <img src={iconUrl} alt="" width={22} height={22} style={{ objectFit: "contain" }} />
        </span>
        <strong
          className="ttd-heading-on-wood"
          style={{
            fontFamily: "var(--ttd-font-heading)",
            color: "var(--ttd-gold-text)",
            fontSize: "var(--ttd-text-heading)",
            fontWeight: 600,
            whiteSpace: "nowrap",
          }}
          data-testid="fullscreen-host-title"
        >
          {title}
        </strong>
      </div>
      <div style={{ display: "flex", alignItems: "center", justifyContent: "flex-end" }}>
        {showWiki && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            onClick={onOpenWiki}
            data-testid="btn-fullscreen-wiki"
          >
            {uiText(activeLocale, "Wiki (F1)", "Bách khoa (F1)", "百科 (F1)")}
          </button>
        )}
      </div>
    </div>
  );
}

/** Unsaved-changes confirmation ribbon rendered inside `FullScreenHost`. */
export function FullScreenLeaveConfirmBar({
  activeLocale,
  onStay,
  onLeave,
}: {
  readonly activeLocale: UiLang;
  readonly onStay: () => void;
  readonly onLeave: () => void;
}) {
  return (
    <div
      role="alertdialog"
      data-testid="fullscreen-leave-confirm"
      style={{
        display: "flex",
        alignItems: "center",
        gap: 8,
        padding: "6px 12px",
        backgroundColor: "var(--ttd-crimson-lacquer)",
        borderBottom: "1px solid var(--ttd-brass-bright)",
        color: "var(--ttd-gold-text)",
        fontSize: "var(--ttd-text-compact)",
      }}
    >
      <span>
        {uiText(
          activeLocale,
          "Discard unsaved changes and leave?",
          "Bỏ thay đổi chưa lưu và rời đi?",
          "放弃未保存的更改并离开？",
        )}
      </span>
      <button type="button" className="ttd-btn ttd-btn-compact" onClick={onStay} data-testid="btn-fullscreen-stay">
        {uiText(activeLocale, "Stay", "Ở lại", "留在此处")}
      </button>
      <button
        type="button"
        className="ttd-btn ttd-btn-compact ttd-btn-commit"
        onClick={onLeave}
        data-testid="btn-fullscreen-leave"
      >
        {uiText(activeLocale, "Leave", "Rời đi", "离开")}
      </button>
    </div>
  );
}
