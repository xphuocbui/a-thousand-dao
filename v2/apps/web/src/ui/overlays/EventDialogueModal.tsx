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

import { useEffect, useState, type CSSProperties } from "react";
import type { PendingModalPayload, PendingModalView } from "@ttd/bridge-types";
import { playGameSfx, playUiCue } from "../../audio/index.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import {
  getCachedPortraitManifest,
  loadPortraitManifest,
  type PortraitManifest,
} from "../windows/character/portrait_resolver.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  RichMarkupText,
  WATERMARK_BAGUA_URL,
  WindowTooltipPortal,
  dispatchWindowCommand,
  humanizeSlug,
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
  zIndex: 86,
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

function isPendingModalPayload(raw: unknown): raw is PendingModalPayload {
  if (typeof raw !== "object" || raw === null || !("kind" in raw)) return false;
  const kind = (raw as { readonly kind: unknown }).kind;
  return kind === "none" || kind === "event" || kind === "mercy" || kind === "perk_picker" || kind === "life_over";
}

function inferBannerId(p: PendingModalPayload): string {
  if (p.kind === "mercy") return "event_ambush";
  if (p.kind === "perk_picker") return "thien_dao_header";
  if (p.kind === "life_over") return "observer_chronicle_header";
  if (p.kind === "event") {
    const text = `${p.event_id} ${p.title}`.toLowerCase();
    if (text.includes("alchemy") || text.includes("pill") || text.includes("đan")) return "event_alchemy";
    if (text.includes("ambush") || text.includes("duel") || text.includes("bandit") || text.includes("đấu")) return "event_ambush";
    if (text.includes("hermit") || text.includes("cave") || text.includes("động")) return "event_hermitage";
    if (text.includes("market") || text.includes("auction") || text.includes("thị")) return "event_market";
    if (text.includes("ruin") || text.includes("tomb") || text.includes("di tích")) return "event_ruin";
    if (text.includes("sect") || text.includes("elder") || text.includes("tông")) return "event_sect";
    if (text.includes("vein") || text.includes("qi") || text.includes("linh mạch")) return "event_spirit_vein";
    if (text.includes("tribul") || text.includes("storm") || text.includes("kiếp")) return "tribulation_storm";
    return "event_road";
  }
  return "event_road";
}

function resolveWireChoiceId(rawId: string, idx: number): string {
  const clean = rawId.trim();
  if (/^\d+$/.test(clean) || /^choice_\d+$/.test(clean)) return clean;
  const cMatch = /^c(\d+)$/.exec(clean);
  if (cMatch !== null) return `choice_${cMatch[1]}`;
  return `choice_${idx}`;
}

function mercyOptionLabel(opt: string, lang: "en" | "vi" | "zh_CN"): string {
  if (opt === "spare") return uiText(lang, "Spare", "Tha Mạng");
  if (opt === "rob") return uiText(lang, "Rob & Refuse", "Cướp Đoạt");
  if (opt === "execute") return uiText(lang, "Execute", "Trảm Sát");
  return humanizeSlug(opt);
}

function mercyOptionTitle(opt: string, lang: "en" | "vi" | "zh_CN"): string {
  if (opt === "spare") return uiText(lang, "Grant mercy to the defeated foe.", "Tha mạng cho đối thủ thất bại.");
  if (opt === "rob") return uiText(lang, "Seize spoils and refuse mercy (verb: rob).", "Tước đoạt chiến lợi phẩm, từ chối tha mạng (rob).");
  if (opt === "execute") return uiText(lang, "Strike them down and refuse mercy (verb: execute).", "Kết liễu đối thủ, từ chối tha mạng (execute).");
  return humanizeSlug(opt);
}

function parseHintChips(hint: string | null): readonly string[] {
  if (hint === null || hint.trim().length === 0) return [];
  return hint
    .split(/[|·;]+/)
    .map((s) => s.trim())
    .filter((s) => s.length > 0)
    .slice(0, 4);
}

