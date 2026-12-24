/**
 * Auto-registered `title_new_game` modal overlay (`zLayer: "modal"`).
 *
 * Authentic Song-Ming title & new chronicle creator with real painted assets:
 * - `/assets/art/ui_banners/thien_dao_header.png` hero banner
 * - `/assets/ui/ornaments/watermark_bagua.png` subtle backdrop watermark
 * - `/assets/icons/ui/seal_thien_dao.png` imperial seal crest
 * - Warm parchment Origin, Spiritual Root (element icons), and Storyteller Preset cards
 * - Unikey/EVKey-safe `<UncontrolledTextInput>`, Observer Mode start, Continue / Load / New Game.
 * Uses strictly painted art and CSS theme variables.
 */

import { useRef, useState, type CSSProperties } from "react";
import type { TitleStateView } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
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
  closeActiveWindowPanel,
  formatSeason,
  resolveBannerArt,
  resolveElementIcon,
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
  padding: 12,
  zIndex: 84,
  pointerEvents: "auto",
};

const FRAME_STYLE: CSSProperties = {
  position: "relative",
  width: 760,
  maxWidth: "calc(100vw - 24px)",
  maxHeight: "calc(100vh - 28px)",
  display: "flex",
  flexDirection: "column",
  borderRadius: 5,
  border: "2px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  boxShadow: "0 18px 44px var(--ttd-shadow)",
  overflow: "hidden",
};

const CHOICE_GRID_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "repeat(auto-fit, minmax(200px, 1fr))",
  gap: 8,
};

function choiceCardStyle(selected: boolean): CSSProperties {
  return {
    textAlign: "left",
    padding: "8px 10px",
    border: selected ? "2px solid var(--ttd-crimson-lacquer)" : "1px solid var(--ttd-parchment-border)",
    borderRadius: 4,
    backgroundColor: selected ? "var(--ttd-parchment-light)" : "var(--ttd-parchment-recess)",
    color: "var(--ttd-ink-dark)",
    cursor: "pointer",
    display: "flex",
    flexDirection: "column",
    gap: 5,
    fontFamily: "var(--ttd-font-body)",
    boxShadow: selected ? "0 0 0 1px var(--ttd-brass-bright), 0 3px 10px var(--ttd-shadow)" : "none",
  };
}

function originIcon(originId: string): string {
  const s = originId.toLowerCase();
  if (s.includes("sect") || s.includes("disciple")) return "/assets/icons/ui/win_sect.png";
  if (s.includes("merchant") || s.includes("trade")) return "/assets/icons/ui/medallion_trade_flow.png";
  if (s.includes("hermit") || s.includes("cave")) return "/assets/icons/ui/win_abode.png";
  if (s.includes("noble") || s.includes("clan")) return "/assets/icons/ui/medal_rank_1_gold.png";
  if (s.includes("alchemy") || s.includes("pill")) return "/assets/icons/symbols/sym_alchemy.png";
  return "/assets/icons/ui/win_character.png";
}

