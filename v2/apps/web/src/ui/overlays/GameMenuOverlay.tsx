/**
 * Auto-registered `game_menu` pause overlay (`zLayer: "modal"`).
 *
 * Provides Save/Load `TTD2` slots backed by `SaveSlotsView` + `SaveToSlot` (real
 * `TTD2` base64 bytes stored via OPFS with in-memory fallback), `LoadTtd2` restore,
 * `DeleteSaveSlot`, legacy JSON import (`ImportGodotJson`), Help/Hotkeys, Credits,
 * and Return to Title (`title_new_game` overlay) on the single shared `PortGameClient`.
 */

import { useRef, useState, type ChangeEvent, type CSSProperties } from "react";
import type { SaveSlotDto, SaveSlotsView } from "@ttd/bridge-types";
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
  WindowTooltipPortal,
  formatNum,
  formatSeason,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../components/index.js";

export const overlay: OverlayMeta = {
  id: "game_menu",
  zLayer: "modal",
};

interface StoredSlotRecord {
  readonly slot: SaveSlotDto;
  readonly base64: string;
}

const MEMORY_SLOT_STORE = new Map<string, StoredSlotRecord>();
const OPFS_DIR_NAME = "ttd2_saves";

const BACKDROP_STYLE: CSSProperties = {
  position: "fixed",
  inset: 0,
  backgroundColor: "var(--ttd-backdrop)",
  display: "flex",
  alignItems: "center",
  justifyContent: "center",
  zIndex: 82,
  pointerEvents: "auto",
};

const MODAL_STYLE: CSSProperties = {
  width: 620,
  maxWidth: "calc(100vw - 24px)",
  maxHeight: "calc(100vh - 40px)",
  display: "flex",
  flexDirection: "column",
  gap: 10,
  padding: "14px 16px",
  overflowY: "auto",
};

const HOTKEY_ROWS: ReadonlyArray<readonly [string, string, string]> = [
  ["C / I / S", "Character / Items / Sect", "Nhân vật / Hành trang / Tông môn"],
  ["P / R / M", "Provinces / Rankings / Market", "Châu quận / Bảng xếp hạng / Phường thị"],
  ["J / N / L", "Quests / News / Relationships", "Nhiệm vụ / Tin tức / Nhân duyên"],
  ["T", "Dao Do Constellation & 301-Way", "Đạo Đồ & Tam Bách Nhất Đạo"],
  ["A / U / F / Y", "Abode / Auction / Refining / Talismans", "Động phủ / Đấu giá / Luyện khí / Chế phù"],
  ["B / V", "Beasts & Colonies / Barter", "Linh thú & Trùng bầy / Trao đổi"],
  ["K / X / E / W", "Finder / Codex / Economy / Legends", "Danh lục / Điển tịch / Kinh tế / Truyền kỳ"],
  ["F1", "Wiki (suspends full screen)", "Bách khoa (tạm ẩn toàn màn hình)"],
  ["Esc", "Unwind stack / Open Game Menu", "Đóng tầng trên cùng / Mở thực đơn"],
];

type MenuTab = "saves" | "help" | "credits";

async function writeOpfsSlot(slotId: string, base64: string): Promise<void> {
  if (typeof navigator === "undefined" || typeof navigator.storage?.getDirectory !== "function") {
    return;
  }
  try {
    const root = await navigator.storage.getDirectory();
    const dir = await root.getDirectoryHandle(OPFS_DIR_NAME, { create: true });
    const fh = await dir.getFileHandle(`${slotId}.ttd2.b64`, { create: true });
    const writable = await fh.createWritable();
    await writable.write(base64);
    await writable.close();
  } catch {
    // Graceful fallback to MEMORY_SLOT_STORE in restricted headless/private contexts.
  }
}

async function readOpfsSlot(slotId: string): Promise<string | null> {
  if (typeof navigator === "undefined" || typeof navigator.storage?.getDirectory !== "function") {
    return null;
  }
  try {
    const root = await navigator.storage.getDirectory();
    const dir = await root.getDirectoryHandle(OPFS_DIR_NAME, { create: false });
    const fh = await dir.getFileHandle(`${slotId}.ttd2.b64`, { create: false });
    const file = await fh.getFile();
    const text = await file.text();
    return text.length > 0 ? text : null;
  } catch {
    return null;
  }
}

