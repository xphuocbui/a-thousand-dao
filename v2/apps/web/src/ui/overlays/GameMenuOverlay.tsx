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
  SettingsPatch,
  SettingsView,
  WorldSummaryView,
} from "@ttd/bridge-types";
import { getAudioRuntime, playUiCue } from "../../audio/index.js";
import { useSimSession } from "../hud/use_world_session.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  WATERMARK_BAGUA_URL,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatNum,
  formatSeason,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../components/index.js";
import {
  MEMORY_SLOT_STORE,
  deleteOpfsSlot,
  downloadTtd2File,
  fileToBase64,
  getDesktopQuitFn,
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
  zIndex: 82,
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

const HOTKEY_ROWS: ReadonlyArray<readonly [string, string, string]> = [
  ["C / I / S", "Character / Items / Sect", "Nhân vật / Hành trang / Tông môn"],
  ["P / R / M", "Provinces / Rankings / Market", "Châu quận / Bảng xếp hạng / Phường thị"],
  ["J / N / L", "Quests / News / Relationships", "Nhiệm vụ / Tin tức / Nhân duyên"],
  ["T", "Dao Do Constellation & 301-Way", "Đạo Đồ & Tam Bách Nhất Đạo"],
  ["A / U / F / Y", "Abode / Auction / Refining / Talismans", "Động phủ / Đấu giá / Luyện khí / Chế phù"],
  ["B / V", "Beasts & Colonies / Barter", "Linh thú & Trùng bầy / Trao đổi"],
  ["K / X / E / W", "Finder / Codex / Economy / Legends", "Danh lục / Điển tịch / Kinh tế / Truyền kỳ"],
  ["O / G", "Observer Journal / God Mode", "Nhật ký quan sát / Thiên Đạo"],
  ["F1 / Esc", "Wiki / Unwind or Game Menu", "Bách khoa / Đóng tầng hoặc Thực đơn"],
];

type MenuTab = "saves" | "help" | "credits";

function emptySettingsPatch(overrides: Partial<SettingsPatch>): SettingsPatch {
  return {
    locale: null,
    audio_mute: null,
    audio_master: null,
    audio_music: null,
    audio_ambience: null,
    audio_sfx: null,
    audio_ui: null,
    tooltip_delay: null,
    tooltip_lock_delay: null,
    tooltip_close_grace: null,
    tooltip_warm_window: null,
    tooltip_depth_max: null,
    tooltip_lock: null,
    reduced_motion: null,
    colorblind: null,
    fighter_style: null,
    ...overrides,
  };
}

function GameMenuOverlay({ onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const { postCommand, openOverlay, bumpRevision } = useSimSession();
  const [tab, setTab] = useState<MenuTab>("saves");
  const [localSlots, setLocalSlots] = useState<readonly SaveSlotDto[]>(() =>
    Array.from(MEMORY_SLOT_STORE.values()).map((r) => r.slot),
  );
  const [busy, setBusy] = useState(false);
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
    for (const k of MEMORY_SLOT_STORE.keys()) existingIds.add(k);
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
        const meta: SaveSlotDto = {
          slot_id: slotId,
          label,
          year: currentYear,
          season: currentSeason,
          seed: query.data?.active_seed ?? "0",
          byte_len: reply.raw_len,
          schema_version: 1,
          is_autosave: slotId.startsWith("autosave_"),
        };
        const writeRes = await writeOpfsSlot(slotId, reply.ttd2_base64, meta);
        MEMORY_SLOT_STORE.set(slotId, {
          base64: reply.ttd2_base64,
          slot: meta,
        });
        await refreshLocalList();
        if (!writeRes.ok) {
          playUiCue("refusal");
          setStatus({
            ok: false,
            message: uiText(
              lang,
              `Failed to persist ${slotId} to disk (${writeRes.error ?? "storage error"}). Snapshot kept in memory only.`,
              `Không thể lưu bền vững ${slotId} (${writeRes.error ?? "lỗi lưu trữ"}). Bản lưu chỉ tạm giữ trong bộ nhớ.`,
            ),
            errorCode: "persist_failed",
          });
          return;
        }
        playUiCue("save_ok");
        const whereLabel = writeRes.backend === "localStorage" ? " (localStorage)" : "";
        setStatus({
          ok: true,
          message: uiText(
            lang,
            `Saved ${slotId}${whereLabel} — Y${currentYear} ${formatSeason(currentSeason, lang)} (${formatNum(reply.raw_len, 0)} B TTD2).`,
            `Đã lưu ${slotId}${whereLabel} — N${currentYear} ${formatSeason(currentSeason, lang)} (${formatNum(reply.raw_len, 0)} B TTD2).`,
          ),
          errorCode: null,
        });
        query.refetch();
      } else if (reply.kind === "error") {
        playUiCue("refusal");
        setStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
      }
    } catch (err: unknown) {
      playUiCue("refusal");
      setStatus({ ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "save_failed" });
    } finally {
      setBusy(false);
    }
  };

  const handleLoadSlot = async (slotId: string): Promise<void> => {
    setBusy(true);
    setStatus(null);
    try {
      const base64 = MEMORY_SLOT_STORE.get(slotId)?.base64 ?? (await readOpfsSlot(slotId));
      const reply = base64 !== null
        ? await postCommand({ kind: "load_ttd2", base64_bytes: base64 })
        : await postCommand({ kind: "load_from_slot", slot_id: slotId });
      if (reply.kind === "world_summary") {
        bumpRevision();
        playUiCue("save_ok");
        setStatus({
          ok: true,
          message: uiText(
            lang,
            `Loaded ${slotId} (Y${reply.year} ${formatSeason(reply.season, lang)}).`,
            `Đã tải ${slotId} (N${reply.year} ${formatSeason(reply.season, lang)}).`,
          ),
          errorCode: null,
        });
      } else if (reply.kind === "error") {
        playUiCue("refusal");
        setStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
      }
    } catch (err: unknown) {
      playUiCue("refusal");
      setStatus({ ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "load_failed" });
    } finally {
      setBusy(false);
    }
  };

  const handleExportSlot = async (slotId: string): Promise<void> => {
    const base64 = MEMORY_SLOT_STORE.get(slotId)?.base64 ?? (await readOpfsSlot(slotId));
    if (base64 === null) {
      playUiCue("refusal");
      setStatus({ ok: false, message: uiText(lang, "No local TTD2 bytes cached for export.", "Chưa có dữ liệu TTD2 để xuất."), errorCode: "export_missing" });
      return;
    }
    const ok = downloadTtd2File(slotId, base64);
    playUiCue(ok ? "save_ok" : "refusal");
    setStatus({
      ok,
      message: ok ? uiText(lang, `Exported ${slotId}.ttd2.`, `Đã xuất ${slotId}.ttd2.`) : uiText(lang, "Export unavailable.", "Không thể xuất tệp."),
      errorCode: ok ? null : "export_failed",
    });
  };

  const handleDeleteSlot = async (slotId: string): Promise<void> => {
    setBusy(true);
    setStatus(null);
    try {
      await postCommand({ kind: "delete_save_slot", slot_id: slotId });
      MEMORY_SLOT_STORE.delete(slotId);
      await deleteOpfsSlot(slotId);
      await refreshLocalList();
      playUiCue("button_click");
      setStatus({ ok: true, message: uiText(lang, `Deleted ${slotId}.`, `Đã xóa ${slotId}.`), errorCode: null });
    } catch (err: unknown) {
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
        bumpRevision();
        playUiCue("save_ok");
        setStatus({
          ok: true,
          message: uiText(
            lang,
            `Imported ${file.name} (${reply.living_count.toLocaleString("en-US")} living).`,
            `Đã nhập ${file.name} (${reply.living_count.toLocaleString("en-US")} tu sĩ).`,
          ),
          errorCode: null,
        });
      } else if (reply.kind === "error") {
        playUiCue("refusal");
        setStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
      }
    } catch (err: unknown) {
      playUiCue("refusal");
      setStatus({ ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "import_failed" });
    } finally {
      setBusy(false);
    }
  };

  const patchAudio = (overrides: Partial<SettingsPatch>): void => {
    const rt = getAudioRuntime();
    if (overrides.audio_mute !== null && overrides.audio_mute !== undefined) rt.engine.setMasterMute(overrides.audio_mute);
    if (overrides.audio_master !== null && overrides.audio_master !== undefined) rt.engine.setBusVolumePct("Master", overrides.audio_master);
    if (overrides.audio_music !== null && overrides.audio_music !== undefined) rt.engine.setBusVolumePct("Music", overrides.audio_music);
    if (overrides.audio_sfx !== null && overrides.audio_sfx !== undefined) rt.engine.setBusVolumePct("SFX", overrides.audio_sfx);
    void dispatchWindowCommand({ kind: "update_settings", settings: emptySettingsPatch(overrides) }).then(() => {
      settingsQuery.refetch();
    });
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

  const mergedSlots = new Map<string, SaveSlotDto>();
  for (const s of query.data?.slots ?? []) mergedSlots.set(s.slot_id, s);
  for (const s of localSlots) mergedSlots.set(s.slot_id, s);
  const slotList = Array.from(mergedSlots.values());
  const curSettings = settingsQuery.data;
  const obsActive = Boolean(obsQuery.data?.observer_mode);

  return (
    <div style={BACKDROP_STYLE} role="presentation" onClick={onClose} data-testid="overlay-game_menu-backdrop">
      <WindowTooltipPortal />
      <div className="ttd-kit-card-framed" style={FRAME_STYLE} role="dialog" aria-modal="true" aria-label={uiText(lang, "Game Menu", "Thực Đơn Trò Chơi")} data-testid="overlay-game_menu" onClick={(ev) => ev.stopPropagation()}>
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tl" />
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tr" />

        {/* Rosewood Header */}
        <div className="ttd-window-header" style={{ padding: "9px 14px", gap: 10 }}>
          <span className="ttd-kit-crest-socket" style={{ width: 40, height: 40, flexShrink: 0 }}>
            <img src="/assets/icons/ui/seal_thien_dao.png" alt="" width={26} height={26} style={{ objectFit: "contain" }} />
          </span>
          <h2 style={{ flex: 1, margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", color: "var(--ttd-gold-text)" }}>
            {uiText(lang, "Game Menu", "Thực Đơn Trò Chơi")}
          </h2>
          <button type="button" className="ttd-btn ttd-btn-compact" onClick={handleOpenSettings} data-testid="btn-game-menu-settings">
            {uiText(lang, "Settings", "Cài Đặt")}
          </button>
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" onClick={onClose} data-testid="btn-game-menu-resume">
            {uiText(lang, "Resume", "Tiếp tục")}
          </button>
        </div>

        {/* Warm Parchment Interior */}
        <div className="ttd-parchment-window" style={{ position: "relative", padding: "10px 14px 14px", overflowY: "auto", display: "flex", flexDirection: "column", gap: 9 }}>
          <img src={WATERMARK_BAGUA_URL} alt="" aria-hidden="true" style={{ position: "absolute", right: -30, bottom: -30, width: 200, height: 200, opacity: 0.05, objectFit: "contain", pointerEvents: "none" }} />

          {/* Quick Audio + Observer Strip */}
          <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
            <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${obsActive ? "ttd-btn-active" : ""}`}
                disabled={busy}
                style={{ display: "inline-flex", alignItems: "center", gap: 5 }}
                onClick={() => void handleToggleObserver()}
              >
                <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={15} height={15} />
                {obsActive ? uiText(lang, "Observer: ON", "Quan Sát: BẬT") : uiText(lang, "Observer: OFF", "Quan Sát: TẮT")}
              </button>
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${curSettings?.audio_mute ? "ttd-btn-commit" : ""}`}
                onClick={() => patchAudio({ audio_mute: !(curSettings?.audio_mute ?? false) })}
              >
                {curSettings?.audio_mute ? uiText(lang, "Unmute Audio", "Bật Âm Thanh") : uiText(lang, "Mute Audio", "Tắt Âm Thanh")}
              </button>
              <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                <img src="/assets/icons/ui/badge_lock_brass.png" alt="" width={14} height={14} />
                {uiText(lang, "Ironman-safe slots", "Ô lưu an toàn")}
              </span>
            </div>
            {curSettings !== null && (
              <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 8, fontSize: "var(--ttd-text-xs)" }}>
                {([
                  ["Master", curSettings.audio_master, (v: number) => patchAudio({ audio_master: v })],
                  ["Music", curSettings.audio_music, (v: number) => patchAudio({ audio_music: v })],
                  ["SFX", curSettings.audio_sfx, (v: number) => patchAudio({ audio_sfx: v })],
                ] as const).map(([label, val, onChange]) => (
                  <label key={label} style={{ display: "flex", alignItems: "center", gap: 4 }}>
                    <span style={{ minWidth: 38, color: "var(--ttd-ink-dark)", fontWeight: 600 }}>{label}</span>
                    <input type="range" min={0} max={100} value={val} style={{ flex: 1, minWidth: 0 }} onChange={(ev) => onChange(Number(ev.currentTarget.value))} />
                  </label>
                ))}
              </div>
            )}
          </section>

          <div style={{ ...FILTER_ROW_STYLE, position: "relative", zIndex: 1 }}>
            {([
              ["saves", "Save / Load (TTD2)", "Lưu / Tải (TTD2)"],
              ["help", "Help & Hotkeys", "Phím Tắt"],
              ["credits", "Credits", "Thông Tin"],
            ] as const).map(([id, en, vi]) => (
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
                {uiText(lang, en, vi)}
              </button>
            ))}
          </div>

          {status !== null && (
            <div style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={status.ok ? "status" : "alert"} data-testid="game-menu-status">
              {status.errorCode !== null ? `${status.errorCode}: ` : ""}
              {status.message}
            </div>
          )}

          {tab === "saves" && (
            <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "TTD2 Save Slots", "Ô Lưu TTD2")}</span>
                {query.data !== null && <span style={SUBTLE_LABEL_STYLE}>{slotList.length} / {query.data.max_manual_slots}</span>}
              </h3>

              <div style={{ display: "flex", flexWrap: "wrap", gap: 6, alignItems: "center" }}>
                <UncontrolledTextInput id="game-menu-save-label" inputRef={labelRef} className="ttd-input" ariaLabel={uiText(lang, "Save slot label", "Nhãn ô lưu")} placeholder={uiText(lang, "Save label (Vietnamese safe)...", "Tên bản lưu...")} />
                <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy} data-testid="btn-save-slot-new" onClick={() => void handleSaveSlot()}>
                  {uiText(lang, "Save New Slot", "Lưu Ô Mới")}
                </button>
                <input ref={fileInputRef} type="file" accept=".ttd2,.json,application/json" style={{ display: "none" }} onChange={(ev) => void handleFileImport(ev)} />
                <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid="btn-import-legacy-json" onClick={() => fileInputRef.current?.click()}>
                  {uiText(lang, "Import .ttd2 / JSON", "Nhập .ttd2 / JSON")}
                </button>
              </div>

              <div style={LIST_STACK_STYLE} data-testid="save-slots-list">
                {slotList.map((slot) => (
                  <div
                    key={slot.slot_id}
                    data-testid={`save-slot-${slot.slot_id}`}
                    style={{ display: "flex", flexWrap: "wrap", alignItems: "center", justifyContent: "space-between", gap: 8, padding: "6px 8px", border: "1px solid var(--ttd-parchment-border)", borderRadius: 3, backgroundColor: "var(--ttd-parchment-light)", fontSize: "var(--ttd-text-compact)" }}
                  >
                    <div style={{ minWidth: 160, flex: 1 }}>
                      <strong style={{ color: "var(--ttd-ink-dark)" }}>{slot.label}</strong>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                        {slot.slot_id} · Y{slot.year} {formatSeason(slot.season, lang)} · {uiText(lang, "Seed", "Hạt giống")} {slot.seed}
                        {slot.byte_len > 0 ? ` · ${formatNum(slot.byte_len, 0)} B` : ""}
                      </div>
                    </div>
                    <div style={FILTER_ROW_STYLE}>
                      {slot.is_autosave && <span style={PILL_BADGE_STYLE}>Auto</span>}
                      <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid={`btn-save-overwrite-${slot.slot_id}`} onClick={() => void handleSaveSlot(slot.slot_id)}>
                        {uiText(lang, "Save", "Lưu")}
                      </button>
                      <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid={`btn-load-slot-${slot.slot_id}`} onClick={() => void handleLoadSlot(slot.slot_id)}>
                        {uiText(lang, "Load", "Tải")}
                      </button>
                      <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => void handleExportSlot(slot.slot_id)}>
                        {uiText(lang, "Export", "Xuất")}
                      </button>
                      <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid={`btn-delete-slot-${slot.slot_id}`} onClick={() => void handleDeleteSlot(slot.slot_id)}>
                        {uiText(lang, "Delete", "Xóa")}
                      </button>
                    </div>
                  </div>
                ))}
              </div>
            </section>
          )}

          {tab === "help" && (
            <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
              <h3 style={SECTION_TITLE_STYLE}><span>{uiText(lang, "Hotkeys & Shell Navigation", "Phím Tắt & Điều Hướng")}</span></h3>
              <div style={{ display: "flex", flexDirection: "column", gap: 5, fontSize: "var(--ttd-text-compact)" }}>
                {HOTKEY_ROWS.map(([key, en, vi]) => (
                  <div key={key} style={{ display: "flex", justifyContent: "space-between", gap: 10, borderBottom: "1px solid var(--ttd-parchment-border)", paddingBottom: 4 }}>
                    <span style={PILL_BADGE_STYLE}>{key}</span>
                    <span style={{ color: "var(--ttd-ink-dark)", textAlign: "right" }}>{uiText(lang, en, vi)}</span>
                  </div>
                ))}
              </div>
            </section>
          )}

          {tab === "credits" && (
            <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
              <h3 style={SECTION_TITLE_STYLE}><span>{uiText(lang, "Credits", "Thông Tin Tác Phẩm")}</span></h3>
              <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", lineHeight: 1.55 }}>
                {uiText(
                  lang,
                  "Ten Thousand Daos (Vạn Đạo) — Xianxia Grand Strategy & Life Simulation built on Rust WASM / N-API SimHost, Three.js WebGLRenderer, and React Song-Ming Rosewood Shell.",
                  "Vạn Đạo (Ten Thousand Daos) — Trò chơi mô phỏng tu tiên đại chiến lược xây dựng trên nền tảng Rust WASM / N-API SimHost, Three.js WebGLRenderer và giao diện React Song-Ming Rosewood.",
                )}
              </p>
            </section>
          )}

          <img src="/assets/ui/ornaments/divider_brass_filigree.png" alt="" aria-hidden="true" style={{ width: "100%", height: 8, objectFit: "contain", opacity: 0.8 }} />

          <div style={{ ...FILTER_ROW_STYLE, position: "relative", zIndex: 1, justifyContent: "space-between" }}>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid="btn-game-menu-retire" onClick={() => void (async () => {
              setBusy(true);
              try {
                const reply = await postCommand({ kind: "end_playthrough", retire_peacefully: true });
                if (reply.kind === "action_ack") setStatus({ ok: true, message: reply.message, errorCode: null });
                else if (reply.kind === "error") setStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
              } finally {
                setBusy(false);
              }
            })()}>
              {uiText(lang, "Retire Peacefully", "Ẩn Cư")}
            </button>
            <div style={FILTER_ROW_STYLE}>
              <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" data-testid="btn-game-menu-return-title" onClick={() => { onClose(); openOverlay("title_new_game"); }}>
                {uiText(lang, "Return to Title", "Về Màn Hình Chính")}
              </button>
              {quitDesktop !== null && (
                <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => quitDesktop()}>
                  {uiText(lang, "Quit", "Thoát")}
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
