/**
 * Auto-registered `perk_picker` Z7 overlay for breakthrough & protagonist perks.
 *
 * Reads live `ViewReq::PendingModal` (or optional offer list in `payload`) and
 * commits the player's choice via `Command::CommitPerk`.
 */

import { useState, type CSSProperties } from "react";
import type { PendingModalView, PerkOfferDto } from "@ttd/bridge-types";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { IllustratedFrame } from "../components/IllustratedFrame.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  dispatchWindowCommand,
  humanizeSlug,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../components/index.js";

export const overlay: OverlayMeta = {
  id: "perk_picker",
  zLayer: "z7",
};

interface PerkPayloadShape {
  readonly prompt?: string;
  readonly offers?: readonly PerkOfferDto[];
}

function parsePerkPayload(payload: unknown): PerkPayloadShape | null {
  if (typeof payload !== "object" || payload === null) {
    return null;
  }
  const candidate = payload as PerkPayloadShape;
  if (Array.isArray(candidate.offers)) {
    return candidate;
  }
  return null;
}

function perkRarityVar(rarity: string): string {
  switch (rarity.toLowerCase()) {
    case "legendary":
    case "heaven":
      return "var(--ttd-amber-wood)";
    case "rare":
    case "earth":
      return "var(--ttd-player-wood)";
    case "uncommon":
    case "spirit":
      return "var(--ttd-jade)";
    default:
      return "var(--ttd-brass)";
  }
}

const BACKDROP_STYLE: CSSProperties = {
  position: "fixed",
  inset: 0,
  zIndex: 75,
  backgroundColor: "var(--ttd-backdrop)",
  display: "flex",
  alignItems: "center",
  justifyContent: "center",
  padding: 16,
  pointerEvents: "auto",
};

function PerkPickerOverlay({ payload, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<PendingModalView & { readonly kind: "pending_modal" }>(
    "pending_modal:perk",
    { kind: "pending_modal" },
  );

  const livePerk =
    query.data?.payload.kind === "perk_picker" ? query.data.payload : null;
  const fallbackPayload = parsePerkPayload(payload);
  const prompt =
    livePerk?.prompt ??
    fallbackPayload?.prompt ??
    uiText(lang, "Select one destiny perk.", "Chọn một thiên phú mệnh cách.");
  const offers: readonly PerkOfferDto[] =
    livePerk?.offers ?? fallbackPayload?.offers ?? [];

  const handleCommit = async (perkId: string): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await dispatchWindowCommand({ kind: "commit_perk", perk_id: perkId });
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      query.refetch();
      onClose();
    }
  };

  return (
    <div
      style={BACKDROP_STYLE}
      data-testid="overlay-perk_picker"
      role="dialog"
      aria-modal="true"
      aria-label={uiText(lang, "Destiny Perk Picker", "Chọn Thiên Phú")}
    >
      <div style={{ width: 640, maxWidth: "calc(100vw - 32px)" }}>
        <IllustratedFrame
          title={uiText(lang, "Destiny Perk Selection", "Chọn Thiên Phú Mệnh Cách")}
          subtitle={prompt}
          emblemLabel="MỆNH"
          headerAction={
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              onClick={onClose}
              data-testid="btn-close-perk_picker"
            >
              ✕
            </button>
          }
        >
          {cmdStatus !== null && (
            <div
              style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
              role={cmdStatus.ok ? "status" : "alert"}
              data-testid="perk-command-status"
            >
              {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
              {cmdStatus.message}
            </div>
          )}

          {query.loading && offers.length === 0 && (
            <div style={NOTICE_STYLE}>
              {uiText(lang, "Checking pending perk offers...", "Đang kiểm tra thiên phú...")}
            </div>
          )}

          {query.error !== null && offers.length === 0 && (
            <div style={ERROR_NOTICE_STYLE} role="alert">
              {query.error}
            </div>
          )}

          {!query.loading && offers.length === 0 ? (
            <div style={NOTICE_STYLE} data-testid="perk-empty-state">
              {uiText(
                lang,
                "No pending destiny perk offers right now. Breakthroughs and major milestones trigger new offers.",
                "Hiện chưa có lượt chọn thiên phú. Đột phá cảnh giới hoặc cột mốc lớn sẽ mở thêm.",
              )}
            </div>
          ) : (
            <div
              style={{
                display: "grid",
                gridTemplateColumns: "repeat(auto-fit, minmax(180px, 1fr))",
                gap: 8,
              }}
            >
              {offers.map((offer) => {
                const borderVar = perkRarityVar(offer.rarity);
                return (
                  <article
                    key={offer.perk_id}
                    data-testid={`perk-offer-${offer.perk_id}`}
                    style={{
                      display: "flex",
                      flexDirection: "column",
                      gap: 6,
                      padding: 10,
                      borderRadius: 4,
                      border: `1px solid ${borderVar}`,
                      backgroundColor: "var(--ttd-rosewood-elevated)",
                    }}
                  >
                    <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
                      <strong style={{ color: borderVar, fontSize: "var(--ttd-text-small)" }}>
                        {offer.title}
                      </strong>
                      <span style={PILL_BADGE_STYLE}>{humanizeSlug(offer.rarity)}</span>
                    </div>
                    <p style={{ margin: 0, flex: 1, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-parchment)" }}>
                      {offer.summary}
                    </p>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact ttd-btn-commit"
                      disabled={busyCmd}
                      onClick={() => void handleCommit(offer.perk_id)}
                    >
                      {uiText(lang, "Claim Perk", "Nhận Thiên Phú")}
                    </button>
                  </article>
                );
              })}
            </div>
          )}
        </IllustratedFrame>
      </div>
    </div>
  );
}

export default PerkPickerOverlay;
