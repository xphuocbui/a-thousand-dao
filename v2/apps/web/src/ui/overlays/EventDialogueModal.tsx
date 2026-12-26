/**
 * Auto-registered `event_modal` Z7 overlay (`zLayer: "z7"`).
 *
 * Upgraded to authentic Song-Ming warm parchment scroll framing matching v1 `centre_window.gd`:
 * - Real painted event banners (`resolveBannerArt` for all event banner artworks)
 * - Real speaker/medallion portrait (`resolvePortraitUrl` hydrated via `portraits.json`)
 * - Bagua watermark, corner flourishes, brass filigree divider, choice check/odds chips
 * - Live `resolve_event_choice`, `choose_mercy`, `commit_perk`, and audio cues.
 * Uses strictly painted art, CSS theme variables, and safe `RichMarkupText` parsing.
 */

import { useEffect, useRef, useState, type CSSProperties } from "react";
import type { PendingModalPayload, PendingModalView } from "@ttd/bridge-types";
import { playGameSfx, playUiCue } from "../../audio/index.js";
import { useSimSession } from "../hud/use_world_session.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { useModalFocusTrap } from "./modal_focus.js";
import { EventChoicesList, InlinePerkOffers } from "./EventModalSections.js";
import {
  inferEventBannerId,
  isPendingModalPayload,
  mercyOptionHint,
  mercyOptionLabel,
  resolveWireChoiceId,
} from "./event_modal_helpers.js";
import {
  getCachedPortraitManifest,
  loadPortraitManifest,
  type PortraitManifest,
} from "../windows/character/portrait_resolver.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  RichMarkupText,
  WATERMARK_BAGUA_URL,
  dispatchWindowCommand,
  formatUserCommandError,
  navigateToWindow,
  resolveBannerArt,
  resolvePortraitUrl,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../components/index.js";

export const overlay: OverlayMeta = {
  id: "event_modal",
  zLayer: "z7",
};

const BACKDROP_STYLE: CSSProperties = {
  position: "fixed",
  inset: 0,
  backgroundColor: "var(--ttd-backdrop)",
  display: "flex",
  alignItems: "center",
  justifyContent: "center",
  padding: 12,
  zIndex: "var(--ttd-z-event-modal)",
  pointerEvents: "auto",
};

const SCROLL_FRAME_STYLE: CSSProperties = {
  position: "relative",
  width: 600,
  maxWidth: "calc(100vw - 24px)",
  maxHeight: "calc(100vh - 36px)",
  display: "flex",
  flexDirection: "column",
  borderRadius: 5,
  border: "2px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  boxShadow: "0 16px 40px var(--ttd-shadow)",
  overflow: "hidden",
};

const BODY_SCROLL_STYLE: CSSProperties = {
  position: "relative",
  display: "flex",
  flexDirection: "column",
  gap: 10,
  padding: "12px 16px 14px",
  overflowY: "auto",
};

const WATERMARK_STYLE: CSSProperties = {
  position: "absolute",
  right: -24,
  bottom: -24,
  width: 170,
  height: 170,
  opacity: 0.07,
  pointerEvents: "none",
  objectFit: "contain",
};

