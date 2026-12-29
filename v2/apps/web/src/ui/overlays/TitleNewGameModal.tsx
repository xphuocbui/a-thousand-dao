/**
 * Auto-registered `title_new_game` modal overlay (`zLayer: "modal"`).
 *
 * 1:1 Song-Ming v1 Title & New Game screen (`V20` M-TG-01..05) wrapped in `<RosewoodModalFrame>`:
 * - `view === "title"` (`544px`): `places/5.webp` 150px hero banner + `TitleLandingPage`.
 * - `view === "new_game"` (`590px`): vertical carved dark-wood plaques (`29_menu_new_game.png`),
 *   cinnabar selected `Heavenly Tribulation` & `Origin` (default `"tong_mon"`), single authoritative
 *   plaque controls (zero native checkboxes or duplicate switches), mortal-play gating on Sandbox /
 *   Roots / Storyteller Presets, inline One-Life disclosure, and live-seed `Copy Seed` footer.
 * - `view === "codex"` (`860px`): the Codex panel inside this modal, so Back / Esc returns to the title.
 *
 * With no active world an opaque curtain covers the empty map and HUD behind the modal (`T-105`).
 */

import { useEffect, useRef, useState } from "react";
import { useTransientFlag } from "../components/use_transient_flag.js";
import type { Command, TitleStateView, WireReply } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { isDevOrE2eBoot } from "../hud/TopHudBar.js";
import { useSimSession } from "../hud/use_world_session.js";
import { isImeComposingEvent, isTextInputActive } from "../input/index.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import { useLoadedRouteComponent } from "../shell/shell_host_helpers.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { RosewoodModalFrame } from "../components/RosewoodModalFrame.js";
import { partialSettingsPatch } from "../settings/settings_helpers.js";
import {
  DEFAULT_FIGHTER_PRESET, FighterPresetPicker, autoMatchFighterPreset, portraitKeyForPreset, type FighterPresetId,
} from "./FighterPresetPicker.js";
import { sortSaveSlotsNewestFirst, type SaveSlotCardMeta } from "./GameMenuSaveList.js";
import { MEMORY_SLOT_STORE, getDesktopQuitFn, isDesktopIpcAvailable, listPersistedSlots, readOpfsSlot } from "./game_menu_storage.js";
import { useModalFocusTrap } from "./modal_focus.js";
import { STORYTELLER_PRESETS, normalizeStorytellerPresetId } from "./storyteller_presets.js";
import {
  TITLE_SECTION_LABEL_STYLE, TitleLandingPage, TitleOriginCards, TitlePresetCards,
  formatTitleFooterSeedLabel, titlePlaqueStyle,
} from "./TitleLandingPage.js";
import { CustomBirthBuilder, createDefaultCustomBirth, type CustomBirthSpec } from "./CustomBirthBuilder.js";
import {
  ERROR_NOTICE_STYLE, InlineSymbol, NOTICE_STYLE, SUBTLE_LABEL_STYLE, WATERMARK_BAGUA_URL,
  closeActiveWindowPanel, dispatchWindowCommand, formatSeason, formatUserCommandError,
  uiText, useDocumentColorblind, useWindowLocale, useWindowQuery, type WindowCommandResult,
} from "../components/index.js";
import { QueryErrorNotice } from "../components/QueryErrorNotice.js";
import { isWindowTooltipOpen } from "../components/WindowTooltipPortal.js";

export const overlay: OverlayMeta = {
  id: "title_new_game",
  zLayer: "modal",
};

type TitleViewMode = "title" | "new_game" | "codex";

type NewGameCommandWire = Extract<Command, { kind: "new_game" }>;

function parseInitialView(payload: unknown): TitleViewMode | null {
  if (typeof payload !== "object" || payload === null) return null;
  const v = (payload as { readonly view?: unknown }).view;
  return v === "title" || v === "new_game" ? v : null;
}