async function deleteOpfsSlot(slotId: string): Promise<void> {
  if (typeof navigator === "undefined" || typeof navigator.storage?.getDirectory !== "function") {
    return;
  }
  try {
    const root = await navigator.storage.getDirectory();
    const dir = await root.getDirectoryHandle(OPFS_DIR_NAME, { create: false });
    await dir.removeEntry(`${slotId}.ttd2.b64`);
  } catch {
    // Ignore missing entries.
  }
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
  const [slotCounter, setSlotCounter] = useState<number>(() => MEMORY_SLOT_STORE.size + 1);

  const query = useWindowQuery<SaveSlotsView & { readonly kind: "save_slots" }>(
    "save_slots",
    { kind: "save_slots" },
  );

  const refreshLocalList = (): void => {
    setLocalSlots(Array.from(MEMORY_SLOT_STORE.values()).map((r) => r.slot));
  };

  const handleSaveSlot = async (explicitSlotId?: string): Promise<void> => {
    const slotId = explicitSlotId ?? `slot_${slotCounter}`;
    const rawLabel = labelRef.current?.value.trim() ?? "";
    const label = rawLabel.length > 0 ? rawLabel : `${slotId}`;
    setBusy(true);
    setStatus(null);
    try {
      const reply = await postCommand({ kind: "save_to_slot", slot_id: slotId, label });
      if (reply.kind === "save_snapshot") {
        await writeOpfsSlot(slotId, reply.ttd2_base64);
        const nowYear = query.data?.slots[0]?.year ?? 0;
        const nowSeason = query.data?.slots[0]?.season ?? 0;
        const seed = query.data?.active_seed ?? "0";
        MEMORY_SLOT_STORE.set(slotId, {
          base64: reply.ttd2_base64,
          slot: {
            slot_id: slotId,
            label,
            year: nowYear,
            season: nowSeason,
            seed,
            byte_len: reply.raw_len,
            schema_version: 1,
            is_autosave: false,
          },
        });
        refreshLocalList();
        if (explicitSlotId === undefined) setSlotCounter((n) => n + 1);
        setStatus({
          ok: true,
          message: uiText(
            lang,
            `Saved ${slotId} (${formatNum(reply.raw_len, 0)} B raw TTD2).`,
            `Đã lưu ${slotId} (${formatNum(reply.raw_len, 0)} B TTD2).`,
          ),
          errorCode: null,
        });
        query.refetch();
      } else if (reply.kind === "error") {
        setStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
      } else {
        setStatus({ ok: false, message: `Unexpected reply: ${reply.kind}`, errorCode: "unexpected_reply" });
      }
    } catch (err: unknown) {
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
      if (base64 !== null) {
        const reply = await postCommand({ kind: "load_ttd2", base64_bytes: base64 });
        if (reply.kind === "world_summary") {
          bumpRevision();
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
          setStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
        }
      } else {
        const reply = await postCommand({ kind: "load_from_slot", slot_id: slotId });
        if (reply.kind === "error") {
          setStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
        }
      }
    } catch (err: unknown) {
      setStatus({ ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "load_failed" });
    } finally {
      setBusy(false);
    }
  };

  const handleDeleteSlot = async (slotId: string): Promise<void> => {
    setBusy(true);
    setStatus(null);
    try {
      await postCommand({ kind: "delete_save_slot", slot_id: slotId });
      MEMORY_SLOT_STORE.delete(slotId);
      await deleteOpfsSlot(slotId);
      refreshLocalList();
      setStatus({
        ok: true,
        message: uiText(lang, `Deleted ${slotId}.`, `Đã xóa ${slotId}.`),
        errorCode: null,
      });
    } catch (err: unknown) {
      setStatus({ ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "delete_failed" });
    } finally {
      setBusy(false);
    }
  };

  const handleJsonImport = async (ev: ChangeEvent<HTMLInputElement>): Promise<void> => {
    const file = ev.target.files?.[0];
    ev.target.value = "";
    if (file === undefined) return;
    setBusy(true);
    setStatus(null);
    try {
      const jsonText = await file.text();
      const reply = await postCommand({ kind: "import_godot_json", json: jsonText });
      if (reply.kind === "world_summary") {
        bumpRevision();
        setStatus({
          ok: true,
          message: uiText(
            lang,
            `Imported legacy JSON (${reply.living_count.toLocaleString("en-US")} living).`,
            `Đã nhập JSON cũ (${reply.living_count.toLocaleString("en-US")} tu sĩ).`,
          ),
          errorCode: null,
        });
      } else if (reply.kind === "error") {
        setStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
      }
    } catch (err: unknown) {
      setStatus({ ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "import_failed" });
    } finally {
      setBusy(false);
    }
  };

  const handleReturnTitle = (): void => {
    onClose();
    openOverlay("title_new_game");
  };

  const handleRetire = async (): Promise<void> => {
    setBusy(true);
    try {
      const reply = await postCommand({ kind: "end_playthrough", retire_peacefully: true });
      if (reply.kind === "action_ack") {
        setStatus({ ok: true, message: reply.message, errorCode: null });
      } else if (reply.kind === "error") {
        setStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
      }
    } finally {
      setBusy(false);
    }
  };

  const mergedSlots = new Map<string, SaveSlotDto>();
  for (const s of query.data?.slots ?? []) mergedSlots.set(s.slot_id, s);
  for (const s of localSlots) mergedSlots.set(s.slot_id, s);
  const slotList = Array.from(mergedSlots.values());

  return (
    <div style={BACKDROP_STYLE} role="presentation" onClick={onClose} data-testid="overlay-game_menu-backdrop">
      <WindowTooltipPortal />
      <div
        className="ttd-panel"
        style={MODAL_STYLE}
        role="dialog"
        aria-modal="true"
        aria-label={uiText(lang, "Game Menu", "Thực Đơn Trò Chơi")}
        data-testid="overlay-game_menu"
        onClick={(ev) => ev.stopPropagation()}
      >
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
          <h2
            style={{
              margin: 0,
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-heading)",
              color: "var(--ttd-brass)",
            }}
          >
            {uiText(lang, "Game Menu", "Thực Đơn Trò Chơi")}
          </h2>
          <button type="button" className="ttd-btn ttd-btn-compact" onClick={onClose} data-testid="btn-game-menu-resume">
            {uiText(lang, "Resume", "Tiếp tục")}
          </button>
        </div>

        <div style={FILTER_ROW_STYLE}>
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
              onClick={() => setTab(id)}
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
          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "TTD2 Save Slots", "Ô Lưu TTD2")}</span>
              {query.data !== null && (
                <span style={SUBTLE_LABEL_STYLE}>
                  {slotList.length} / {query.data.max_manual_slots}
                </span>
              )}
            </h3>

            <div style={{ display: "flex", flexWrap: "wrap", gap: 6, alignItems: "center" }}>
              <UncontrolledTextInput
                id="game-menu-save-label"
                inputRef={labelRef}
                className="ttd-input"
                ariaLabel={uiText(lang, "Save slot label", "Nhãn ô lưu")}
                placeholder={uiText(lang, "Save label (Vietnamese safe)...", "Tên bản lưu...")}
              />
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busy}
                data-testid="btn-save-slot-new"
                onClick={() => void handleSaveSlot()}
              >
                {uiText(lang, "Save New Slot", "Lưu Ô Mới")}
              </button>
              <input
                ref={fileInputRef}
                type="file"
                accept=".json,application/json"
                style={{ display: "none" }}
                onChange={(ev) => void handleJsonImport(ev)}
              />
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy}
                data-testid="btn-import-legacy-json"
                onClick={() => fileInputRef.current?.click()}
              >
                {uiText(lang, "Import JSON", "Nhập JSON")}
              </button>
            </div>

            <div style={LIST_STACK_STYLE} data-testid="save-slots-list">
              {slotList.map((slot) => (
                <div
                  key={slot.slot_id}
                  data-testid={`save-slot-${slot.slot_id}`}
                  style={{
                    display: "flex",
                    flexWrap: "wrap",
                    alignItems: "center",
                    justifyContent: "space-between",
                    gap: 8,
                    padding: "6px 8px",
                    border: "1px solid var(--ttd-tile-edge)",
                    borderRadius: 3,
                    backgroundColor: "var(--ttd-recess)",
                    fontSize: "var(--ttd-text-compact)",
                  }}
                >
                  <div style={{ minWidth: 160, flex: 1 }}>
                    <strong style={{ color: "var(--ttd-parchment)" }}>{slot.label}</strong>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                      {slot.slot_id} · Y{slot.year} {formatSeason(slot.season, lang)} · {uiText(lang, "Seed", "Hạt giống")} {slot.seed}
                      {slot.byte_len > 0 ? ` · ${formatNum(slot.byte_len, 0)} B` : ""}
                    </div>
                  </div>
                  <div style={FILTER_ROW_STYLE}>
                    {slot.is_autosave && <span style={PILL_BADGE_STYLE}>Auto</span>}
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busy}
                      data-testid={`btn-save-overwrite-${slot.slot_id}`}
                      onClick={() => void handleSaveSlot(slot.slot_id)}
                    >
                      {uiText(lang, "Save", "Lưu")}
                    </button>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busy}
                      data-testid={`btn-load-slot-${slot.slot_id}`}
                      onClick={() => void handleLoadSlot(slot.slot_id)}
                    >
                      {uiText(lang, "Load", "Tải")}
                    </button>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busy}
                      data-testid={`btn-delete-slot-${slot.slot_id}`}
                      onClick={() => void handleDeleteSlot(slot.slot_id)}
                    >
                      {uiText(lang, "Delete", "Xóa")}
                    </button>
                  </div>
                </div>
              ))}
            </div>
          </section>
        )}

        {tab === "help" && (
          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Hotkeys & Shell Navigation", "Phím Tắt & Điều Hướng")}</span>
            </h3>
            <div style={{ display: "flex", flexDirection: "column", gap: 5, fontSize: "var(--ttd-text-compact)" }}>
              {HOTKEY_ROWS.map(([key, en, vi]) => (
                <div
                  key={key}
                  style={{
                    display: "flex",
                    justifyContent: "space-between",
                    gap: 10,
                    borderBottom: "1px solid var(--ttd-tile-edge)",
                    paddingBottom: 4,
                  }}
                >
                  <span style={PILL_BADGE_STYLE}>{key}</span>
                  <span style={{ color: "var(--ttd-parchment)", textAlign: "right" }}>
                    {uiText(lang, en, vi)}
                  </span>
                </div>
              ))}
            </div>
          </section>
        )}

        {tab === "credits" && (
          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Credits", "Thông Tin Tác Phẩm")}</span>
            </h3>
            <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-parchment)", lineHeight: 1.5 }}>
              {uiText(
                lang,
                "Ten Thousand Daos (Vạn Đạo) — Xianxia Grand Strategy & Life Simulation built on Rust WASM / N-API SimHost, Three.js WebGLRenderer, and React Rosewood Shell.",
                "Vạn Đạo (Ten Thousand Daos) — Trò chơi mô phỏng tu tiên đại chiến lược xây dựng trên nền tảng Rust WASM / N-API SimHost, Three.js WebGLRenderer và giao diện React Rosewood.",
              )}
            </p>
          </section>
        )}

        <div style={{ ...FILTER_ROW_STYLE, justifyContent: "space-between", paddingTop: 8, borderTop: "1px solid var(--ttd-gilt)" }}>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={busy}
            data-testid="btn-game-menu-retire"
            onClick={() => void handleRetire()}
          >
            {uiText(lang, "Retire Peacefully", "Ẩn Cư")}
          </button>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            data-testid="btn-game-menu-return-title"
            onClick={handleReturnTitle}
          >
            {uiText(lang, "Return to Title", "Về Màn Hình Chính")}
          </button>
        </div>
      </div>
    </div>
  );
}

export default GameMenuOverlay;
