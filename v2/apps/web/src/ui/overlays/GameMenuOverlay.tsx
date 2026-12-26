/**
 * Auto-registered `game_menu` pause overlay (`zLayer: "modal"`).
 *
 * Full authentic v1 Game Menu on warm parchment + rosewood chrome:
 * - Resume, Save Slots (`save_to_slot`, `load_ttd2`/`load_from_slot`, `delete_save_slot`,
 *   Export `.ttd2`, Import `.ttd2` or legacy JSON) via `game_menu_storage.ts`
 * - Quick Audio Mute & Master/Music/SFX volume strip wired to `AudioBusEngine` + Rust settings
 * - Observer Mode toggle + Settings shortcut (`ttd:open-settings`)
 * - Help & Hotkeys + Credits tabs, Retire Peacefully, Return to Title, Desktop Quit.
 * Uses strictly painted art and CSS theme variables.
 */

import { useEffect, useRef, useState, type ChangeEvent, type CSSProperties } from "react";
import type {
  ObserverDashboardView,
  SaveSlotDto,
  SaveSlotsView,
  SettingsView,
  WorldSummaryView,
} from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { useSimSession } from "../hud/use_world_session.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { GameMenuAudioStrip } from "./GameMenuAudioStrip.js";
import { GameMenuSaveList } from "./GameMenuSaveList.js";
import { useModalFocusTrap } from "./modal_focus.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  WATERMARK_BAGUA_URL,
  closeActiveWindowPanel,
  dispatchWindowCommand,
  formatNum,
  formatSeason,
  formatUserCommandError,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../components/index.js";
import {
  MEMORY_SLOT_STORE,
  base64ByteLength,
  deleteOpfsSlot,
  downloadTtd2File,
  fileToBase64,
  getDesktopQuitFn,
  isDesktopIpcAvailable,
  listPersistedSlots,
  nextFreeSlotId,
  readOpfsSlot,
  writeOpfsSlot,
} from "./game_menu_storage.js";

export const overlay: OverlayMeta = {
  id: "game_menu",
  zLayer: "modal",
};

const BACKDROP_STYLE: CSSProperties = {
  position: "fixed",
  inset: 0,
  backgroundColor: "var(--ttd-backdrop)",
  display: "flex",
  alignItems: "center",
  justifyContent: "center",
  padding: 12,
  zIndex: "var(--ttd-z-game-menu)",
  pointerEvents: "auto",
};

const FRAME_STYLE: CSSProperties = {
  position: "relative",
  width: 650,
  maxWidth: "calc(100vw - 24px)",
  maxHeight: "calc(100vh - 34px)",
  display: "flex",
  flexDirection: "column",
  borderRadius: 5,
  border: "2px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  boxShadow: "0 16px 40px var(--ttd-shadow)",
  overflow: "hidden",
};

const HOTKEY_ROWS: ReadonlyArray<readonly [string, string, string, string]> = [
  ["C / I / S", "Character / Items / Sect", "Nhân vật / Hành trang / Tông môn", "人物 / 行囊 / 宗门"],
  ["P / V / M", "Places / Provinces / Market", "Địa điểm / Châu quận / Phường thị", "地点 / 州郡 / 坊市"],
  ["R / J / N", "Relationships / Quests / News", "Nhân duyên / Nhiệm vụ / Tin tức", "关系 / 任务 / 消息"],
  ["K / L / X", "Rankings / World Legends / Codex", "Xếp hạng / Truyền kỳ / Điển tịch", "排行 / 世间传说 / 图鉴"],
  ["D", "Dao Do Constellation & 301-Way", "Đạo Đồ & Tam Bách Nhất Đạo", "道图与三百一道"],
  ["A / U / F / T", "Abode / Auction / Refining / Talismans", "Động phủ / Đấu giá / Luyện bảo / Phù lục", "洞府 / 拍卖 / 炼宝 / 符箓"],
  ["B / E / O", "Beasts / Economy / Outliner", "Linh thú / Kinh tế / Sổ ghi nhớ", "灵兽 / 经济 / 速览"],
  ["G", "God Mode (Observer Mode)", "Thiên Đạo (Quan Sát)", "天道权能（观想模式）"],
  ["Q / F2", "Inspect tooltip on selected focus", "Xem chú giải mục đang chọn", "查看当前焦点提示"],
  ["F1 / Esc", "Wiki / Unwind or Game Menu", "Bách khoa / Đóng tầng hoặc Thực đơn", "百科 / 返回或菜单"],
];

type MenuTab = "saves" | "help" | "credits";

