/**
 * Auto-registered `event_modal` Z7 overlay (`zLayer: "z7"`).
 *
 * Renders pending narrative events, mercy prompts, destiny perk offers, or life-over
 * notifications backed by live `ViewReq::PendingModal` (or an explicit `PendingModalPayload`
 * passed via `payload`). Uses safe `parseMarkup` via `RichMarkupText` (zero `dangerouslySetInnerHTML`).
 */

import { useState, type CSSProperties } from "react";
import type { PendingModalPayload, PendingModalView } from "@ttd/bridge-types";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  PlaceholderArt,
  RichMarkupText,
  SECTION_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  humanizeSlug,
  navigateToWindow,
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
  zIndex: 86,
  pointerEvents: "auto",
};

const MODAL_STYLE: CSSProperties = {
  width: 560,
  maxWidth: "calc(100vw - 24px)",
  maxHeight: "calc(100vh - 48px)",
  display: "flex",
  flexDirection: "column",
  gap: 10,
  padding: "16px 18px",
  overflowY: "auto",
};

function isPendingModalPayload(raw: unknown): raw is PendingModalPayload {
  if (typeof raw !== "object" || raw === null || !("kind" in raw)) {
    return false;
  }
  const kind = (raw as { readonly kind: unknown }).kind;
  return (
    kind === "none" ||
    kind === "event" ||
    kind === "mercy" ||
    kind === "perk_picker" ||
    kind === "life_over"
  );
}

