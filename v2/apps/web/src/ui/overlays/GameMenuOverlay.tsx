/**
 * Auto-registered `game_menu` pause overlay (`zLayer: "modal"`).
 *
 * 1:1 Song-Ming v1 Game Menu (`V20` M-GM-01..06) wrapped in `<RosewoodModalFrame>`:
 * - Main page (`544px`): 150px `places/5.webp` hero banner, vertical `plaque_wood`
 *   stack with right-aligned gold hotkeys, inset `New Game` plaque, seed/Credits/Copy Seed footer.
 * - Subpages: `"save"`, `"load"`, `"help"`, `"credits"` with `< Back` footer navigation.
 */

import { warnBackgroundFailure } from "../components/mutation_feedback.js";
import { useEffect, useRef, useState, type ChangeEvent } from "react";
import { useTransientFlag } from "../components/use_transient_flag.js";
import type { CharacterView, ObserverDashboardView, SaveSlotsView, SuccessionDetailView, TitleStateView, WorldSummaryView } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { isDevOrE2eBoot } from "../hud/TopHudBar.js";
import { useSimSession } from "../hud/use_world_session.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { QueryErrorNotice } from "../components/QueryErrorNotice.js";
import { RosewoodModalFrame } from "../components/RosewoodModalFrame.js";
import { GameMenuCreditsPage } from "./GameMenuCreditsPage.js";
import { GameMenuMainPage, executeSaveAndQuitFlow, formatSaveAndQuitAbortedMessage } from "./GameMenuMainPage.js";
import {
  EXIT_AUTOSAVE_SLOT_ID, GameMenuSaveList, mergeSaveSlotMeta, sortSaveSlotsNewestFirst,
  type SaveSlotCardMeta,
} from "./GameMenuSaveList.js";
import { useModalFocusTrap } from "./modal_focus.js";
import {
  ERROR_NOTICE_STYLE, NOTICE_STYLE, PILL_BADGE_STYLE, SECTION_STYLE,
  SECTION_TITLE_STYLE, SUBTLE_LABEL_STYLE, WATERMARK_BAGUA_URL, closeActiveWindowPanel,
  dispatchWindowCommand, formatNum, formatSeason, formatUserCommandError, navigateToWindow,
  uiText, useWindowLocale, useWindowQuery, type WindowCommandResult,
} from "../components/index.js";
import {
  GAME_MENU_HOTKEY_ROWS, MEMORY_SLOT_STORE, base64ByteLength, deleteOpfsSlot,
  downloadTtd2File, fileToBase64, getDesktopQuitFn, isAutosaveSlotId, isDesktopIpcAvailable,
  listPersistedSlots, nextFreeSlotId, readOpfsSlot, writeOpfsSlot,
} from "./game_menu_storage.js";

export const overlay: OverlayMeta = {
  id: "game_menu",
  zLayer: "modal",
};

type MenuPage = "menu" | "save" | "load" | "help" | "credits";

function parseInitialPage(payload: unknown): MenuPage {
  if (typeof payload !== "object" || payload === null) return "menu";
  const p = (payload as { readonly page?: unknown }).page;
  if (p === "save" || p === "load" || p === "help" || p === "credits") return p;
  return "menu";
}