function GameMenuOverlay({ onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const dialogRef = useRef<HTMLDivElement | null>(null);
  useModalFocusTrap(dialogRef);
  const { postCommand, openOverlay, closeOverlay, activeOverlays } = useSimSession();
  const [tab, setTab] = useState<MenuTab>("saves");
  const desktopMode = isDesktopIpcAvailable();
  const [localSlots, setLocalSlots] = useState<readonly SaveSlotDto[]>(() =>
    desktopMode ? [] : Array.from(MEMORY_SLOT_STORE.values()).map((r) => r.slot),
  );
  const [busy, setBusy] = useState(false);
  const [confirmRetire, setConfirmRetire] = useState(false);
  const [confirmSlotAction, setConfirmSlotAction] = useState<{ readonly kind: "overwrite" | "delete" | "load"; readonly slotId: string } | null>(null);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);
  const labelRef = useRef<HTMLInputElement | null>(null);
  const fileInputRef = useRef<HTMLInputElement | null>(null);
  const quitDesktop = getDesktopQuitFn();

  const query = useWindowQuery<SaveSlotsView & { readonly kind: "save_slots" }>("save_slots", { kind: "save_slots" });
  const worldQuery = useWindowQuery<WorldSummaryView & { readonly kind: "world_summary" }>(
    "menu_world_summary",
    { kind: "world_summary" },
  );
  const settingsQuery = useWindowQuery<SettingsView & { readonly kind: "settings" }>("menu_settings", { kind: "settings" });
  const obsQuery = useWindowQuery<ObserverDashboardView & { readonly kind: "observer_dashboard" }>(
    "menu_observer_state",
    { kind: "observer_dashboard" },
  );

  const refreshLocalList = async (): Promise<void> => {
    const persisted = await listPersistedSlots();
    setLocalSlots(persisted);
  };

  useEffect(() => {
    let active = true;
    void listPersistedSlots().then((persisted) => {
      if (active) setLocalSlots(persisted);
    });
    return () => {
      active = false;
    };
  }, []);

  const handleSaveSlot = async (explicitSlotId?: string): Promise<void> => {
    const existingIds = new Set<string>();
    for (const s of query.data?.slots ?? []) existingIds.add(s.slot_id);
    for (const s of localSlots) existingIds.add(s.slot_id);
    if (!desktopMode) {
      for (const k of MEMORY_SLOT_STORE.keys()) existingIds.add(k);
    }
    const slotId = explicitSlotId ?? nextFreeSlotId(existingIds);
    const rawLabel = labelRef.current?.value.trim() ?? "";
    const label = rawLabel.length > 0 ? rawLabel : slotId;
    const currentYear = worldQuery.data?.year ?? 0;
    const currentSeason = worldQuery.data?.season ?? 0;
    setBusy(true);
    setStatus(null);
    try {
      const reply = await postCommand({ kind: "save_to_slot", slot_id: slotId, label });
      if (reply.kind === "save_snapshot") {
        const byteLen = base64ByteLength(reply.ttd2_base64) || reply.raw_len;
        const meta: SaveSlotDto = {
          slot_id: slotId,
          label,
          year: currentYear,
          season: currentSeason,
          seed: query.data?.active_seed ?? "0",
          byte_len: byteLen,
          schema_version: 1,
          is_autosave: slotId === "autosave" || slotId.startsWith("autosave_"),
        };
        const writeRes = await writeOpfsSlot(slotId, reply.ttd2_base64, meta);
        if (!isDesktopIpcAvailable() && writeRes.ok) {
          MEMORY_SLOT_STORE.set(slotId, {
            base64: reply.ttd2_base64,
            slot: meta,
          });
        }
        await refreshLocalList();
        if (!writeRes.ok) {
          await postCommand({ kind: "delete_save_slot", slot_id: slotId }).catch(() => undefined);
          query.refetch();
          playUiCue("refusal");
          setStatus({
            ok: false,
            message: uiText(
              lang,
              `Failed to persist ${slotId} to disk (${writeRes.error ?? "storage error"}).`,
              `Không thể lưu bền vững ${slotId} (${writeRes.error ?? "lỗi lưu trữ"}).`,
              `无法将 ${slotId} 写入磁盘（${writeRes.error ?? "存储错误"}）。`,
            ),
            errorCode: "persist_failed",
          });
          return;
        }
        playUiCue("save_ok");
        const whereLabel =
          writeRes.backend === "desktop"
            ? " (Desktop)"
            : writeRes.backend === "localStorage"
              ? " (localStorage)"
              : "";
        setStatus({
          ok: true,
          message: uiText(
            lang,
            `Saved ${slotId}${whereLabel} — Y${currentYear} ${formatSeason(currentSeason, lang)} (${formatNum(byteLen, 0, lang)} B TTD2).`,
            `Đã lưu ${slotId}${whereLabel} — N${currentYear} ${formatSeason(currentSeason, lang)} (${formatNum(byteLen, 0, lang)} B TTD2).`,
            `已保存 ${slotId}${whereLabel} — ${currentYear}年 ${formatSeason(currentSeason, lang)}（${formatNum(byteLen, 0, lang)} B TTD2）。`,
          ),
          errorCode: null,
        });
        query.refetch();
      } else if (reply.kind === "error") {
        playUiCue("refusal");
        setStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
      } else if (reply.kind === "sim_fault") {
        playUiCue("refusal");
        setStatus({ ok: false, message: reply.reason, errorCode: "sim_fault" });
      }
    } catch (err: unknown) {
      playUiCue("refusal");
      setStatus({ ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "save_failed" });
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
      const reply = base64 !== null
        ? await postCommand({ kind: "load_ttd2", base64_bytes: base64 })
        : await postCommand({ kind: "load_from_slot", slot_id: slotId });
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
    setBusy(true);
    setStatus(null);
    try {
      const reply = await postCommand({ kind: "delete_save_slot", slot_id: slotId });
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
      MEMORY_SLOT_STORE.delete(slotId);
      const delRes = await deleteOpfsSlot(slotId);
      await refreshLocalList();
      setConfirmSlotAction(null);
      query.refetch();
      if (!delRes.ok) {
        playUiCue("refusal");
        setStatus({
          ok: false,
          message: delRes.error ?? uiText(lang, `Failed to delete ${slotId}.`, `Không thể xóa ${slotId}.`, `删除 ${slotId} 失败。`),
          errorCode: "delete_failed",
        });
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

  const handleToggleObserver = async (): Promise<void> => {
    const cur = Boolean(obsQuery.data?.observer_mode);
    setBusy(true);
    const res = await dispatchWindowCommand({ kind: "set_observer_mode", enabled: !cur, detach: false });
    setBusy(false);
    setStatus(res);
    if (res.ok) {
      playUiCue("button_click");
      obsQuery.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  const handleOpenSettings = (): void => {
    playUiCue("button_click");
    onClose();
    if (typeof window !== "undefined") window.dispatchEvent(new CustomEvent("ttd:open-settings"));
  };

  const hasWorld = (worldQuery.data?.living_count ?? 0) > 0;
  const worldKnownEmpty = !worldQuery.loading && worldQuery.data !== null && worldQuery.data.living_count <= 0;
  const playthroughEnded = worldQuery.data?.playthrough_status === "ended";
  const canMutateWorld = hasWorld && !playthroughEnded && !busy;
  const handleResumeOrClose = (): void => {
    onClose();
    if (worldKnownEmpty && !activeOverlays.some((o) => o.id === "title_new_game")) {
      openOverlay("title_new_game");
    }
  };
  const localIdSet = new Set(localSlots.map((s) => s.slot_id));
  const memoryKeySet = desktopMode ? new Set<string>() : new Set(MEMORY_SLOT_STORE.keys());
  const mergedSlots = new Map<string, SaveSlotDto>();
  for (const s of query.data?.slots ?? []) {
    if (s.byte_len > 0) mergedSlots.set(s.slot_id, s);
  }
  for (const s of localSlots) {
    const existing = mergedSlots.get(s.slot_id);
    // Never allow a 0-byte orphan OPFS record to overwrite valid server metadata (`RC608-P1-15`).
    if (existing !== undefined && existing.byte_len > 0 && s.byte_len === 0) continue;
    mergedSlots.set(s.slot_id, s);
  }
  const slotList = Array.from(mergedSlots.values()).sort((a, b) =>
    a.slot_id.localeCompare(b.slot_id, undefined, { numeric: true }),
  );
  const curSettings = settingsQuery.data;
  const obsActive = Boolean(obsQuery.data?.observer_mode);

  return (
    <div style={BACKDROP_STYLE} role="presentation" onClick={busy ? undefined : handleResumeOrClose} data-testid="overlay-game_menu-backdrop">
      <div ref={dialogRef} className="ttd-kit-card-framed" style={FRAME_STYLE} role="dialog" aria-modal="true" aria-label={uiText(lang, "Game Menu", "Thực Đơn Trò Chơi", "游戏菜单")} data-testid="overlay-game_menu" onClick={(ev) => ev.stopPropagation()}>
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tl" />
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tr" />

        {/* Rosewood Header */}
        <div className="ttd-window-header" style={{ padding: "9px 14px", gap: 10 }}>
          <span className="ttd-kit-crest-socket" style={{ width: 40, height: 40, flexShrink: 0 }}>
            <img src="/assets/icons/ui/seal_thien_dao.png" alt="" width={26} height={26} style={{ objectFit: "contain" }} />
          </span>
          <h2 style={{ flex: 1, margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", color: "var(--ttd-gold-text)" }}>
            {uiText(lang, "Game Menu", "Thực Đơn Trò Chơi", "游戏菜单")}
          </h2>
          <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={handleOpenSettings} data-testid="btn-game-menu-settings">
            {uiText(lang, "Settings", "Cài Đặt", "设置")}
          </button>
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy} onClick={handleResumeOrClose} data-testid="btn-game-menu-resume">
            {uiText(lang, "Resume", "Tiếp tục", "继续")}
          </button>
        </div>

        {/* Warm Parchment Interior */}
        <div className="ttd-parchment-window" style={{ position: "relative", padding: "10px 14px 14px", overflowY: "auto", display: "flex", flexDirection: "column", gap: 9 }}>
          <img src={WATERMARK_BAGUA_URL} alt="" aria-hidden="true" style={{ position: "absolute", right: -30, bottom: -30, width: 200, height: 200, opacity: 0.05, objectFit: "contain", pointerEvents: "none" }} />

          {/* Quick Audio + Observer Strip (optimistic merged debounce + flush on unmount) */}
          <GameMenuAudioStrip
            lang={lang}
            settings={curSettings}
            obsActive={obsActive}
            hasWorld={hasWorld && !playthroughEnded}
            busy={busy}
            onToggleObserver={() => void handleToggleObserver()}
          />

          <div style={{ ...FILTER_ROW_STYLE, position: "relative", zIndex: 1 }}>
            {([
              ["saves", "Save / Load (TTD2)", "Lưu / Tải (TTD2)", "保存 / 读取 (TTD2)"],
              ["help", "Help & Hotkeys", "Phím Tắt", "帮助与快捷键"],
              ["credits", "Credits", "Thông Tin", "制作名单"],
            ] as const).map(([id, en, vi, zh]) => (
              <button
                key={id}
                type="button"
                className={`ttd-btn ttd-btn-compact ${tab === id ? "ttd-btn-active" : ""}`}
                data-testid={`game-menu-tab-${id}`}
                onClick={() => {
                  playUiCue("tab_switch");
                  setTab(id);
                }}
              >
                {uiText(lang, en, vi, zh)}
              </button>
            ))}
          </div>

          {status !== null && (
            <div style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={status.ok ? "status" : "alert"} data-testid="game-menu-status">
              {status.ok ? status.message : formatUserCommandError(status, lang)}
            </div>
          )}

          {tab === "saves" && (
            <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "TTD2 Save Slots", "Ô Lưu TTD2", "TTD2 存档槽位")}</span>
                {query.data !== null && <span style={SUBTLE_LABEL_STYLE}>{slotList.length} / {query.data.max_manual_slots}</span>}
              </h3>

              <div style={{ display: "flex", flexWrap: "wrap", gap: 6, alignItems: "center" }}>
                <UncontrolledTextInput id="game-menu-save-label" inputRef={labelRef} className="ttd-input" ariaLabel={uiText(lang, "Save slot label", "Nhãn ô lưu", "存档槽位名称")} placeholder={uiText(lang, "Save label...", "Tên bản lưu...", "存档备注名称...")} />
                <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={!canMutateWorld} data-testid="btn-save-slot-new" onClick={() => void handleSaveSlot()}>
                  {uiText(lang, "Save New Slot", "Lưu Ô Mới", "保存到新槽位")}
                </button>
                <input ref={fileInputRef} type="file" accept=".ttd2,.json,application/json" style={{ display: "none" }} onChange={(ev) => void handleFileImport(ev)} />
                <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid="btn-import-legacy-json" onClick={() => fileInputRef.current?.click()}>
                  {uiText(lang, "Import .ttd2 / JSON", "Nhập .ttd2 / JSON", "导入 .ttd2 / JSON")}
                </button>
              </div>

              <GameMenuSaveList
                slotList={slotList}
                localIdSet={localIdSet}
                memoryKeys={memoryKeySet}
                busy={busy}
                canSave={canMutateWorld}
                hasActiveWorld={hasWorld || worldQuery.loading}
                lang={lang}
                confirmSlotAction={confirmSlotAction}
                onSetConfirm={setConfirmSlotAction}
                onSave={(slotId) => void handleSaveSlot(slotId)}
                onLoad={(slotId) => void handleLoadSlot(slotId)}
                onExport={(slotId) => void handleExportSlot(slotId)}
                onDelete={(slotId) => void handleDeleteSlot(slotId)}
              />
            </section>
          )}

          {tab === "help" && (
            <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
              <h3 style={SECTION_TITLE_STYLE}><span>{uiText(lang, "Hotkeys & Shell Navigation", "Phím Tắt & Điều Hướng", "快捷键与界面导航")}</span></h3>
              <div style={{ display: "flex", flexDirection: "column", gap: 5, fontSize: "var(--ttd-text-compact)" }}>
                {HOTKEY_ROWS.map(([key, en, vi, zh]) => (
                  <div key={key} style={{ display: "flex", justifyContent: "space-between", gap: 10, borderBottom: "1px solid var(--ttd-parchment-border)", paddingBottom: 4 }}>
                    <span style={PILL_BADGE_STYLE}>{key}</span>
                    <span style={{ color: "var(--ttd-ink-dark)", textAlign: "right" }}>{uiText(lang, en, vi, zh)}</span>
                  </div>
                ))}
              </div>
            </section>
          )}

          {tab === "credits" && (
            <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
              <h3 style={SECTION_TITLE_STYLE}><span>{uiText(lang, "Credits & Licenses", "Thông Tin Tác Phẩm & Giấy Phép", "制作名单与许可")}</span></h3>
              <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", lineHeight: 1.55 }}>
                {uiText(
                  lang,
                  "Ten Thousand Daos (Vạn Đạo) — Xianxia Grand Strategy & Life Simulation built on Rust WASM / N-API SimHost, Three.js WebGLRenderer, and React Song-Ming Rosewood Shell.",
                  "Vạn Đạo (Ten Thousand Daos) — Trò chơi mô phỏng tu tiên đại chiến lược xây dựng trên nền tảng Rust WASM / N-API SimHost, Three.js WebGLRenderer và giao diện React Song-Ming Rosewood.",
                  "万道 (Ten Thousand Daos) — 基于 Rust WASM / N-API SimHost、Three.js WebGLRenderer 与 React 宋明红木界面构建的修仙大战略模拟游戏。",
                )}
              </p>
              <p style={{ margin: 0, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.5 }}>
                {uiText(
                  lang,
                  "Third-Party Fonts & Libraries: Literata, Cormorant Garamond, Noto Serif CJK SC, Noto Symbols 2 (SIL Open Font License 1.1); React, Three.js, Vite (MIT License).",
                  "Phông chữ & Thư viện bên thứ ba: Literata, Cormorant Garamond, Noto Serif CJK SC, Noto Symbols 2 (Giấy phép SIL OFL 1.1); React, Three.js, Vite (Giấy phép MIT).",
                  "第三方字体与库：Literata、Cormorant Garamond、Noto Serif CJK SC、Noto Symbols 2（SIL OFL 1.1 许可）；React、Three.js、Vite（MIT 许可）。",
                )}
              </p>
            </section>
          )}

          <img src="/assets/ui/ornaments/divider_brass_filigree.png" alt="" aria-hidden="true" style={{ width: "100%", height: 8, objectFit: "contain", opacity: 0.8 }} />

          <div style={{ ...FILTER_ROW_STYLE, position: "relative", zIndex: 1, justifyContent: "space-between" }}>
            <div style={FILTER_ROW_STYLE}>
              <button type="button" className={`ttd-btn ttd-btn-compact ${confirmRetire ? "ttd-btn-commit" : ""}`} disabled={!canMutateWorld} data-testid="btn-game-menu-retire" onClick={() => void (async () => {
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
              })()}>
                {confirmRetire ? uiText(lang, "Confirm Retire?", "Xác nhận ẩn cư?", "确认退隐？") : uiText(lang, "Retire Peacefully", "Ẩn Cư", "退隐归山")}
              </button>
              {confirmRetire && (
                <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setConfirmRetire(false)}>
                  {uiText(lang, "Cancel", "Hủy", "取消")}
                </button>
              )}
            </div>
            <div style={FILTER_ROW_STYLE}>
              <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid="btn-game-menu-return-title" onClick={() => { onClose(); openOverlay("title_new_game"); }}>
                {uiText(lang, "Return to Title", "Về Màn Hình Chính", "返回标题界面")}
              </button>
              {quitDesktop !== null && (
                <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy} data-testid="btn-game-menu-quit" onClick={() => quitDesktop()}>
                  {uiText(lang, "Quit", "Thoát", "退出")}
                </button>
              )}
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}

export default GameMenuOverlay;