function EventDialogueModal({ payload, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);

  const overridePayload = isPendingModalPayload(payload) ? payload : null;
  const query = useWindowQuery<PendingModalView & { readonly kind: "pending_modal" }>(
    "pending_modal",
    { kind: "pending_modal" },
    overridePayload === null,
  );

  const activePayload: PendingModalPayload =
    overridePayload ?? query.data?.payload ?? { kind: "none" };

  const runAction = async (fn: () => Promise<WindowCommandResult>, closeOnOk = false): Promise<void> => {
    setBusy(true);
    setStatus(null);
    const res = await fn();
    setBusy(false);
    setStatus(res);
    if (res.ok) {
      if (closeOnOk) onClose();
      else query.refetch();
    }
  };

  return (
    <div style={BACKDROP_STYLE} role="presentation" onClick={onClose} data-testid="overlay-event_modal-backdrop">
      <WindowTooltipPortal />
      <div
        className="ttd-panel"
        style={MODAL_STYLE}
        role="dialog"
        aria-modal="true"
        aria-label={uiText(lang, "Narrative Event", "Sự Kiện")}
        data-testid="overlay-event_modal"
        onClick={(ev) => ev.stopPropagation()}
      >
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
            <PlaceholderArt width={42} height={42} label="EVENT" />
            <h2
              style={{
                margin: 0,
                fontFamily: "var(--ttd-font-heading)",
                fontSize: "var(--ttd-text-heading)",
                color: "var(--ttd-brass)",
              }}
            >
              {activePayload.kind === "event"
                ? activePayload.title
                : activePayload.kind === "mercy"
                  ? uiText(lang, "Mercy Decision", "Định Đoạt Sinh Tử")
                  : activePayload.kind === "perk_picker"
                    ? uiText(lang, "Destiny Perk Offer", "Cơ Duyên Khí Vận")
                    : activePayload.kind === "life_over"
                      ? uiText(lang, "A Life Concludes", "Một Đời Khép Lại")
                      : uiText(lang, "Event Ledger", "Nhật Ký Sự Kiện")}
            </h2>
          </div>
          <button type="button" className="ttd-btn ttd-btn-compact" onClick={onClose} data-testid="btn-event-close">
            ✕
          </button>
        </div>

        {status !== null && (
          <div style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={status.ok ? "status" : "alert"} data-testid="event-modal-status">
            {status.errorCode !== null ? `${status.errorCode}: ` : ""}
            {status.message}
          </div>
        )}

        {query.loading && overridePayload === null && (
          <div style={NOTICE_STYLE}>
            {uiText(lang, "Checking pending events...", "Đang kiểm tra sự kiện...")}
          </div>
        )}

        {query.error !== null && overridePayload === null && (
          <div style={ERROR_NOTICE_STYLE} role="alert">
            {query.error}
          </div>
        )}

        {activePayload.kind === "none" && !query.loading && (
          <section style={SECTION_STYLE}>
            <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-parchment)" }}>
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
          <section style={SECTION_STYLE} data-testid="event-payload-event">
            <div style={{ fontSize: "var(--ttd-text-body)", color: "var(--ttd-parchment)", lineHeight: 1.55 }}>
              <RichMarkupText markup={activePayload.body_markup} testId="event-body-markup" />
            </div>
            <div style={LIST_STACK_STYLE}>
              {activePayload.choices.map((ch) => (
                <button
                  key={ch.choice_id}
                  type="button"
                  className="ttd-btn"
                  disabled={busy || ch.disabled}
                  style={{ textAlign: "left", display: "flex", flexDirection: "column", gap: 2 }}
                  data-testid={`btn-event-choice-${ch.choice_id}`}
                  onClick={() =>
                    void runAction(
                      () =>
                        dispatchWindowCommand({
                          kind: "resolve_event_choice",
                          event_id: activePayload.event_id,
                          choice_id: ch.choice_id,
                        }),
                      true,
                    )
                  }
                >
                  <span>{ch.label}</span>
                  {ch.hint !== null && (
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                      {ch.hint}
                    </span>
                  )}
                </button>
              ))}
            </div>
          </section>
        )}

        {activePayload.kind === "mercy" && (
          <section style={SECTION_STYLE} data-testid="event-payload-mercy">
            <div style={{ fontSize: "var(--ttd-text-body)", color: "var(--ttd-parchment)" }}>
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
                  onClick={() =>
                    void runAction(
                      () =>
                        dispatchWindowCommand({
                          kind: "choose_mercy",
                          fight_id: activePayload.fight_id,
                          action: opt,
                        }),
                      true,
                    )
                  }
                >
                  {humanizeSlug(opt)}
                </button>
              ))}
            </div>
          </section>
        )}

        {activePayload.kind === "perk_picker" && (
          <section style={SECTION_STYLE} data-testid="event-payload-perk">
            <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
              {activePayload.prompt}
            </div>
            <div style={LIST_STACK_STYLE}>
              {activePayload.offers.map((offer) => (
                <div
                  key={offer.perk_id}
                  style={{
                    padding: "8px 10px",
                    border: "1px solid var(--ttd-gilt)",
                    borderRadius: 4,
                    backgroundColor: "var(--ttd-recess)",
                    display: "flex",
                    justifyContent: "space-between",
                    alignItems: "center",
                    gap: 8,
                  }}
                >
                  <div>
                    <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
                      <strong style={{ color: "var(--ttd-amber-wood)" }}>{offer.title}</strong>
                      <span style={PILL_BADGE_STYLE}>{humanizeSlug(offer.rarity)}</span>
                    </div>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-parchment)" }}>
                      {offer.summary}
                    </div>
                  </div>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busy}
                    onClick={() =>
                      void runAction(
                        () => dispatchWindowCommand({ kind: "commit_perk", perk_id: offer.perk_id }),
                        true,
                      )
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
          <section style={SECTION_STYLE} data-testid="event-payload-life-over">
            <div style={{ fontSize: "var(--ttd-text-body)", color: "var(--ttd-cinnabar-light)" }}>
              {activePayload.person_name}: {activePayload.death_cause}
            </div>
            <div style={FILTER_ROW_STYLE}>
              {activePayload.sandbox_active && (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busy}
                  onClick={() =>
                    void runAction(
                      () => dispatchWindowCommand({ kind: "finalize_sandbox_death" }),
                      true,
                    )
                  }
                >
                  {uiText(lang, "Finalize Sandbox Death", "Kết Thúc Kiếp Sandbox")}
                </button>
              )}
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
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
  );
}

export default EventDialogueModal;