function GameMenuOverlay({ payload, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const dialogRef = useRef<HTMLDivElement | null>(null);
  useModalFocusTrap(dialogRef);
  const { postCommand, openOverlay, closeOverlay, activeOverlays } = useSimSession();
  const [page, setPage] = useState<MenuPage>(() => parseInitialPage(payload));
  const desktopMode = isDesktopIpcAvailable();
  const [localSlots, setLocalSlots] = useState<readonly SaveSlotCardMeta[]>(() =>
    desktopMode ? [] : Array.from(MEMORY_SLOT_STORE.values()).map((r) => r.slot),
  );
  const [busy, setBusy] = useState(false);
  const [confirmRetire, setConfirmRetire] = useState(false);
  const [confirmDetach, setConfirmDetach] = useState(false);
  const [confirmQuit, setConfirmQuit] = useState(false);
  const [copiedSeed, flashCopiedSeed] = useTransientFlag(1600);
  const [confirmSlotAction, setConfirmSlotAction] = useState<{
    readonly kind: "overwrite" | "delete" | "load";
    readonly slotId: string;
  } | null>(null);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);
  const labelRef = useRef<HTMLInputElement | null>(null);
  const fileInputRef = useRef<HTMLInputElement | null>(null);
  const quitDesktop = getDesktopQuitFn();

  const query = useWindowQuery<SaveSlotsView & { readonly kind: "save_slots" }>("save_slots", { kind: "save_slots" });
  const worldQuery = useWindowQuery<WorldSummaryView & { readonly kind: "world_summary" }>("menu_world_summary", { kind: "world_summary" });
  const obsQuery = useWindowQuery<ObserverDashboardView & { readonly kind: "observer_dashboard" }>("menu_observer_state", { kind: "observer_dashboard" });
  const titleQuery = useWindowQuery<TitleStateView & { readonly kind: "title_state" }>("menu_title_state", { kind: "title_state" });
  const activePlayerId = worldQuery.data?.player_id ?? null;
  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    `menu_player:${activePlayerId ?? "none"}`,
    { kind: "character_detail", person_id: activePlayerId ?? "" },
    activePlayerId !== null && activePlayerId.length > 0,
  );

  const successionQuery = useWindowQuery<SuccessionDetailView & { readonly kind: "succession_detail" }>(
    "succession_detail", { kind: "succession_detail" }, activePlayerId !== null && activePlayerId.length > 0,
  );
  // If the gate cannot be read, leave the button open: the host still refuses an early retirement.
  const canRetire = successionQuery.data?.can_retire_peacefully ?? successionQuery.error !== null;
  const retireGatePending = successionQuery.loading && successionQuery.data === null;
  // Subpages opened from the Title Screen go back to it, not to a pause menu for a world that is not there.
  const openedFromTitle = activeOverlays.some((o) => o.id === "title_new_game");

  const refreshLocalList = async (): Promise<void> => {
    const persisted = await listPersistedSlots();
    setLocalSlots(persisted);
  };

  useEffect(() => {
    let active = true;
    void listPersistedSlots().then((persisted) => {
      if (active) setLocalSlots(persisted);
    });
    return () => { active = false; };
  }, []);

  const handleSaveSlot = async (explicitSlotId?: string, explicitLabel?: string): Promise<boolean> => {
    const existingIds = new Set<string>();
    for (const s of query.data?.slots ?? []) existingIds.add(s.slot_id);
    for (const s of localSlots) existingIds.add(s.slot_id);
    if (!desktopMode) {
      for (const k of MEMORY_SLOT_STORE.keys()) existingIds.add(k);
    }
    const slotId = explicitSlotId ?? nextFreeSlotId(existingIds);
    const rawLabel = explicitLabel !== undefined ? explicitLabel.trim() : (labelRef.current?.value.trim() ?? "");
    const label = rawLabel.length > 0 ? rawLabel : slotId;
    const currentYear = worldQuery.data?.year ?? 0;
    const currentSeason = worldQuery.data?.season ?? 0;
    setBusy(true);
    setStatus(null);
    try {
      const reply = await postCommand({ kind: "save_to_slot", slot_id: slotId, label });
      if (reply.kind === "save_snapshot") {
        const byteLen = base64ByteLength(reply.ttd2_base64) || reply.raw_len;
        const pData = playerQuery.data;
        const isObsMode = Boolean(obsQuery.data?.observer_mode) || activePlayerId === null || activePlayerId.length === 0;
        const isSandbox = Boolean(obsQuery.data?.sandbox_enabled);
        const rawMode = titleQuery.data?.playthrough_mode;
        const resolvedMode =
          rawMode === "one_life" || rawMode === "continue" || rawMode === "observer" || rawMode === "sandbox"
            ? rawMode
            : (isSandbox ? "sandbox" : (isObsMode ? "observer" : "continue"));
        const meta: SaveSlotCardMeta = {
          slot_id: slotId, label, year: currentYear, season: currentSeason,
          seed: query.data?.active_seed ?? "0", byte_len: byteLen, schema_version: 1,
          is_autosave: slotId === "autosave" || slotId.startsWith("autosave_"), updated_at_ms: Date.now(),
          playthrough_mode: resolvedMode,
          sandbox_mode: isSandbox || resolvedMode === "sandbox",
          ...(pData !== null ? { character_name: pData.name, realm_name: pData.realm_name, realm_index: pData.realm_index, stage: pData.stage } : {}),
        };
        const writeRes = await writeOpfsSlot(slotId, reply.ttd2_base64, meta);
        if (!isDesktopIpcAvailable() && writeRes.ok) {
          MEMORY_SLOT_STORE.set(slotId, { base64: reply.ttd2_base64, slot: meta });
        }
        await refreshLocalList();
        if (!writeRes.ok) {
          await postCommand({ kind: "delete_save_slot", slot_id: slotId }).catch((err: unknown) => warnBackgroundFailure("rollback_save_slot", err));
          playUiCue("refusal");
          setStatus({
            ok: false, errorCode: "persist_failed",
            message: uiText(
              lang,
              `Failed to persist ${slotId} to disk (${writeRes.error ?? "storage error"}).`,
              `Không thể lưu bền vững ${slotId} (${writeRes.error ?? "lỗi lưu trữ"}).`,
              `无法将 ${slotId} 写入磁盘（${writeRes.error ?? "存储错误"}）。`,
            ),
          });
          return false;
        }
        playUiCue("save_ok");
        if (explicitLabel === undefined) { if (labelRef.current !== null) labelRef.current.value = ""; }
        const whereLabel = writeRes.backend === "desktop" ? " (Desktop)" : writeRes.backend === "localStorage" ? " (localStorage)" : "";
        setStatus({
          ok: true, errorCode: null,
          message: uiText(
            lang,
            `Saved ${slotId}${whereLabel} — Y${currentYear} ${formatSeason(currentSeason, lang)} (${formatNum(byteLen, 0, lang)} B TTD2).`,
            `Đã lưu ${slotId}${whereLabel} — N${currentYear} ${formatSeason(currentSeason, lang)} (${formatNum(byteLen, 0, lang)} B TTD2).`,
            `已保存 ${slotId}${whereLabel} — ${currentYear}年 ${formatSeason(currentSeason, lang)}（${formatNum(byteLen, 0, lang)} B TTD2）。`,
          ),
        });
        return true;
      } else if (reply.kind === "error") {
        playUiCue("refusal");
        setStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
        return false;
      } else if (reply.kind === "sim_fault") {
        playUiCue("refusal");
        setStatus({ ok: false, message: reply.reason, errorCode: "sim_fault" });
        return false;
      }
      return false;
    } catch (err: unknown) {
      playUiCue("refusal");
      setStatus({ ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "save_failed" });
      return false;
    } finally {
      setConfirmSlotAction(null);
      setBusy(false);
    }
  };

  const handleLoadSlot = async (slotId: string): Promise<void> => {
    setBusy(true);
    setStatus(null);
    setConfirmSlotAction(null);
    try {
      const diskBase64 = await readOpfsSlot(slotId);
      const base64 = diskBase64 ?? (isDesktopIpcAvailable() ? null : (MEMORY_SLOT_STORE.get(slotId)?.base64 ?? null));
      if (base64 === null) {
        playUiCue("refusal");
        setStatus({ ok: false, errorCode: "host_storage_required", message: uiText(lang, "No saved bytes found for this slot.", "Không tìm thấy dữ liệu lưu cho ô này.", "未找到该槽位的存档数据。") });
        return;
      }
      const reply = await postCommand({ kind: "load_ttd2", base64_bytes: base64 });
      if (reply.kind === "world_summary") {
        playUiCue("save_ok");
        closeActiveWindowPanel();
        closeOverlay("title_new_game");
        onClose();
      } else if (reply.kind === "error") {
        playUiCue("refusal");
        setStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
      } else if (reply.kind === "sim_fault") {
        playUiCue("refusal");
        setStatus({ ok: false, message: reply.reason, errorCode: "sim_fault" });
      }
    } catch (err: unknown) {
      playUiCue("refusal");
      setStatus({ ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "load_failed" });
    } finally {
      setBusy(false);
    }
  };

  const handleExportSlot = async (slotId: string): Promise<void> => {
    const diskBase64 = await readOpfsSlot(slotId);
    const base64 = diskBase64 ?? (isDesktopIpcAvailable() ? null : (MEMORY_SLOT_STORE.get(slotId)?.base64 ?? null));
    if (base64 === null) {
      playUiCue("refusal");
      setStatus({ ok: false, message: uiText(lang, "No local TTD2 bytes cached for export.", "Chưa có dữ liệu TTD2 để xuất.", "本地暂无可导出的 TTD2 存档数据。"), errorCode: "export_missing" });
      return;
    }
    const ok = downloadTtd2File(slotId, base64);
    playUiCue(ok ? "save_ok" : "refusal");
    setStatus({
      ok,
      message: ok ? uiText(lang, `Exported ${slotId}.ttd2.`, `Đã xuất ${slotId}.ttd2.`, `已导出 ${slotId}.ttd2。`) : uiText(lang, "Export unavailable.", "Không thể xuất tệp.", "无法导出文件。"),
      errorCode: ok ? null : "export_failed",
    });
  };

  const handleDeleteSlot = async (slotId: string): Promise<void> => {
    if (isAutosaveSlotId(slotId)) {
      playUiCue("refusal");
      setConfirmSlotAction(null);
      setStatus({ ok: false, errorCode: "autosave_protected", message: uiText(lang, "Autosave slots cannot be manually deleted.", "Không thể xóa thủ công ô lưu tự động.", "自动存档槽不可手动删除。") });
      return;
    }
    setBusy(true);
    setStatus(null);
    try {
      const delRes = await deleteOpfsSlot(slotId);
      if (!delRes.ok) {
        await refreshLocalList();
        setConfirmSlotAction(null);
        playUiCue("refusal");
        setStatus({ ok: false, message: delRes.error ?? uiText(lang, `Failed to delete ${slotId}.`, `Không thể xóa ${slotId}.`, `删除 ${slotId} 失败。`), errorCode: "delete_failed" });
        return;
      }
      MEMORY_SLOT_STORE.delete(slotId);
      const reply = await postCommand({ kind: "delete_save_slot", slot_id: slotId });
      await refreshLocalList();
      setConfirmSlotAction(null);
      if (reply.kind === "sim_fault") {
        playUiCue("refusal");
        setStatus({ ok: false, message: reply.reason, errorCode: "sim_fault" });
        return;
      }
      if (reply.kind === "error" && reply.error.code !== "not_found" && reply.error.code !== "slot_not_found") {
        playUiCue("refusal");
        setStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
        return;
      }
      playUiCue("button_click");
      setStatus({ ok: true, message: uiText(lang, `Deleted ${slotId}.`, `Đã xóa ${slotId}.`, `已删除 ${slotId}。`), errorCode: null });
    } catch (err: unknown) {
      playUiCue("refusal");
      setStatus({ ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "delete_failed" });
    } finally {
      setBusy(false);
    }
  };

  const handleFileImport = async (ev: ChangeEvent<HTMLInputElement>): Promise<void> => {
    const file = ev.target.files?.[0];
    ev.target.value = "";
    if (file === undefined) return;
    setBusy(true);
    setStatus(null);
    try {
      const reply = file.name.toLowerCase().endsWith(".ttd2")
        ? await postCommand({ kind: "load_ttd2", base64_bytes: await fileToBase64(file) })
        : await postCommand({ kind: "import_godot_json", json: await file.text() });
      if (reply.kind === "world_summary") {
        playUiCue("save_ok");
        closeActiveWindowPanel();
        closeOverlay("title_new_game");
        onClose();
      } else if (reply.kind === "error") {
        playUiCue("refusal");
        setStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
      } else if (reply.kind === "sim_fault") {
        playUiCue("refusal");
        setStatus({ ok: false, message: reply.reason, errorCode: "sim_fault" });
      }
    } catch (err: unknown) {
      playUiCue("refusal");
      setStatus({ ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "import_failed" });
    } finally {
      setBusy(false);
    }
  };

  const hasWorld = (worldQuery.data?.living_count ?? 0) > 0;
  const hasEmbodiedPlayer = activePlayerId !== null && activePlayerId.length > 0;
  const worldKnownEmpty = !worldQuery.loading && worldQuery.data !== null && worldQuery.data.living_count <= 0;
  const playthroughEnded = worldQuery.data?.playthrough_status === "ended";
  const canMutateWorld = hasWorld && !playthroughEnded && !busy;

  const handleToggleObserver = async (): Promise<void> => {
    const cur = Boolean(obsQuery.data?.observer_mode);
    setBusy(true);
    const res = await dispatchWindowCommand({ kind: "set_observer_mode", enabled: !cur, detach: false });
    setBusy(false);
    setStatus(
      res.ok && !cur && hasEmbodiedPlayer
        ? { ok: true, errorCode: null, message: uiText(lang, "Observer Peek: ON (read-only) — Detach to Observer View to advance seasons.", "Quan Sát Tạm: BẬT (chỉ đọc) — Tách sang Quan Sát để qua mùa.", "观想预览：开（只读）——脱离角色后方可推进季节。") }
        : res,
    );
    if (res.ok) { playUiCue("button_click"); }
    else playUiCue("refusal");
  };

  const handleDetachObserver = async (): Promise<void> => {
    if (!confirmDetach) { setConfirmDetach(true); return; }
    setConfirmDetach(false);
    setBusy(true);
    const res = await dispatchWindowCommand({ kind: "set_observer_mode", enabled: true, detach: true });
    setBusy(false);
    setStatus(res);
    if (res.ok) { playUiCue("button_click"); onClose(); }
    else playUiCue("refusal");
  };

  const handleRetire = async (): Promise<void> => {
    if (!confirmRetire) { setConfirmRetire(true); return; }
    setConfirmRetire(false);
    setBusy(true);
    try {
      const reply = await postCommand({ kind: "end_playthrough", retire_peacefully: true });
      if (reply.kind === "action_ack") {
        setStatus({ ok: true, message: reply.message, errorCode: null });
        onClose();
      } else if (reply.kind === "error") {
        playUiCue("refusal");
        const msg = reply.error.code === "not_at_pinnacle"
          ? uiText(lang, "Reach Deity Transformation pinnacle before retiring peacefully.", "Cần đạt Hóa Thần Đại Viên Mãn để ẩn cư.", "需达到化神大圆满方可退隐。")
          : reply.error.message;
        setStatus({ ok: false, message: msg, errorCode: reply.error.code });
      } else if (reply.kind === "sim_fault") {
        playUiCue("refusal");
        setStatus({ ok: false, message: reply.reason, errorCode: "sim_fault" });
      }
    } catch (err: unknown) {
      playUiCue("refusal");
      setStatus({ ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "retire_failed" });
    } finally {
      setBusy(false);
    }
  };

  const handleOpenSettings = (): void => {
    playUiCue("button_click");
    // Settings paints above this menu, so its Back / Esc returns here.
    if (typeof window !== "undefined") window.dispatchEvent(new CustomEvent("ttd:open-settings"));
  };

  const handleResumeOrClose = (): void => {
    onClose();
    if (worldKnownEmpty && !isDevOrE2eBoot() && !activeOverlays.some((o) => o.id === "title_new_game")) {
      openOverlay("title_new_game");
    }
  };

  const activeSeed = hasWorld ? (query.data?.active_seed ?? null) : null;
  const handleCopySeed = (): void => {
    if (activeSeed === null) return;
    if (typeof navigator !== "undefined" && navigator.clipboard !== undefined) {
      void navigator.clipboard.writeText(activeSeed).catch(() => undefined);
    }
    playUiCue("button_click");
    flashCopiedSeed();
  };

  const localIdSet = new Set(localSlots.map((s) => s.slot_id));
  const memoryKeySet = desktopMode ? new Set<string>() : new Set(MEMORY_SLOT_STORE.keys());
  const mergedSlots = new Map<string, SaveSlotCardMeta>();
  for (const s of query.data?.slots ?? []) { if (s.byte_len > 0) mergedSlots.set(s.slot_id, s); }
  for (const s of localSlots) { mergedSlots.set(s.slot_id, mergeSaveSlotMeta(mergedSlots.get(s.slot_id), s)); }
  const slotList = sortSaveSlotsNewestFirst(Array.from(mergedSlots.values()));
  const obsActive = Boolean(obsQuery.data?.observer_mode);
  const year = worldQuery.data?.year ?? 0;
  const seasonText = formatSeason(worldQuery.data?.season ?? 0, lang);

  const pageTitle =
    page === "save" ? uiText(lang, "Save game", "Lưu trò chơi", "保存游戏")
    : page === "load" ? uiText(lang, "Load game", "Tải trò chơi", "读取存档")
    : page === "help" ? uiText(lang, "Hotkeys & Navigation", "Phím tắt & Điều hướng", "快捷键与导航")
    : page === "credits" ? uiText(lang, "Credits & Licenses", "Thông tin & Giấy phép", "制作名单与许可")
    : uiText(lang, "Game menu", "Thực đơn trò chơi", "游戏菜单");

  const sceneSlot = page === "menu" ? (
    <img src="/assets/art/places/5.webp" alt="" style={{ width: "100%", height: 150, objectFit: "cover", objectPosition: "50% 35%", display: "block" }} />
  ) : undefined;

  const footerNode = (
    <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, width: "100%" }}>
      {page !== "menu" ? (
        <button type="button" className="ttd-v1-footer-btn" disabled={busy} data-testid="btn-game-menu-back" onClick={() => { playUiCue("tab_switch"); setConfirmSlotAction(null); if (openedFromTitle) onClose(); else setPage("menu"); }}>
          {uiText(lang, "Back", "Quay lại", "返回")}
        </button>
      ) : null}
      <div style={{ flex: 1, minWidth: 0, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.35 }}>
        {activeSeed === null
          ? uiText(lang, "No world loaded · v2.0.0", "Chưa có thế giới nào · v2.0.0", "尚未载入世界 · v2.0.0")
          : uiText(lang, `World seed ${activeSeed} · ${seasonText}, year ${year} · v2.0.0`, `Hạt giống ${activeSeed} · ${seasonText}, năm ${year} · v2.0.0`, `世界种子 ${activeSeed} · ${seasonText}，第 ${year} 年 · v2.0.0`)}
      </div>
      <div style={{ display: "flex", alignItems: "center", gap: 6, flexShrink: 0 }}>
        {page === "menu" && (
          <button type="button" className="ttd-v1-footer-btn" disabled={busy} data-testid="game-menu-tab-credits" onClick={() => { playUiCue("tab_switch"); setPage("credits"); }}>
            {uiText(lang, "Credits & Licenses", "Thông tin & Giấy phép", "制作名单")}
          </button>
        )}
        <button type="button" className="ttd-v1-footer-btn" disabled={busy || activeSeed === null} data-testid="btn-game-menu-copy-seed" onClick={handleCopySeed}>
          {copiedSeed ? uiText(lang, "Copied", "Đã chép", "已复制") : uiText(lang, "Copy Seed", "Chép Seed", "复制种子")}
        </button>
      </div>
    </div>
  );

  return (
    <div ref={dialogRef}>
      <RosewoodModalFrame
        width={page === "credits" ? 656 : 544} title={pageTitle} emblemUrl="/assets/icons/ui/seal_thien_dao.png"
        {...(sceneSlot !== undefined ? { sceneSlot } : {})} footer={footerNode} scrimClose={!busy}
        {...(!busy ? { onClose: handleResumeOrClose } : {})} closeTestId="btn-game-menu-close"
        testId="overlay-game_menu" backdropTestId="overlay-game_menu-backdrop" zIndexVar="--ttd-z-game-menu"
      >
        <div style={{ position: "relative", display: "flex", flexDirection: "column", gap: 9 }}>
          <img src={WATERMARK_BAGUA_URL} alt="" aria-hidden="true" style={{ position: "absolute", right: -24, bottom: -24, width: 180, height: 180, opacity: 0.05, objectFit: "contain", pointerEvents: "none" }} />

          {status !== null && (
            <div style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={status.ok ? "status" : "alert"} data-testid="game-menu-status">
              {status.ok ? status.message : formatUserCommandError(status, lang)}
            </div>
          )}

          {page === "menu" && (
            <GameMenuMainPage
              lang={lang} busy={busy} hasWorld={hasWorld} hasEmbodiedPlayer={hasEmbodiedPlayer} canMutateWorld={canMutateWorld} canRetire={canRetire} retireGatePending={retireGatePending}
              obsActive={obsActive} confirmRetire={confirmRetire} confirmDetach={confirmDetach} confirmQuit={confirmQuit}
              hasDesktopQuit={quitDesktop !== null} detachTestId="btn-game-menu-detach-observer"
              onResume={handleResumeOrClose} onOpenSave={() => { playUiCue("tab_switch"); setPage("save"); }} onOpenLoad={() => { playUiCue("tab_switch"); setPage("load"); }}
              onToggleObserver={() => void handleToggleObserver()} onDetachObserver={() => void handleDetachObserver()} onCancelDetach={() => setConfirmDetach(false)}
              onOpenSettings={handleOpenSettings} onOpenWiki={() => { playUiCue("button_click"); onClose(); navigateToWindow("wiki"); }} onOpenHelp={() => { playUiCue("tab_switch"); setPage("help"); }}
              onRetire={() => void handleRetire()} onCancelRetire={() => setConfirmRetire(false)}
              onNewGame={() => { playUiCue("button_click"); onClose(); openOverlay("title_new_game", "", { view: "new_game" }); }}
              onQuitDesktop={(saveFirst) => {
                if (quitDesktop === null) return;
                if (saveFirst === undefined && hasWorld) { setConfirmQuit(true); return; }
                if (saveFirst === true) {
                  if (!canMutateWorld) return;
                  const exitLabel = uiText(lang, "Exit Autosave", "Lưu Tự Động Khi Thoát", "退出自动存档");
                  void executeSaveAndQuitFlow({
                    saveExitSlot: () => handleSaveSlot(EXIT_AUTOSAVE_SLOT_ID, exitLabel),
                    quitDesktop,
                    onSaveFailed: () => {
                      setConfirmQuit(true);
                      setStatus((prev) => ({
                        ok: false, errorCode: "save_and_quit_failed",
                        message: formatSaveAndQuitAbortedMessage(lang, EXIT_AUTOSAVE_SLOT_ID, prev?.message),
                      }));
                    },
                  });
                } else { setConfirmQuit(false); quitDesktop(); }
              }}
              onCancelQuit={() => setConfirmQuit(false)}
            />
          )}

          {(page === "save" || page === "load") && (
            <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "TTD2 Save Slots", "Ô Lưu TTD2", "TTD2 存档槽位")}</span>
                {query.data !== null && <span style={SUBTLE_LABEL_STYLE}>{slotList.length} / {query.data.max_manual_slots}</span>}
              </h3>
              <QueryErrorNotice query={query} lang={lang} />
              <div style={{ display: "flex", flexWrap: "wrap", gap: 6, alignItems: "center" }}>
                {page === "save" && (
                  <>
                    <UncontrolledTextInput id="game-menu-save-label" inputRef={labelRef} className="ttd-input" ariaLabel={uiText(lang, "Save slot label", "Nhãn ô lưu", "存档槽位名称")} placeholder={uiText(lang, "Save label...", "Tên bản lưu...", "存档备注名称...")} />
                    <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={!canMutateWorld} data-testid="btn-save-slot-new" onClick={() => void handleSaveSlot()}>
                      {uiText(lang, "Save New Slot", "Lưu Ô Mới", "保存到新槽位")}
                    </button>
                  </>
                )}
                <input ref={fileInputRef} type="file" accept=".ttd2,.json,application/json" style={{ display: "none" }} onChange={(ev) => void handleFileImport(ev)} />
                <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid="btn-import-legacy-json" onClick={() => fileInputRef.current?.click()}>
                  {uiText(lang, "Import .ttd2 / JSON", "Nhập .ttd2 / JSON", "导入 .ttd2 / JSON")}
                </button>
              </div>
              <GameMenuSaveList
                mode={page} slotList={slotList} localIdSet={localIdSet} memoryKeys={memoryKeySet} busy={busy} canSave={canMutateWorld}
                hasActiveWorld={hasWorld || worldQuery.loading} lang={lang} confirmSlotAction={confirmSlotAction} onSetConfirm={setConfirmSlotAction}
                onSave={(slotId) => void handleSaveSlot(slotId)} onLoad={(slotId) => void handleLoadSlot(slotId)}
                onExport={(slotId) => void handleExportSlot(slotId)} onDelete={(slotId) => void handleDeleteSlot(slotId)}
              />
            </section>
          )}

          {page === "help" && (
            <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Hotkeys & Shell Navigation", "Phím Tắt & Điều Hướng", "快捷键与界面导航")}</span>
              </h3>
              <div style={{ display: "flex", flexDirection: "column", gap: 5, fontSize: "var(--ttd-text-compact)" }}>
                {GAME_MENU_HOTKEY_ROWS.map(([key, en, vi, zh]) => (
                  <div key={key} style={{ display: "flex", justifyContent: "space-between", gap: 10, borderBottom: "1px solid var(--ttd-parchment-border)", paddingBottom: 4 }}>
                    <span style={PILL_BADGE_STYLE}>{key}</span>
                    <span style={{ color: "var(--ttd-ink-dark)", textAlign: "right" }}>{uiText(lang, en, vi, zh)}</span>
                  </div>
                ))}
              </div>
            </section>
          )}

          {page === "credits" && <GameMenuCreditsPage lang={lang} />}
        </div>
      </RosewoodModalFrame>
    </div>
  );
}

export default GameMenuOverlay;