function presetIcon(presetId: string): string {
  const s = presetId.toLowerCase();
  if (s.includes("turbulent") || s.includes("war") || s.includes("chaos")) return "/assets/icons/ui/medallion_battle_clash.png";
  if (s.includes("peace") || s.includes("story")) return "/assets/icons/ui/medallion_prosperity.png";
  if (s.includes("classic") || s.includes("standard")) return "/assets/icons/ui/medallion_world_happenings.png";
  return "/assets/icons/ui/seal_thien_dao.png";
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
    if (rawSeed.length > 0 && !/^\d+$/.test(rawSeed)) {
      playUiCue("refusal");
      setStatus({
        ok: false,
        message: uiText(
          lang,
          "World seed must contain digits only (non-negative integer).",
          "Hạt giống thế giới chỉ được chứa chữ số (số nguyên không âm).",
        ),
        errorCode: "invalid_seed",
      });
      return;
    }
    const seed = rawSeed.length > 0 ? rawSeed : (data?.current_seed ?? "7");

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
        playUiCue("save_ok");
        closeActiveWindowPanel();
        bumpRevision();
        onClose();
      } else if (reply.kind === "error") {
        playUiCue("refusal");
        setStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
      }
    } catch (err: unknown) {
      playUiCue("refusal");
      setStatus({ ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "new_game_failed" });
    } finally {
      setBusy(false);
    }
  };

  const handleOpenSaves = (): void => {
    playUiCue("button_click");
    onClose();
    openOverlay("game_menu");
  };

  return (
    <div style={BACKDROP_STYLE} role="presentation" onClick={onClose} data-testid="overlay-title_new_game-backdrop">
      <div
        className="ttd-kit-card-framed"
        style={FRAME_STYLE}
        role="dialog"
        aria-modal="true"
        aria-label={uiText(lang, "Ten Thousand Daos — New Chronicle", "Vạn Đạo — Khởi Tạo Hành Trình")}
        data-testid="overlay-title_new_game"
        onClick={(ev) => ev.stopPropagation()}
      >
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tl" />
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tr" />

        {/* Painted Title Hero Banner */}
        <div style={{ position: "relative", height: 126, overflow: "hidden", flexShrink: 0, borderBottom: "2px solid var(--ttd-brass-bright)" }}>
          <img
            src={resolveBannerArt("thien_dao_header")}
            alt={uiText(lang, "Ten Thousand Daos", "Vạn Đạo")}
            style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
          />
          <img
            src={WATERMARK_BAGUA_URL}
            alt=""
            aria-hidden="true"
            style={{ position: "absolute", right: 16, top: -18, width: 152, height: 152, opacity: 0.16, objectFit: "contain", pointerEvents: "none" }}
          />
          <div style={{ position: "absolute", inset: 0, background: "linear-gradient(90deg, var(--ttd-lacquer-translucent) 15%, transparent 90%)" }} />
          <div style={{ position: "absolute", inset: 0, padding: "12px 18px", display: "flex", alignItems: "center", gap: 14 }}>
            <div className="ttd-kit-crest-socket" style={{ width: 64, height: 64, flexShrink: 0 }}>
              <img
                src="/assets/icons/ui/seal_thien_dao.png"
                alt="Thiên Đạo"
                style={{ width: "100%", height: "100%", objectFit: "contain", display: "block" }}
              />
            </div>
            <div style={{ flex: 1, minWidth: 0 }}>
              <h2
                style={{
                  margin: 0,
                  fontFamily: "var(--ttd-font-heading)",
                  fontSize: "var(--ttd-text-title)",
                  color: "var(--ttd-gold-text)",
                  textShadow: "0 2px 8px var(--ttd-shadow)",
                }}
              >
                {uiText(lang, "Ten Thousand Daos", "Vạn Đạo")}
              </h2>
              {data !== null && (
                <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-gold-tab)", marginTop: 2 }}>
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
        </div>

        {/* Warm Parchment Creation Form */}
        <div className="ttd-parchment-window" style={{ position: "relative", padding: "12px 16px 14px", overflowY: "auto", display: "flex", flexDirection: "column", gap: 10 }}>
          <img src={WATERMARK_BAGUA_URL} alt="" aria-hidden="true" style={{ position: "absolute", right: -30, bottom: -30, width: 220, height: 220, opacity: 0.06, objectFit: "contain", pointerEvents: "none" }} />

          {status !== null && (
            <div style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={status.ok ? "status" : "alert"} data-testid="title-command-status">
              {status.errorCode !== null ? `${status.errorCode}: ` : ""}
              {status.message}
            </div>
          )}

          {query.loading && data === null && (
            <div style={NOTICE_STYLE}>{uiText(lang, "Loading chronicle options...", "Đang tải tùy chọn khai cuộc...")}</div>
          )}

          {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}

          {data !== null && (
            <div style={{ ...LIST_STACK_STYLE, position: "relative", zIndex: 1 }}>
              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Identity & World Seed", "Danh Xưng & Hạt Giống")}</span>
                  <img src="/assets/ui/ornaments/seal_jade.png" alt="" width={18} height={18} style={{ objectFit: "contain" }} />
                </h3>
                <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1.3fr) minmax(0, 0.7fr)", gap: 8 }}>
                  <label style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                    <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Protagonist Name", "Đạo Danh / Tên")}</span>
                    <UncontrolledTextInput
                      id="title-name-input"
                      inputRef={nameRef}
                      className="ttd-input"
                      defaultValue=""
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
                <label style={{ display: "flex", alignItems: "center", gap: 8, fontSize: "var(--ttd-text-compact)", cursor: "pointer", paddingTop: 2 }}>
                  <input type="checkbox" checked={observerStart} onChange={(ev) => setObserverStart(ev.target.checked)} />
                  <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={16} height={16} />
                  <span>{uiText(lang, "Start directly in Observer Mode", "Bắt đầu ở chế độ Quan Sát")}</span>
                  {observerStart && <img src="/assets/icons/ui/seal_sandbox.png" alt="" width={16} height={16} />}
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
                        playUiCue("tab_switch");
                        setOriginId(orig.origin_id);
                        if (orig.root_hint !== null) setRootId(orig.root_hint);
                      }}
                    >
                      <span style={{ display: "inline-flex", alignItems: "center", gap: 7 }}>
                        <img src={originIcon(orig.origin_id)} alt="" width={22} height={22} style={{ objectFit: "contain", flexShrink: 0 }} />
                        <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }}>{orig.name}</strong>
                      </span>
                      <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.4 }}>{orig.summary}</span>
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
                      onClick={() => {
                        playUiCue("tab_switch");
                        setRootId(rt.root_id);
                      }}
                    >
                      <span style={{ display: "inline-flex", alignItems: "center", gap: 7 }}>
                        <img src={resolveElementIcon(rt.elements_label || rt.root_id)} alt="" width={20} height={20} style={{ objectFit: "contain", flexShrink: 0 }} />
                        <strong style={{ color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-small)" }}>{rt.name}</strong>
                      </span>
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
                      onClick={() => {
                        playUiCue("tab_switch");
                        setPresetId(st.preset_id);
                      }}
                    >
                      <span style={{ display: "inline-flex", alignItems: "center", gap: 7 }}>
                        <img src={presetIcon(st.preset_id)} alt="" width={22} height={22} style={{ objectFit: "contain", flexShrink: 0 }} />
                        <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }}>{st.name}</strong>
                      </span>
                      <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.4 }}>{st.summary}</span>
                    </button>
                  ))}
                </div>
              </section>

              <img src="/assets/ui/ornaments/divider_brass_filigree.png" alt="" aria-hidden="true" style={{ width: "100%", height: 10, objectFit: "contain", opacity: 0.8 }} />

              <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
                <span style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  <img src="/assets/ui/ornaments/seal_vermilion.png" alt="" width={16} height={16} />
                  {uiText(lang, "Deterministic Chronicle Simulation", "Biên Niên Sử Tu Tiên Tất Định")}
                </span>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busy}
                  data-testid="btn-title-new-game"
                  onClick={() => void handleStartNewGame()}
                >
                  {observerStart
                    ? uiText(lang, "Begin Observer Chronicle", "Khởi Hành Quan Sát")
                    : uiText(lang, "Begin New Chronicle", "Khởi Hành Thế Giới Mới")}
                </button>
              </div>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

export default TitleNewGameModal;