function EventDialogueModal({ payload, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const { openOverlay, activeOverlays } = useSimSession();
  const activeOverlaysRef = useRef(activeOverlays);
  activeOverlaysRef.current = activeOverlays;
  const dialogRef = useRef<HTMLDivElement | null>(null);
  useModalFocusTrap(dialogRef);
  const [busy, setBusy] = useState(false);
  const busyRef = useRef(false);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);
  const [failedPortraitUrl, setFailedPortraitUrl] = useState<string | null>(null);
  const [manifest, setManifest] = useState<PortraitManifest | null>(() => getCachedPortraitManifest());

  useEffect(() => {
    if (manifest !== null) return undefined;
    let cancelled = false;
    void loadPortraitManifest().then((loaded) => {
      if (!cancelled && loaded !== null) setManifest(loaded);
    });
    return () => {
      cancelled = true;
    };
  }, [manifest]);

  const overridePayload = isPendingModalPayload(payload) ? payload : null;
  const query = useWindowQuery<PendingModalView & { readonly kind: "pending_modal" }>(
    "pending_modal",
    { kind: "pending_modal" },
    overridePayload === null,
  );

  const activePayload: PendingModalPayload = overridePayload ?? query.data?.payload ?? { kind: "none" };
  const bannerUrl = resolveBannerArt(inferEventBannerId(activePayload));
  const isSquareSeal = activePayload.kind !== "mercy";

  const speakerPortraitUrl =
    activePayload.kind === "mercy"
      ? resolvePortraitUrl(
          {
            person_id: activePayload.opponent_id,
            name: activePayload.opponent_name,
            age: 40,
            realm_index: 2,
            sect_id: null,
            sect_name: null,
          },
          manifest,
        )
      : activePayload.kind === "life_over"
        ? "/assets/icons/ui/badge_memorial_tablet.png"
        : activePayload.kind === "perk_picker"
          ? "/assets/ui/ornaments/seal_vermilion.png"
          : "/assets/icons/ui/seal_thien_dao.png";

  const titleText =
    activePayload.kind === "event"
      ? activePayload.title
      : activePayload.kind === "mercy"
        ? uiText(lang, "Mercy Decision", "Định Đoạt Sinh Tử", "生杀决断")
        : activePayload.kind === "perk_picker"
          ? uiText(lang, "Destiny Perk Offer", "Cơ Duyên Khí Vận", "天命特质赐予")
          : activePayload.kind === "life_over"
            ? uiText(lang, "A Life Concludes", "Một Đời Khép Lại", "此生已尽")
            : activePayload.kind === "way_glimpse"
              ? uiText(lang, "Dao Way Glimpse", "Cảm Ngộ Đại Đạo", "大道感悟")
              : activePayload.kind === "tribulation_reward"
                ? uiText(lang, "Tribulation Reward", "Phần Thưởng Độ Kiếp", "渡劫机缘")
                : uiText(lang, "Event Ledger", "Nhật Ký Sự Kiện", "事件录");

  const runAction = async (
    fn: () => Promise<WindowCommandResult>,
    sfxCue?: string,
    closeOnOk = false,
  ): Promise<void> => {
    if (busyRef.current) return;
    busyRef.current = true;
    setBusy(true);
    setStatus(null);
    const res = await fn();
    busyRef.current = false;
    setBusy(false);
    setStatus(res);
    if (res.ok) {
      if (sfxCue !== undefined) playGameSfx(sfxCue);
      else playUiCue("button_click");
      if (closeOnOk) {
        if (res.message.length > 0 && res.message !== "Updated") {
          window.dispatchEvent(new CustomEvent("ttd:toast", { detail: { kind: "notice", title: res.message } }));
        }
        onClose();
      } else {
        query.refetch();
      }
    } else {
      playUiCue("refusal");
    }
  };
  const runActionRef = useRef(runAction);
  runActionRef.current = runAction;

  const isBlockingCard =
    activePayload.kind === "event" ||
    activePayload.kind === "mercy" ||
    activePayload.kind === "perk_picker" ||
    activePayload.kind === "life_over";

  // Scoped `1`-`9` choice hotkeys gated on topmost overlay, IME, and form elements (`RC508-P0-01`).
  useEffect(() => {
    if (activePayload.kind !== "event" || busy) return undefined;
    const onKey = (ev: KeyboardEvent): void => {
      if (ev.isComposing || ev.keyCode === 229) return;
      if (ev.ctrlKey || ev.metaKey || ev.altKey || ev.repeat) return;
      const target = ev.target;
      if (
        target instanceof HTMLInputElement ||
        target instanceof HTMLTextAreaElement ||
        target instanceof HTMLSelectElement ||
        (target instanceof HTMLElement && target.isContentEditable)
      ) {
        return;
      }
      if (document.querySelector('[data-testid="settings-modal"]') !== null) return;
      const overlays = activeOverlaysRef.current;
      const topOverlay = overlays[overlays.length - 1];
      if (topOverlay !== undefined && topOverlay.id !== "event_modal") return;
      const n = Number.parseInt(ev.key, 10);
      if (!Number.isInteger(n) || n < 1 || n > 9) return;
      const ch = activePayload.choices[n - 1];
      if (ch === undefined || ch.disabled || busyRef.current) return;
      ev.preventDefault();
      void runActionRef.current(
        () =>
          dispatchWindowCommand({
            kind: "resolve_event_choice",
            event_id: activePayload.event_id,
            choice_id: resolveWireChoiceId(ch.choice_id, n - 1),
          }),
        undefined,
        true,
      );
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [activePayload, busy, lang, onClose, query]);

  return (
    <div style={BACKDROP_STYLE} role="presentation" onClick={isBlockingCard ? undefined : onClose} data-testid="overlay-event_modal-backdrop">
      <div
        ref={dialogRef}
        className="ttd-kit-card-framed"
        style={SCROLL_FRAME_STYLE}
        role="dialog"
        aria-modal="true"
        aria-label={uiText(lang, "Narrative Event", "Sự Kiện", "叙事事件")}
        data-testid="overlay-event_modal"
        onClick={(ev) => ev.stopPropagation()}
      >
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tl" />
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tr" />

        {/* Painted Event Banner Hero */}
        <div style={{ position: "relative", height: 118, overflow: "hidden", flexShrink: 0, borderBottom: "2px solid var(--ttd-brass-bright)" }}>
          <img
            src={bannerUrl}
            alt={titleText}
            style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
          />
          <div
            style={{
              position: "absolute",
              inset: 0,
              background: "linear-gradient(180deg, transparent 15%, var(--ttd-lacquer-translucent) 96%)",
            }}
          />
          <div
            style={{
              position: "absolute",
              left: 14,
              right: 12,
              bottom: 10,
              display: "flex",
              alignItems: "flex-end",
              gap: 10,
            }}
          >
            <div
              className="ttd-kit-crest-socket"
              style={{ width: 52, height: 52, flexShrink: 0, border: "1.5px solid var(--ttd-brass-bright)" }}
            >
              <img
                src={failedPortraitUrl === speakerPortraitUrl ? "/assets/icons/ui/win_character.png" : speakerPortraitUrl}
                alt={titleText}
                onError={() => setFailedPortraitUrl(speakerPortraitUrl)}
                style={{
                  width: "100%",
                  height: "100%",
                  objectFit: isSquareSeal || failedPortraitUrl === speakerPortraitUrl ? "contain" : "cover",
                  objectPosition: isSquareSeal || failedPortraitUrl === speakerPortraitUrl ? "center" : "top center",
                  borderRadius: isSquareSeal || failedPortraitUrl === speakerPortraitUrl ? 4 : "50%",
                  display: "block",
                }}
              />
            </div>
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-amber-wood)", textTransform: "uppercase", letterSpacing: "0.08em", fontWeight: 700 }}>
                {activePayload.kind === "event"
                  ? uiText(lang, "Chronicle Event", "Biến Cố Nhân Gian", "红尘事变")
                  : activePayload.kind === "mercy"
                    ? uiText(lang, "Victor's Judgment", "Phán Quyết Thắng Trận", "胜者裁决")
                    : activePayload.kind === "perk_picker"
                      ? uiText(lang, "Heavenly Mandate", "Thiên Mệnh Ban Ân", "天命垂赐")
                      : uiText(lang, "Scroll Record", "Trục Thư", "卷轴记载")}
              </div>
              <h2
                style={{
                  margin: 0,
                  fontFamily: "var(--ttd-font-heading)",
                  fontSize: "var(--ttd-text-heading)",
                  color: "var(--ttd-gold-text)",
                  lineHeight: 1.15,
                  textShadow: "0 2px 6px var(--ttd-shadow)",
                }}
              >
                {titleText}
              </h2>
            </div>
            {isBlockingCard ? (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                onClick={() => openOverlay("game_menu")}
                data-testid="btn-event-menu"
              >
                {uiText(lang, "Menu", "Thực đơn", "菜单")}
              </button>
            ) : (
              <button
                type="button"
                className="ttd-chrome-btn"
                onClick={onClose}
                aria-label={uiText(lang, "Close", "Đóng", "关闭")}
                data-testid="btn-event-close"
              >
                ×
              </button>
            )}
          </div>
        </div>

        {/* Warm Parchment Scroll Interior */}
        <div className="ttd-parchment-window" style={BODY_SCROLL_STYLE}>
          <img src={WATERMARK_BAGUA_URL} alt="" aria-hidden="true" style={WATERMARK_STYLE} />

          <img
            src="/assets/ui/ornaments/divider_brass_filigree.png"
            alt=""
            aria-hidden="true"
            style={{ width: "100%", height: 10, objectFit: "contain", opacity: 0.85, display: "block" }}
          />

          {status !== null && (
            <div style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={status.ok ? "status" : "alert"} data-testid="event-modal-status">
              {status.ok ? status.message : formatUserCommandError(status, lang)}
            </div>
          )}

          {query.loading && overridePayload === null && activePayload.kind === "none" && (
            <div style={NOTICE_STYLE}>{uiText(lang, "Checking pending events...", "Đang kiểm tra sự kiện...", "正在检查待处理事件...")}</div>
          )}

          {query.error !== null && overridePayload === null && (
            <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>
          )}

          {activePayload.kind === "none" && !query.loading && (
            <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 8 }}>
              <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)", lineHeight: 1.55 }}>
                {uiText(
                  lang,
                  "No pending narrative events, mercy prompts, or perk offers at this moment.",
                  "Hiện không có sự kiện, lựa chọn tha mạng hay cơ duyên chờ xử lý.",
                  "当前无待处理事件、宽恕抉择或天命特质。",
                )}
              </div>
              <div>
                <button type="button" className="ttd-btn ttd-btn-compact" onClick={onClose}>
                  {uiText(lang, "Close", "Đóng", "关闭")}
                </button>
              </div>
            </section>
          )}

          {activePayload.kind === "way_glimpse" && (
            <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 8 }} data-testid="event-payload-way-glimpse">
              <div style={NOTICE_STYLE}>
                {uiText(
                  lang,
                  "A Dao Way Glimpse awaits your selection in Đạo Đồ → The Way.",
                  "Cơ duyên cảm ngộ Đại Đạo đang chờ lựa chọn tại Đạo Đồ → Đại Đạo.",
                  "大道感悟正待您于道图 → 大道中抉择。",
                )}
              </div>
              <div style={FILTER_ROW_STYLE}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  onClick={() => {
                    onClose();
                    navigateToWindow("dao_do", "", "the_way");
                  }}
                >
                  {uiText(lang, "Open Đạo Đồ → The Way", "Mở Đạo Đồ → Đại Đạo", "打开道图 → 大道")}
                </button>
              </div>
            </section>
          )}

          {activePayload.kind === "tribulation_reward" && (
            <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 8 }} data-testid="event-payload-tribulation-reward">
              <div style={NOTICE_STYLE}>
                {uiText(
                  lang,
                  "Post-tribulation rewards await selection in the Tribulation sanctuary.",
                  "Phần thưởng sau khi vượt Thiên Kiếp đang chờ chọn tại Thiên Kiếp.",
                  "渡劫后机缘正待您于天劫界面领取。",
                )}
              </div>
              <div style={FILTER_ROW_STYLE}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  onClick={() => {
                    onClose();
                    navigateToWindow("tribulation");
                  }}
                >
                  {uiText(lang, "Open Tribulation", "Mở Thiên Kiếp", "打开天劫界面")}
                </button>
              </div>
            </section>
          )}

          {activePayload.kind === "event" && (
            <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 10 }} data-testid="event-payload-event">
              <div
                style={{
                  padding: "10px 12px",
                  borderRadius: 4,
                  border: "1px solid var(--ttd-parchment-border)",
                  backgroundColor: "var(--ttd-parchment-light)",
                  fontSize: "var(--ttd-text-small)",
                  color: "var(--ttd-ink-dark)",
                  lineHeight: 1.6,
                }}
              >
                <RichMarkupText markup={activePayload.body_markup} testId="event-body-markup" />
              </div>
              <EventChoicesList
                payload={activePayload}
                lang={lang}
                busy={busy}
                onClose={onClose}
                onPickChoice={(eventId, choiceId) =>
                  void runAction(
                    () => dispatchWindowCommand({ kind: "resolve_event_choice", event_id: eventId, choice_id: choiceId }),
                    undefined,
                    true,
                  )
                }
              />
            </section>
          )}

          {activePayload.kind === "mercy" && (
            <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 10 }} data-testid="event-payload-mercy">
              <div style={{ padding: "10px 12px", borderRadius: 4, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-light)", fontSize: "var(--ttd-text-body)", color: "var(--ttd-ink-dark)" }}>
                {uiText(
                  lang,
                  `Defeated ${activePayload.opponent_name}. Decide their fate:`,
                  `Đã đánh bại ${activePayload.opponent_name}. Hãy quyết định số phận:`,
                  `已击败 ${activePayload.opponent_name}，请裁决其命运：`,
                )}
              </div>
              <div style={FILTER_ROW_STYLE}>
                {activePayload.options.map((opt) => (
                  <button
                    key={opt}
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${opt === "execute" ? "ttd-btn-commit" : ""}`}
                    disabled={busy}
                    data-testid={`btn-mercy-${opt}`}
                    aria-label={`${mercyOptionLabel(opt, lang)} — ${mercyOptionHint(opt, lang)}`}
                    style={{ display: "inline-flex", alignItems: "center", gap: 6 }}
                    onClick={() =>
                      void runAction(
                        () => dispatchWindowCommand({ kind: "choose_mercy", fight_id: activePayload.fight_id, action: opt }),
                        opt === "execute" ? "sfx_mercy_execute" : "sfx_mercy_spare",
                        true,
                      )
                    }
                  >
                    <img
                      src={opt === "execute" ? "/assets/icons/ui/badge_combat_jian.png" : opt === "rob" ? "/assets/icons/hud/res_linh_thach.png" : "/assets/icons/ui/seal_thien_dao.png"}
                      alt=""
                      width={14}
                      height={14}
                    />
                    {mercyOptionLabel(opt, lang)}
                  </button>
                ))}
              </div>
            </section>
          )}

          {activePayload.kind === "perk_picker" && (
            <InlinePerkOffers
              payload={activePayload}
              lang={lang}
              busy={busy}
              onClaim={(perkId) =>
                void runAction(
                  () => dispatchWindowCommand({ kind: "commit_perk", perk_id: perkId }),
                  "breakthrough",
                  true,
                )
              }
            />
          )}

          {activePayload.kind === "life_over" && (
            <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 10 }} data-testid="event-payload-life-over">
              <div style={{ display: "flex", alignItems: "center", gap: 10, padding: "10px 12px", borderRadius: 4, border: "1px solid var(--ttd-delta-neg)", backgroundColor: "var(--ttd-parchment-light)", fontSize: "var(--ttd-text-body)", color: "var(--ttd-delta-neg)" }}>
                <img src="/assets/icons/ui/badge_memorial_tablet.png" alt="" width={30} height={30} />
                <span>{activePayload.person_name}: {activePayload.death_cause}</span>
              </div>
              <div style={FILTER_ROW_STYLE}>
                {activePayload.sandbox_active && (
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busy}
                    onClick={() => void runAction(() => dispatchWindowCommand({ kind: "finalize_sandbox_death" }), undefined, true)}
                  >
                    {uiText(lang, "Finalize Sandbox Death", "Kết Thúc Kiếp Sandbox", "结束沙盒身陨")}
                  </button>
                )}
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-active"
                  onClick={() => {
                    onClose();
                    navigateToWindow("succession", "", "post_death");
                  }}
                >
                  {uiText(lang, "Proceed to Succession", "Chuyển Sang Truyền Thừa", "进入传承界面")}
                </button>
              </div>
            </section>
          )}
        </div>
      </div>
    </div>
  );
}

export default EventDialogueModal;
