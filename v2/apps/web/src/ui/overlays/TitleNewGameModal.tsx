/**
 * Auto-registered `title_new_game` modal overlay (`zLayer: "modal"`).
 *
 * Drives Title / New Game flow from live `ViewReq::TitleState`: protagonist name and
 * world seed via Unikey/EVKey-safe `<UncontrolledTextInput>`, Origin / Spiritual Root /
 * Storyteller Preset selectors, observer start toggle, Continue/Load trigger, and
 * `Command::NewGame` dispatch on the shared `PortGameClient`.
 */

import { useRef, useState, type CSSProperties } from "react";
import type { TitleStateView } from "@ttd/bridge-types";
import { useSimSession } from "../hud/use_world_session.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  PlaceholderArt,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatSeason,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../components/index.js";

export const overlay: OverlayMeta = {
  id: "title_new_game",
  zLayer: "modal",
};

const BACKDROP_STYLE: CSSProperties = {
  position: "fixed",
  inset: 0,
  backgroundColor: "var(--ttd-backdrop)",
  display: "flex",
  alignItems: "center",
  justifyContent: "center",
  zIndex: 84,
  pointerEvents: "auto",
};

const MODAL_STYLE: CSSProperties = {
  width: 720,
  maxWidth: "calc(100vw - 24px)",
  maxHeight: "calc(100vh - 36px)",
  display: "flex",
  flexDirection: "column",
  gap: 10,
  padding: "16px 18px",
  overflowY: "auto",
};

const CHOICE_GRID_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "repeat(auto-fit, minmax(190px, 1fr))",
  gap: 8,
};

function choiceCardStyle(selected: boolean): CSSProperties {
  return {
    textAlign: "left",
    padding: "8px 10px",
    border: `1px solid ${selected ? "var(--ttd-amber-wood)" : "var(--ttd-tile-edge)"}`,
    borderRadius: 4,
    backgroundColor: selected ? "var(--ttd-gilt)" : "var(--ttd-recess)",
    color: "var(--ttd-bone)",
    cursor: "pointer",
    display: "flex",
    flexDirection: "column",
    gap: 4,
    fontFamily: "var(--ttd-font-body)",
  };
}