function TitleNewGameModal({ payload, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const dialogRef = useRef<HTMLDivElement | null>(null);
  useModalFocusTrap(dialogRef);
  const { client, postCommand, openOverlay, activeOverlays, retryBoot } = useSimSession();
  const nameRef = useRef<HTMLInputElement | null>(null);
  const seedRef = useRef<HTMLInputElement | null>(null);
  const explicitView = parseInitialView(payload);
  const [viewOverride, setViewOverride] = useState<TitleViewMode | null>(explicitView);
  const [originId, setOriginId] = useState<string>("");
  const [rootId, setRootId] = useState<string>("");
  const [presetId, setPresetId] = useState<string>("");
  const [playthroughMode, setPlaythroughMode] = useState<"one_life" | "continue">("continue");
  const [birthMode, setBirthMode] = useState<"thien_dinh" | "tu_dinh">("thien_dinh");
  const [customBirth, setCustomBirth] = useState<CustomBirthSpec>(createDefaultCustomBirth);
  const [tribulationEnabled, setTribulationEnabled] = useState(true);
  const [gender, setGender] = useState<"male" | "female">("male");
  const [fighterPreset, setFighterPreset] = useState<FighterPresetId>(DEFAULT_FIGHTER_PRESET);
  const [presetManual, setPresetManual] = useState(false);
  const [observerStart, setObserverStart] = useState(false);
  const [seedDraft, setSeedDraft] = useState<string>("");
  const [confirmNewGame, setConfirmNewGame] = useState(false);
  const [copiedSeed, flashCopiedSeed] = useTransientFlag(1600);
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);
  const quitDesktop = getDesktopQuitFn();

  const query = useWindowQuery<TitleStateView & { readonly kind: "title_state" }>(
    "title_state",
    { kind: "title_state" },
  );

  const data = query.data;
  const view: TitleViewMode =
    viewOverride ?? (data !== null && !data.has_active_world ? "title" : "new_game");

  const preferredOrigin =
    data?.origins.find((o) => o.origin_id === "tong_mon" && o.unlocked)?.origin_id ??
    data?.origins.find((o) => o.unlocked)?.origin_id ??
    "";
  const activeOrigin = originId.length > 0 ? originId : preferredOrigin;
  const activeRoot = rootId.length > 0 ? rootId : (data?.roots[0]?.root_id ?? "");
  const presetOptions = STORYTELLER_PRESETS.map((spec) => {
    const matched = data?.storyteller_presets.find(
      (st) => normalizeStorytellerPresetId(st.preset_id) === spec.preset_id,
    );
    const localizedName = uiText(lang, spec.en, spec.vi, spec.zh);
    const localizedSummary = uiText(lang, spec.summaryEn, spec.summaryVi, spec.summaryZh);
    return {
      preset_id: spec.preset_id,
      name: lang !== "en" ? localizedName : (matched?.name ?? localizedName),
      summary: lang !== "en" ? localizedSummary : (matched?.summary ?? localizedSummary),
    };
  });
  const hostDefaultPreset = normalizeStorytellerPresetId(data?.storyteller_preset) ?? "";
  const activePreset = presetId || hostDefaultPreset || (presetOptions[0]?.preset_id ?? "standard");
  const hasWorld = Boolean(data?.has_active_world);
  const auto = payload as { readonly auto?: boolean; readonly notice?: string | null; readonly retryable?: boolean } | null;
  // Dev and e2e boots work on the empty shell itself, so the title must never lock them in.
  const devOrE2e = isDevOrE2eBoot();
  const showCurtain = !devOrE2e && (data !== null ? !hasWorld : auto?.auto === true);
  const bootNotice = typeof auto?.notice === "string" && auto.notice.length > 0 ? auto.notice : null;
  // Nothing below can load without a host; the boot notice already says so.
  const hostDown = bootNotice !== null && client === null;
  const canDismissBackdrop = (hasWorld || devOrE2e) && !busy;
  const cbMode = useDocumentColorblind();
  const displaySeed = data?.current_seed ?? "7";
  const activeSeed = seedDraft.trim().length > 0 ? seedDraft.trim() : displaySeed;
  const activeFighterPreset: FighterPresetId = presetManual
    ? fighterPreset
    : autoMatchFighterPreset(activeOrigin, gender);

  useEffect(() => {
    if (view === "new_game") setPresetManual(false);
  }, [view]);

  useEffect(() => {
    if (view !== "new_game" || data === null) return;
    nameRef.current?.focus({ preventScroll: true });
  }, [view, data !== null]);

  // Newest save on disk; re-read once the Game Menu (load / delete) stops covering the title.
  const menuOpen = activeOverlays.some((o) => o.id === "game_menu");
  const [latestSave, setLatestSave] = useState<SaveSlotCardMeta | null>(null);
  useEffect(() => {
    if (menuOpen) return undefined;
    let active = true;
    void listPersistedSlots().then((slots) => { if (active) setLatestSave(sortSaveSlotsNewestFirst(slots)[0] ?? null); });
    return () => { active = false; };
  }, [menuOpen]);

  const codex = useLoadedRouteComponent(view === "codex" ? "codex" : null);
  useEffect(() => {
    // The control that switched views is gone; keep keyboard focus inside the dialog.
    if (document.activeElement === null || document.activeElement === document.body) dialogRef.current?.focus({ preventScroll: true });
  }, [view]);

  const backToTitle = (): void => {
    playUiCue("tab_switch");
    setStatus(null);
    setConfirmNewGame(false);
    setViewOverride("title");
  };
  const escBackRef = useRef<(() => void) | null>(null);
  escBackRef.current = !menuOpen && !busy && (view === "codex" || (view === "new_game" && showCurtain)) ? backToTitle : null;
  useEffect(() => {
    // Runs before the shell's window-level Escape, which would otherwise close the whole overlay.
    const onKeyDown = (ev: KeyboardEvent): void => {
      const back = escBackRef.current;
      if (back === null || ev.key !== "Escape" || ev.defaultPrevented) return;
      if (isImeComposingEvent(ev) || isTextInputActive() || isWindowTooltipOpen()) return;
      if (document.querySelector('[data-testid="settings-modal"]') !== null) return;
      ev.preventDefault();
      back();
    };
    document.addEventListener("keydown", onKeyDown);
    return () => document.removeEventListener("keydown", onKeyDown);
  }, []);

  const failWith = (message: string, errorCode: string): void => {
    playUiCue("refusal");
    setStatus({ ok: false, message, errorCode });
  };
  const finishWorldSwitch = (reply: WireReply): void => {
    if (reply.kind === "world_summary") {
      playUiCue("save_ok");
      closeActiveWindowPanel();
      onClose();
    } else if (reply.kind === "error") failWith(reply.error.message, reply.error.code);
    else if (reply.kind === "sim_fault") failWith(reply.reason, "sim_fault");
  };

  const handleContinue = async (): Promise<void> => {
    if (hasWorld || latestSave === null) { onClose(); return; }
    const slotId = latestSave.slot_id;
    playUiCue("button_click");
    setBusy(true);
    setStatus({ ok: true, message: uiText(lang, "Loading your latest save…", "Đang tải bản lưu mới nhất…", "正在读取最新存档…"), errorCode: null });
    try {
      const bytes = (await readOpfsSlot(slotId)) ?? (isDesktopIpcAvailable() ? null : (MEMORY_SLOT_STORE.get(slotId)?.base64 ?? null));
      // Never fall through to an older save: the player would lose progress without being told.
      if (bytes === null) {
        failWith(uiText(lang, `The latest save (${latestSave.label}) could not be read. Choose another under Load Game.`, `Không đọc được bản lưu mới nhất (${latestSave.label}). Hãy chọn bản khác trong Tải Bản Lưu.`, `无法读取最新存档（${latestSave.label}）。请在“读取存档”中另选一个。`), "host_storage_required");
        return;
      }
      finishWorldSwitch(await postCommand({ kind: "load_ttd2", base64_bytes: bytes }));
    } catch (err: unknown) {
      failWith(err instanceof Error ? err.message : String(err), "load_failed");
    } finally {
      setBusy(false);
    }
  };

  const handleStartNewGame = async (): Promise<void> => {
    if (Boolean(data?.has_active_world) && !confirmNewGame) {
      setConfirmNewGame(true);
      return;
    }
    setConfirmNewGame(false);
    const cleanName = (nameRef.current?.value ?? "").normalize("NFC").trim();
    const rawSeed = (seedRef.current?.value ?? "").trim();
    if (rawSeed.length > 0 && !/^\d+$/.test(rawSeed)) {
      failWith(uiText(lang, "World seed must contain digits only (non-negative integer).", "Hạt giống thế giới chỉ được chứa chữ số (số nguyên không âm).", "世界种子只能包含数字（非负整数）。"), "invalid_seed");
      return;
    }
    const seed = rawSeed.length > 0 ? rawSeed : displaySeed;

    setBusy(true);
    setStatus({ ok: true, message: uiText(lang, "Generating new world… this may take a moment.", "Đang kiến tạo thế giới mới… xin chờ giây lát.", "正在生成新世界…请稍候。"), errorCode: null });
    try {
      const cmd: NewGameCommandWire = {
        kind: "new_game",
        seed,
        name: cleanName.length > 0 ? cleanName : uiText(lang, "Nameless Seeker", "Vô Danh Tu Sĩ", "无名散修"),
        origin_id: activeOrigin,
        root_id: activeRoot,
        observer_start: observerStart,
        storyteller_preset: activePreset,
        playthrough_mode: observerStart ? "observer" : playthroughMode,
        birth_mode: birthMode,
        tribulation_enabled: tribulationEnabled,
        gender,
        fighter_preset: observerStart ? null : activeFighterPreset,
        portrait_key: observerStart ? null : portraitKeyForPreset(activeFighterPreset),
        ...(birthMode === "tu_dinh"
          ? {
              custom_talents: { ...customBirth.talents },
              custom_purities: Object.fromEntries(
                Object.entries(customBirth.purities).filter((entry): entry is [string, number] => typeof entry[1] === "number"),
              ),
              custom_variants: [...customBirth.variants],
            }
          : {}),
      };
      finishWorldSwitch(await postCommand(cmd));
    } catch (err: unknown) {
      failWith(err instanceof Error ? err.message : String(err), "new_game_failed");
    } finally {
      setBusy(false);
    }
  };

  const handleOpenSaves = (): void => {
    playUiCue("button_click");
    setStatus(null);
    openOverlay("game_menu", "", { page: "load" });
  };

  const handleCopySeed = (): void => {
    if (typeof navigator !== "undefined" && navigator.clipboard !== undefined) {
      void navigator.clipboard.writeText(activeSeed).catch(() => undefined);
    }
    playUiCue("button_click");
    flashCopiedSeed();
  };

  const seasonLabel = formatSeason(data?.current_season ?? 0, lang);
  const yearVal = data?.current_year ?? 0;

  const headerRight =
    view === "new_game" ? (
      <div style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
        <button type="button" className="ttd-wood-btn" style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }} disabled={busy} data-testid="btn-title-load-saves" onClick={handleOpenSaves}>
          {uiText(lang, "Load Save", "Tải Lưu", "读档")}
        </button>
      </div>
    ) : undefined;

  const sceneSlot =
    view === "title" ? (
      <img src="/assets/art/places/5.webp" alt="" style={{ width: "100%", height: 150, objectFit: "cover", objectPosition: "50% 35%", display: "block" }} />
    ) : undefined;

  const footerNode = (
    <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, width: "100%", flexWrap: "wrap" }}>
      {view === "new_game" ? (
        <button
          type="button"
          className="ttd-v1-footer-btn"
          disabled={busy}
          data-testid="btn-title-back"
          onClick={() => {
            playUiCue("tab_switch");
            setStatus(null);
            setConfirmNewGame(false);
            if ((hasWorld || devOrE2e) && explicitView === "new_game") onClose();
            else setViewOverride("title");
          }}
        >
          {uiText(lang, "Back", "Quay lại", "返回")}
        </button>
      ) : (
        <button type="button" className="ttd-v1-footer-btn" disabled={busy} data-testid="btn-title-credits" onClick={() => { playUiCue("button_click"); openOverlay("game_menu", "", { page: "credits" }); }}>
          {uiText(lang, "Credits & Licenses", "Thông tin & Giấy phép", "制作名单")}
        </button>
      )}
      <span style={{ flex: 1, minWidth: 140, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }} data-testid="title-footer-seed">
        {view === "title" && !hasWorld
          ? uiText(lang, "No world loaded · v2.0.0", "Chưa có thế giới nào · v2.0.0", "尚未载入世界 · v2.0.0")
          : formatTitleFooterSeedLabel({ view: view === "title" ? "title" : "new_game", seedDraft: hasWorld ? seedDraft : activeSeed, activeSeed, seasonLabel, yearVal, lang })}
      </span>
      <div style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
        {(view === "new_game" || hasWorld) && (
          <button type="button" className="ttd-v1-footer-btn" disabled={busy} data-testid="btn-title-copy-seed" onClick={handleCopySeed}>
            {copiedSeed ? uiText(lang, "Copied", "Đã chép", "已复制") : uiText(lang, "Copy Seed", "Chép Seed", "复制种子")}
          </button>
        )}
        {view === "new_game" && confirmNewGame && (
          <button type="button" className="ttd-v1-footer-btn" disabled={busy} data-testid="btn-title-cancel-new-game" onClick={() => setConfirmNewGame(false)}>
            {uiText(lang, "Cancel", "Hủy", "取消")}
          </button>
        )}
        {view === "new_game" && (
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy} data-testid="btn-title-new-game" onClick={() => void handleStartNewGame()}>
            {busy
              ? uiText(lang, "Generating…", "Đang tạo…", "正在生成…")
              : confirmNewGame
                ? uiText(lang, "Confirm New Game?", "Xác nhận khởi tạo?", "确认开启新局？")
                : observerStart
                  ? uiText(lang, "Begin Observer", "Bắt Đầu Quan Sát", "开启观想")
                  : uiText(lang, "Begin New Life", "Bắt Đầu Cuộc Đời", "开启新世")}
          </button>
        )}
      </div>
    </div>
  );

  const curtain = showCurtain && (
    <div aria-hidden="true" data-testid="title-curtain" style={{ position: "fixed", inset: 0, zIndex: "var(--ttd-z-title-new-game)", background: "radial-gradient(ellipse at center, var(--ttd-lacquer-elevated), var(--ttd-lacquer-deep) 72%)" }} />
  );

  if (view === "codex") {
    return (
      <div ref={dialogRef} data-dismissible={canDismissBackdrop ? "true" : "false"}>
        {curtain}
        <RosewoodModalFrame
          width={860}
          title={uiText(lang, "Codex", "Thiên Thư", "天书")} emblemUrl="/assets/icons/ui/win_wiki.png"
          footer={<button type="button" className="ttd-v1-footer-btn" data-testid="btn-title-codex-back" onClick={backToTitle}>{uiText(lang, "Back to Title", "Về màn hình chính", "返回标题")}</button>}
          testId="overlay-title_new_game" backdropTestId="overlay-title_new_game-backdrop" zIndexVar="--ttd-z-title-new-game"
        >
          <div style={{ height: "min(640px, calc(100vh - 170px))", display: "flex", flexDirection: "column" }}>
            {codex.Component !== null
              ? <codex.Component section="" subject="" locked={false} />
              : <div style={codex.error !== null ? ERROR_NOTICE_STYLE : NOTICE_STYLE} role={codex.error !== null ? "alert" : "status"}>{codex.error ?? uiText(lang, "Opening the Codex…", "Đang mở Thiên Thư…", "正在翻开天书…")}</div>}
          </div>
        </RosewoodModalFrame>
      </div>
    );
  }

  return (
    <div ref={dialogRef} data-dismissible={canDismissBackdrop ? "true" : "false"}>
      {curtain}
      <RosewoodModalFrame
        width={view === "title" ? 544 : 590}
        maxHeight="calc(100vh - 28px)"
        title={view === "title" ? uiText(lang, "Ten Thousand Daos", "Vạn Đạo", "万道长生") : uiText(lang, "New Game", "Cuộc Đời Mới", "新游戏")}
        emblemUrl="/assets/icons/ui/seal_thien_dao.png"
        {...(headerRight !== undefined ? { headerRight } : {})}
        {...(sceneSlot !== undefined ? { sceneSlot } : {})}
        footer={footerNode}
        scrimClose={canDismissBackdrop}
        {...(canDismissBackdrop ? { onClose } : {})}
        closeTestId="btn-title-close"
        testId="overlay-title_new_game"
        backdropTestId="overlay-title_new_game-backdrop"
        zIndexVar="--ttd-z-title-new-game"
      >
        <div style={{ position: "relative", display: "flex", flexDirection: "column", gap: 10 }}>
          <img src={WATERMARK_BAGUA_URL} alt="" aria-hidden="true" style={{ position: "absolute", right: -24, bottom: -24, width: 180, height: 180, opacity: 0.05, objectFit: "contain", pointerEvents: "none" }} />

          {bootNotice !== null && status === null && (auto?.retryable === true && retryBoot !== undefined
            ? <QueryErrorNotice query={{ data: null, error: bootNotice, refetch: retryBoot }} lang={lang} testId="title-boot-notice" retryTestId="btn-title-boot-retry" />
            : <div style={ERROR_NOTICE_STYLE} role="alert" data-testid="title-boot-notice">{bootNotice}</div>)}
          {status !== null && (
            <div style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={status.ok ? "status" : "alert"} data-testid="title-command-status">
              {status.ok ? status.message : formatUserCommandError(status, lang)}
            </div>
          )}

          {query.loading && data === null && !hostDown && (
            <div style={NOTICE_STYLE}>{uiText(lang, "Loading chronicle options...", "Đang tải tùy chọn khai cuộc...", "正在加载开局选项...")}</div>
          )}
          {!hostDown && <QueryErrorNotice query={query} lang={lang} />}

          {view === "title" && (
            <TitleLandingPage
              lang={lang}
              data={data}
              busy={busy}
              hasDesktopQuit={quitDesktop !== null}
              latestSave={latestSave}
              onContinue={() => void handleContinue()}
              onNewLife={() => { playUiCue("button_click"); setStatus(null); setConfirmNewGame(false); setViewOverride("new_game"); }}
              onLoadGame={handleOpenSaves}
              onOpenCodex={() => { playUiCue("button_click"); setStatus(null); setViewOverride("codex"); }}
              onChangeLocale={(loc) => {
                playUiCue("button_click");
                void dispatchWindowCommand({ kind: "update_settings", settings: partialSettingsPatch({ locale: loc }) });
              }}
              onOpenSettings={() => {
                playUiCue("button_click");
                if (typeof window !== "undefined") window.dispatchEvent(new CustomEvent("ttd:open-settings"));
              }}
              onQuitDesktop={() => { if (quitDesktop !== null) quitDesktop(); }}
            />
          )}

          {view === "new_game" && data !== null && (
            <div style={{ display: "flex", flexDirection: "column", gap: 9, position: "relative", zIndex: 1 }}>
              <div>
                <div style={TITLE_SECTION_LABEL_STYLE}>
                  {uiText(lang, "Play Style", "Phong cách chơi", "游玩方式")}
                </div>
                <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) minmax(0, 1fr)", gap: 6 }}>
                  <button type="button" disabled={busy} aria-pressed={!observerStart} style={titlePlaqueStyle(!observerStart)} data-testid="title-playstyle-mortal" onClick={() => { playUiCue("tab_switch"); setObserverStart(false); }}>
                    {!observerStart && <InlineSymbol id="check_done" size={14} />}
                    <span>{uiText(lang, "Mortal Play", "Phàm Trần Tu Đạo", "红尘修行")}</span>
                  </button>
                  <button type="button" disabled={busy} aria-pressed={observerStart} style={titlePlaqueStyle(observerStart)} data-testid="title-playstyle-observer" onClick={() => { playUiCue("tab_switch"); setObserverStart(true); }}>
                    {observerStart && <InlineSymbol id="check_done" size={14} />}
                    <span>{uiText(lang, "Observer (Heavenly Dao)", "Quan Sát (Thiên Đạo)", "观想（天道）")}</span>
                  </button>
                </div>
              </div>

              <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1.3fr) minmax(0, 0.7fr)", gap: 8 }}>
                <label style={{ display: "flex", flexDirection: "column", gap: 3 }}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Protagonist Name", "Đạo Danh / Tên", "主角道号 / 姓名")}</span>
                  <UncontrolledTextInput id="title-name-input" inputRef={nameRef} className="ttd-input" defaultValue="" ariaLabel={uiText(lang, "Protagonist name", "Tên nhân vật", "主角姓名")} placeholder={uiText(lang, "e.g. Nguyễn Thanh Vân", "VD: Nguyễn Thanh Vân", "例如：清云散人")} />
                </label>
                <label style={{ display: "flex", flexDirection: "column", gap: 3 }}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "World Seed", "Hạt giống thế giới", "世界种子")}</span>
                  <UncontrolledTextInput
                    id="title-seed-input" inputRef={seedRef} className="ttd-input" defaultValue={data.current_seed} placeholder="7"
                    ariaLabel={uiText(lang, "World seed", "Hạt giống thế giới", "世界种子")} onRawInput={setSeedDraft} onCommit={setSeedDraft}
                  />
                </label>
              </div>

              {!observerStart && (
                <>
                  <div>
                    <div style={TITLE_SECTION_LABEL_STYLE}>{uiText(lang, "Playthrough mode (fixed for the entire playthrough)", "Chế độ chơi (cố định suốt đời)", "游玩模式（整局固定）")}</div>
                    <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
                      <button type="button" disabled={busy} aria-pressed={playthroughMode === "continue"} style={titlePlaqueStyle(playthroughMode === "continue")} data-testid="title-mode-continue" onClick={() => { playUiCue("tab_switch"); setPlaythroughMode("continue"); }}>
                        {playthroughMode === "continue" && <InlineSymbol id="check_done" size={14} />}
                        <span>{uiText(lang, "Continue (Succession) · Recommended — On death, continue in the same world as an heir or reborn successor.", "Kế Thừa (Luân Hồi) · Khuyên dùng · Truyền Thừa & Nhân Quả — Khi viên tịch, tiếp tục thế giới này bằng hậu duệ hoặc chuyển thế.", "传承模式（轮回传承）· 推荐 · 继承与因果——身陨后可由传人或转世在同一世界延续。")}</span>
                      </button>
                      <button type="button" disabled={busy} aria-pressed={playthroughMode === "one_life"} style={titlePlaqueStyle(playthroughMode === "one_life")} data-testid="title-mode-one_life" onClick={() => { playUiCue("tab_switch"); setPlaythroughMode("one_life"); }}>
                        {playthroughMode === "one_life" && <InlineSymbol id="check_done" size={14} />}
                        <span>{uiText(lang, "One Life (Ironman) · Prestige — First death ends the playthrough. Eligible for One Life achievements.", "Nhất Sinh · Thiết Nhân · Thành Tựu — Cái chết đầu tiên khép lại hành trình. Đủ điều kiện nhận thành tựu Nhất Sinh.", "一世铁人 · 荣誉成就——首次身陨即结束本局，可解锁一世荣誉成就。")}</span>
                      </button>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
                        {uiText(lang, "F5 still quicksaves, but F9 Quick Load is disabled; reloading an older save after death voids One Life prestige.", "F5 vẫn lưu nhanh nhưng F9 bị khóa; tải lại bản lưu cũ sau khi chết sẽ hủy danh hiệu Nhất Sinh.", "仍可使用 F5 快速存档，但禁用 F9 读档；身陨后回档将失去一世荣誉资格。")}
                      </div>
                    </div>
                  </div>

                  <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1.3fr) minmax(0, 0.7fr)", gap: 8 }}>
                    <div>
                      <div style={TITLE_SECTION_LABEL_STYLE}>{uiText(lang, "Birth mode", "Xuất thế", "降生方式")}</div>
                      <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) minmax(0, 1fr)", gap: 6 }}>
                        {([["thien_dinh", "Fated (Random Root)", "Thiên Định", "天定"], ["tu_dinh", "Self-made (Pick Root)", "Tự Định", "自定"]] as const).map(([b, en, vi, zh]) => (
                          <button key={b} type="button" disabled={busy} aria-pressed={birthMode === b} style={titlePlaqueStyle(birthMode === b)} data-testid={`title-birth-${b}`} onClick={() => { playUiCue("tab_switch"); setBirthMode(b); }}>
                            {birthMode === b && <InlineSymbol id="check_done" size={14} />}
                            <span>{uiText(lang, en, vi, zh)}</span>
                          </button>
                        ))}
                      </div>
                    </div>
                    <div>
                      <div style={TITLE_SECTION_LABEL_STYLE}>{uiText(lang, "Gender", "Giới tính", "性别")}</div>
                      <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) minmax(0, 1fr)", gap: 6 }}>
                        {([["male", "Male", "Nam", "男"], ["female", "Female", "Nữ", "女"]] as const).map(([g, en, vi, zh]) => (
                          <button key={g} type="button" disabled={busy} aria-pressed={gender === g} style={titlePlaqueStyle(gender === g)} data-testid={`title-gender-${g}`} onClick={() => { playUiCue("tab_switch"); setGender(g); }}>
                            {gender === g && <InlineSymbol id="check_done" size={14} />}
                            <span>{uiText(lang, en, vi, zh)}</span>
                          </button>
                        ))}
                      </div>
                    </div>
                  </div>

                  <div>
                    <div style={TITLE_SECTION_LABEL_STYLE}>
                      {uiText(lang, "Heavenly Tribulation", "Thiên Kiếp", "天劫")}
                    </div>
                    <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) minmax(0, 1fr)", gap: 6 }}>
                      <button type="button" disabled={busy} aria-pressed={tribulationEnabled} style={titlePlaqueStyle(tribulationEnabled, true)} data-testid="title-tribulation-on" onClick={() => { playUiCue("tab_switch"); setTribulationEnabled(true); }}>
                        {tribulationEnabled && <InlineSymbol id="check_done" size={14} />}
                        <span>{uiText(lang, "On · 2-step Heavenly Tribulation (Nascent Soul & Deity Transformation)", "Bật · Thiên Kiếp 2 tầng (Nguyên Anh & Hóa Thần)", "开启 · 二阶天劫（元婴与化神）")}</span>
                      </button>
                      <button type="button" disabled={busy} aria-pressed={!tribulationEnabled} style={titlePlaqueStyle(!tribulationEnabled)} data-testid="title-tribulation-off" onClick={() => { playUiCue("tab_switch"); setTribulationEnabled(false); }}>
                        {!tribulationEnabled && <InlineSymbol id="check_done" size={14} />}
                        <span>{uiText(lang, "Off — Classic breakthrough roll", "Tắt — Đột phá cổ điển", "关闭 — 经典破境掷骰")}</span>
                      </button>
                    </div>
                  </div>

                  <TitleOriginCards
                    origins={data.origins} activeOrigin={activeOrigin} busy={busy} lang={lang}
                    onSelectOrigin={(id, hint) => { setOriginId(id); if (hint !== null) setRootId(hint); }}
                  />

                  <FighterPresetPicker value={activeFighterPreset} busy={busy} lang={lang} onSelect={(id) => { setPresetManual(true); setFighterPreset(id); }} />

                  {birthMode === "tu_dinh" && (
                    <CustomBirthBuilder value={customBirth} busy={busy} cbMode={cbMode} lang={lang} onChange={setCustomBirth} />
                  )}
                </>
              )}

              {observerStart && (
                <TitlePresetCards presets={presetOptions} activePreset={activePreset} busy={busy} lang={lang} onSelectPreset={setPresetId} />
              )}
            </div>
          )}
        </div>
      </RosewoodModalFrame>
    </div>
  );
}

export default TitleNewGameModal;