function EventDialogueModal({ payload, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);
  const [manifest, setManifest] = useState<PortraitManifest | null>(() => getCachedPortraitManifest());

  useEffect(() => {
    playGameSfx("event_open");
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
  const bannerUrl = resolveBannerArt(inferBannerId(activePayload));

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
        ? uiText(lang, "Mercy Decision", "Định Đoạt Sinh Tử")
        : activePayload.kind === "perk_picker"
          ? uiText(lang, "Destiny Perk Offer", "Cơ Duyên Khí Vận")
          : activePayload.kind === "life_over"
            ? uiText(lang, "A Life Concludes", "Một Đời Khép Lại")
            : uiText(lang, "Event Ledger", "Nhật Ký Sự Kiện");

  const runAction = async (
    fn: () => Promise<WindowCommandResult>,
    sfxCue?: string,
    closeOnOk = false,
  ): Promise<void> => {
    setBusy(true);
    setStatus(null);
    const res = await fn();
    setBusy(false);
    setStatus(res);
    if (res.ok) {
      if (sfxCue !== undefined) playGameSfx(sfxCue);
      else playUiCue("button_click");
      if (closeOnOk) onClose();
      else query.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  return (
    <div style={BACKDROP_STYLE} role="presentation" onClick={onClose} data-testid="overlay-event_modal-backdrop">
      <WindowTooltipPortal />
      <div
        className="ttd-kit-card-framed"
        style={SCROLL_FRAME_STYLE}
        role="dialog"
        aria-modal="true"
        aria-label={uiText(lang, "Narrative Event", "Sự Kiện")}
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
                src={speakerPortraitUrl}
                alt={titleText}
                style={{ width: "100%", height: "100%", objectFit: "cover", borderRadius: "50%", display: "block" }}
              />
            </div>
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-amber-wood)", textTransform: "uppercase", letterSpacing: "0.08em", fontWeight: 700 }}>
                {activePayload.kind === "event"
                  ? uiText(lang, "Chronicle Event", "Biến Cố Nhân Gian")
                  : activePayload.kind === "mercy"
                    ? uiText(lang, "Victor's Judgment", "Phán Quyết Thắng Trận")
                    : activePayload.kind === "perk_picker"
                      ? uiText(lang, "Heavenly Mandate", "Thiên Mệnh Ban Ân")
                      : uiText(lang, "Scroll Record", "Trục Thư")}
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
            <button
              type="button"
              className="ttd-chrome-btn"
              onClick={onClose}
              aria-label="Close"
              data-testid="btn-event-close"
            >
              ×
            </button>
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
              {status.errorCode !== null ? `${status.errorCode}: ` : ""}
              {status.message}
            </div>
          )}

          {query.loading && overridePayload === null && (
            <div style={NOTICE_STYLE}>{uiText(lang, "Checking pending events...", "Đang kiểm tra sự kiện...")}</div>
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
                )}
              </div>
              <div>
                <button type="button" className="ttd-btn ttd-btn-compact" onClick={onClose}>
                  {uiText(lang, "Close", "Đóng")}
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
              <div style={LIST_STACK_STYLE}>
                {activePayload.choices.map((ch, idx) => {
                  const chips = parseHintChips(ch.hint);
                  return (
                    <button
                      key={ch.choice_id}
                      type="button"
                      className="ttd-btn"
                      disabled={busy || ch.disabled}
                      style={{
                        textAlign: "left",
                        display: "flex",
                        alignItems: "flex-start",
                        gap: 10,
                        padding: "9px 11px",
                        borderRadius: 4,
                        border: ch.disabled ? "1px solid var(--ttd-parchment-border)" : "1.5px solid var(--ttd-sepia-line)",
                        backgroundColor: ch.disabled ? "var(--ttd-parchment-recess)" : "var(--ttd-parchment-light)",
                      }}
                      data-testid={`btn-event-choice-${ch.choice_id}`}
                      onClick={() =>
                        void runAction(
                          () =>
                            dispatchWindowCommand({
                              kind: "resolve_event_choice",
                              event_id: activePayload.event_id,
                              choice_id: resolveWireChoiceId(ch.choice_id, idx),
                            }),
                          "button_click",
                          true,
                        )
                      }
                    >
                      <span
                        style={{
                          width: 22,
                          height: 22,
                          borderRadius: 3,
                          flexShrink: 0,
                          display: "inline-flex",
                          alignItems: "center",
                          justifyContent: "center",
                          backgroundColor: ch.disabled ? "var(--ttd-parchment-tab)" : "var(--ttd-tab-active-bg)",
                          color: ch.disabled ? "var(--ttd-ink-muted)" : "var(--ttd-gold-tab)",
                          fontSize: "var(--ttd-text-caption)",
                          fontWeight: 700,
                        }}
                      >
                        {ch.disabled ? <img src="/assets/icons/ui/status_lock.png" alt="" width={12} height={12} /> : idx + 1}
                      </span>
                      <span style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
                        <span style={{ fontWeight: 700, fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
                          {ch.label}
                        </span>
                        {chips.length > 0 && (
                          <span style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
                            {chips.map((chip, cIdx) => (
                              <span
                                key={`${ch.choice_id}-chip-${cIdx}`}
                                style={{
                                  ...PILL_BADGE_STYLE,
                                  borderColor: "var(--ttd-sepia-line)",
                                  backgroundColor: "var(--ttd-parchment-card)",
                                  color: "var(--ttd-ink-gilt)",
                                }}
                              >
                                {chip}
                              </span>
                            ))}
                          </span>
                        )}
                      </span>
                    </button>
                  );
                })}
              </div>
            </section>
          )}

          {activePayload.kind === "mercy" && (
            <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 10 }} data-testid="event-payload-mercy">
              <div style={{ padding: "10px 12px", borderRadius: 4, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-light)", fontSize: "var(--ttd-text-body)", color: "var(--ttd-ink-dark)" }}>
                {uiText(
                  lang,
                  `Defeated ${activePayload.opponent_name}. Decide their fate:`,
                  `Đã đánh bại ${activePayload.opponent_name}. Hãy quyết định số phận:`,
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
                    title={mercyOptionTitle(opt, lang)}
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
            <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 8 }} data-testid="event-payload-perk">
              <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>{activePayload.prompt}</div>
              <div style={LIST_STACK_STYLE}>
                {activePayload.offers.map((offer) => (
                  <div
                    key={offer.perk_id}
                    style={{
                      padding: "8px 10px",
                      border: "1px solid var(--ttd-sepia-line)",
                      borderRadius: 4,
                      backgroundColor: "var(--ttd-parchment-light)",
                      display: "flex",
                      justifyContent: "space-between",
                      alignItems: "center",
                      gap: 10,
                    }}
                  >
                    <img src="/assets/icons/ui/medallion_breakthrough.png" alt="" width={28} height={28} style={{ objectFit: "contain", flexShrink: 0 }} />
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
                        <strong style={{ color: "var(--ttd-ink-gilt)" }}>{offer.title}</strong>
                        <span style={PILL_BADGE_STYLE}>{humanizeSlug(offer.rarity)}</span>
                      </div>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}>{offer.summary}</div>
                    </div>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact ttd-btn-commit"
                      disabled={busy || /^perk_\d+$/.test(offer.perk_id)}
                      title={
                        /^perk_\d+$/.test(offer.perk_id)
                          ? uiText(lang, "Host did not supply a canonical perk ID.", "Máy chủ chưa trả về mã thiên phú hợp lệ.")
                          : undefined
                      }
                      onClick={() =>
                        void runAction(() => dispatchWindowCommand({ kind: "commit_perk", perk_id: offer.perk_id }), "breakthrough", true)
                      }
                    >
                      {uiText(lang, "Claim", "Chọn")}
                    </button>
                  </div>
                ))}
              </div>
            </section>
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
                    onClick={() => void runAction(() => dispatchWindowCommand({ kind: "finalize_sandbox_death" }), "button_click", true)}
                  >
                    {uiText(lang, "Finalize Sandbox Death", "Kết Thúc Kiếp Sandbox")}
                  </button>
                )}
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-active"
                  onClick={() => {
                    onClose();
                    navigateToWindow("succession");
                  }}
                >
                  {uiText(lang, "Proceed to Succession", "Chuyển Sang Truyền Thừa")}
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