function TitleNewGameModal({ onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const { postCommand, openOverlay, bumpRevision } = useSimSession();
  const nameRef = useRef<HTMLInputElement | null>(null);
  const seedRef = useRef<HTMLInputElement | null>(null);
  const [originId, setOriginId] = useState<string>("");
  const [rootId, setRootId] = useState<string>("");
  const [presetId, setPresetId] = useState<string>("");
  const [observerStart, setObserverStart] = useState(false);
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);

  const query = useWindowQuery<TitleStateView & { readonly kind: "title_state" }>(
    "title_state",
    { kind: "title_state" },
  );

  const data = query.data;
  const activeOrigin = originId.length > 0 ? originId : (data?.origins[0]?.origin_id ?? "");
  const activeRoot = rootId.length > 0 ? rootId : (data?.roots[0]?.root_id ?? "");
  const activePreset =
    presetId.length > 0 ? presetId : (data?.storyteller_preset ?? data?.storyteller_presets[0]?.preset_id ?? "");

  const handleStartNewGame = async (): Promise<void> => {
    const cleanName = (nameRef.current?.value ?? "").normalize("NFC").trim();
    const rawSeed = (seedRef.current?.value ?? "").trim();
    const seed = /^\d+$/.test(rawSeed) ? rawSeed : (data?.current_seed ?? "7");

    setBusy(true);
    setStatus(null);
    try {
      const reply = await postCommand({
        kind: "new_game",
        seed,
        name: cleanName.length > 0 ? cleanName : uiText(lang, "Nameless Seeker", "Vô Danh Tu Sĩ"),
        origin_id: activeOrigin,
        root_id: activeRoot,
        observer_start: observerStart,
        storyteller_preset: activePreset,
      });
      if (reply.kind === "world_summary") {
        bumpRevision();
        setStatus({
          ok: true,
          message: uiText(
            lang,
            `Started new chronicle (${reply.living_count} living, seed ${seed}).`,
            `Đã khởi tạo thế giới mới (${reply.living_count} tu sĩ, hạt giống ${seed}).`,
          ),
          errorCode: null,
        });
      } else if (reply.kind === "error") {
        setStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
      }
    } catch (err: unknown) {
      setStatus({ ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "new_game_failed" });
    } finally {
      setBusy(false);
    }
  };

  const handleOpenSaves = (): void => {
    onClose();
    openOverlay("game_menu");
  };

  return (
    <div style={BACKDROP_STYLE} role="presentation" onClick={onClose} data-testid="overlay-title_new_game-backdrop">
      <div
        className="ttd-panel"
        style={MODAL_STYLE}
        role="dialog"
        aria-modal="true"
        aria-label={uiText(lang, "Ten Thousand Daos — New Chronicle", "Vạn Đạo — Khởi Tạo Hành Trình")}
        data-testid="overlay-title_new_game"
        onClick={(ev) => ev.stopPropagation()}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
          <PlaceholderArt width={56} height={56} label="EMBLEM" />
          <div style={{ flex: 1 }}>
            <h2
              style={{
                margin: 0,
                fontFamily: "var(--ttd-font-heading)",
                fontSize: "var(--ttd-text-title)",
                color: "var(--ttd-brass)",
              }}
            >
              {uiText(lang, "Ten Thousand Daos", "Vạn Đạo")}
            </h2>
            {data !== null && (
              <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
                {data.has_active_world
                  ? uiText(
                      lang,
                      `Active: ${data.active_player_name ?? "Observer"} · Y${data.current_year} ${formatSeason(data.current_season, lang)} (${data.playthrough_mode})`,
                      `Hiện hành: ${data.active_player_name ?? "Quan sát"} · N${data.current_year} ${formatSeason(data.current_season, lang)} (${data.playthrough_mode})`,
                    )
                  : uiText(lang, "No active world loaded yet.", "Chưa có thế giới nào đang mở.")}
              </div>
            )}
          </div>
          <div style={FILTER_ROW_STYLE}>
            <button type="button" className="ttd-btn ttd-btn-compact" onClick={handleOpenSaves} data-testid="btn-title-load-saves">
              {uiText(lang, "Load Save", "Tải Bản Lưu")}
            </button>
            <button type="button" className="ttd-btn ttd-btn-compact" onClick={onClose} data-testid="btn-title-continue">
              {data?.has_active_world ? uiText(lang, "Continue", "Tiếp Tục") : uiText(lang, "Close", "Đóng")}
            </button>
          </div>
        </div>

        {status !== null && (
          <div style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={status.ok ? "status" : "alert"} data-testid="title-command-status">
            {status.errorCode !== null ? `${status.errorCode}: ` : ""}
            {status.message}
          </div>
        )}

        {query.loading && data === null && (
          <div style={NOTICE_STYLE}>
            {uiText(lang, "Loading chronicle options...", "Đang tải tùy chọn khai cuộc...")}
          </div>
        )}

        {query.error !== null && (
          <div style={ERROR_NOTICE_STYLE} role="alert">
            {query.error}
          </div>
        )}

        {data !== null && (
          <div style={LIST_STACK_STYLE}>
            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Identity & World Seed", "Danh Xưng & Hạt Giống")}</span>
              </h3>
              <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1.3fr) minmax(0, 0.7fr)", gap: 8 }}>
                <label style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Protagonist Name", "Đạo Danh / Tên")}</span>
                  <UncontrolledTextInput
                    id="title-name-input"
                    inputRef={nameRef}
                    className="ttd-input"
                    defaultValue={data.active_player_name ?? ""}
                    ariaLabel={uiText(lang, "Protagonist name", "Tên nhân vật")}
                    placeholder={uiText(lang, "e.g. Nguyễn Thanh Vân", "VD: Nguyễn Thanh Vân")}
                  />
                </label>
                <label style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "World Seed", "Hạt giống thế giới")}</span>
                  <UncontrolledTextInput
                    id="title-seed-input"
                    inputRef={seedRef}
                    className="ttd-input"
                    defaultValue={data.current_seed}
                    ariaLabel={uiText(lang, "World seed", "Hạt giống thế giới")}
                    placeholder="7"
                  />
                </label>
              </div>
              <label style={{ display: "flex", alignItems: "center", gap: 8, fontSize: "var(--ttd-text-compact)", cursor: "pointer" }}>
                <input
                  type="checkbox"
                  checked={observerStart}
                  onChange={(ev) => setObserverStart(ev.target.checked)}
                />
                <span>{uiText(lang, "Start directly in Observer Mode", "Bắt đầu ở chế độ Quan Sát")}</span>
              </label>
            </section>

            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Origin", "Xuất Thân")}</span>
              </h3>
              <div style={CHOICE_GRID_STYLE}>
                {data.origins.map((orig) => (
                  <button
                    key={orig.origin_id}
                    type="button"
                    style={choiceCardStyle(activeOrigin === orig.origin_id)}
                    disabled={!orig.unlocked}
                    data-testid={`title-origin-${orig.origin_id}`}
                    onClick={() => {
                      setOriginId(orig.origin_id);
                      if (orig.root_hint !== null) setRootId(orig.root_hint);
                    }}
                  >
                    <strong style={{ color: "var(--ttd-amber-wood)", fontSize: "var(--ttd-text-small)" }}>
                      {orig.name}
                    </strong>
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-parchment)" }}>
                      {orig.summary}
                    </span>
                  </button>
                ))}
              </div>
            </section>

            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Spiritual Root", "Linh Căn")}</span>
              </h3>
              <div style={CHOICE_GRID_STYLE}>
                {data.roots.map((rt) => (
                  <button
                    key={rt.root_id}
                    type="button"
                    style={choiceCardStyle(activeRoot === rt.root_id)}
                    data-testid={`title-root-${rt.root_id}`}
                    onClick={() => setRootId(rt.root_id)}
                  >
                    <strong style={{ color: "var(--ttd-parchment)", fontSize: "var(--ttd-text-small)" }}>
                      {rt.name}
                    </strong>
                    <span style={PILL_BADGE_STYLE}>{rt.elements_label}</span>
                  </button>
                ))}
              </div>
            </section>

            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Storyteller Preset", "Người Kể Chuyện")}</span>
              </h3>
              <div style={CHOICE_GRID_STYLE}>
                {data.storyteller_presets.map((st) => (
                  <button
                    key={st.preset_id}
                    type="button"
                    style={choiceCardStyle(activePreset === st.preset_id)}
                    data-testid={`title-preset-${st.preset_id}`}
                    onClick={() => setPresetId(st.preset_id)}
                  >
                    <strong style={{ color: "var(--ttd-brass)", fontSize: "var(--ttd-text-small)" }}>
                      {st.name}
                    </strong>
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-parchment)" }}>
                      {st.summary}
                    </span>
                  </button>
                ))}
              </div>
            </section>

            <div style={{ display: "flex", justifyContent: "flex-end", gap: 8 }}>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busy}
                data-testid="btn-title-new-game"
                onClick={() => void handleStartNewGame()}
              >
                {uiText(lang, "Begin New Chronicle", "Khởi Hành Thế Giới Mới")}
              </button>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}

export default TitleNewGameModal;
