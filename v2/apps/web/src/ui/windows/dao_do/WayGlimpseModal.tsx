/**
 * Song-Ming carved-rosewood & warm-parchment `WayGlimpseModal` mirroring
 * `dao_do/way_glimpse_modal.gd`.
 *
 * Previews offered Dao Ways (capstone/branch summary, lore, category, node count,
 * glimpse cost) over a subtle `watermark_bagua.png` emblem and commits via
 * `way_glimpse` or jumps to full graph preview via `onInspectWay`.
 *
 * Strictly zero raw `#hex` literals and zero `three` imports.
 */

import { useEffect, useState } from "react";
import type { DaoWayGraphView, DaoWayOfferDto } from "@ttd/bridge-types";
import {
  WATERMARK_BAGUA_URL,
  isDocumentColorblind,
  resolveElementIcon,
} from "../../components/asset_resolvers.js";
import type { WayCatalogEntry } from "./dao_data_client.js";

export interface WayGlimpseModalProps {
  readonly offers: readonly DaoWayOfferDto[];
  readonly waysCatalog: readonly WayCatalogEntry[];
  readonly activeWay: DaoWayGraphView | null;
  readonly initialSlot?: number | null;
  readonly unspentPoints: number;
  readonly busy: boolean;
  readonly onCommitGlimpse: (slotIndex: number) => void;
  readonly onInspectWay: (wayId: string) => void;
  readonly onClose: () => void;
}

const WAY_SEAL_ICON = "/assets/icons/ui/seal_way_glimpsed.png";

/** Interactive modal previewing Dao Way glimpse offers before permanent commitment. */
export function WayGlimpseModal({
  offers,
  waysCatalog,
  activeWay,
  initialSlot = null,
  unspentPoints,
  busy,
  onCommitGlimpse,
  onInspectWay,
  onClose,
}: WayGlimpseModalProps) {
  const defaultSlot = initialSlot ?? offers[0]?.slot_index ?? 0;
  const [selectedSlot, setSelectedSlot] = useState<number>(defaultSlot);
  const useCb = isDocumentColorblind();

  useEffect(() => {
    const onKey = (ev: KeyboardEvent): void => {
      if (ev.key === "Escape") {
        ev.stopPropagation();
        onClose();
      }
    };
    window.addEventListener("keydown", onKey, { capture: true });
    return () => window.removeEventListener("keydown", onKey, { capture: true });
  }, [onClose]);

  const selectedOffer = offers.find((o) => o.slot_index === selectedSlot) ?? offers[0] ?? null;

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label="Dao Way Glimpse Offers"
      data-testid="way-glimpse-modal"
      style={{
        position: "absolute",
        inset: 0,
        display: "flex",
        alignItems: "center",
        justifyContent: "center",
        backgroundColor: "var(--ttd-backdrop)",
        padding: 18,
        zIndex: 30,
      }}
      onClick={onClose}
    >
      <div
        className="ttd-kit-card-framed ttd-parchment-window"
        style={{
          position: "relative",
          width: "min(960px, 94vw)",
          maxHeight: "88vh",
          display: "flex",
          flexDirection: "column",
          gap: 10,
          padding: 14,
          borderRadius: 6,
          border: "2px solid var(--ttd-brass-bright)",
          boxShadow: "0 18px 48px var(--ttd-shadow)",
          overflow: "hidden",
          color: "var(--ttd-ink-dark)",
        }}
        onClick={(ev) => ev.stopPropagation()}
      >
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tl" />
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tr" />
        <img
          src={WATERMARK_BAGUA_URL}
          alt=""
          aria-hidden="true"
          style={{
            position: "absolute",
            right: -36,
            bottom: -36,
            width: 240,
            height: 240,
            objectFit: "contain",
            opacity: 0.08,
            pointerEvents: "none",
          }}
        />

        {/* Header ribbon */}
        <header
          className="ttd-kit-header-ribbon"
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 10,
            padding: "6px 12px",
          }}
        >
          <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
            <img src={WAY_SEAL_ICON} alt="" aria-hidden="true" width={26} height={26} style={{ objectFit: "contain" }} />
            <div>
              <h2
                style={{
                  margin: 0,
                  fontFamily: "var(--ttd-font-heading)",
                  fontSize: 20,
                  fontWeight: 700,
                  color: "var(--ttd-gold-text)",
                  lineHeight: 1.1,
                }}
              >
                Glimpse of The Way (Đạo)
              </h2>
              <div style={{ fontSize: 11, color: "var(--ttd-bone-muted)" }}>
                Preview a Way&apos;s capstone, branches, and lore before spending a glimpse
              </div>
            </div>
          </div>

          <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
            <span
              style={{
                padding: "2px 8px",
                borderRadius: 3,
                border: "1px solid var(--ttd-brass-bright)",
                backgroundColor: "var(--ttd-lacquer-deep)",
                color: "var(--ttd-gold-tab)",
                fontSize: 11,
                fontVariantNumeric: "tabular-nums",
              }}
            >
              Unspent: {unspentPoints} pt
            </span>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              onClick={onClose}
              aria-label="Close glimpse modal"
              data-testid="btn-close-way-glimpse-modal"
            >
              ×
            </button>
          </div>
        </header>

        <img
          src="/assets/ui/ornaments/divider_brass_filigree.png"
          alt=""
          aria-hidden="true"
          style={{ width: "100%", height: 8, objectFit: "contain", opacity: 0.78 }}
        />

        {/* Offer cards */}
        {offers.length === 0 ? (
          <div style={{ padding: 20, textAlign: "center", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            No Dao Way glimpse offers are currently waiting.
          </div>
        ) : (
          <div
            style={{
              display: "grid",
              gridTemplateColumns: `repeat(${Math.min(3, offers.length)}, minmax(0, 1fr))`,
              gap: 10,
              overflowY: "auto",
              paddingBottom: 4,
              position: "relative",
            }}
          >
            {offers.map((offer) => {
              const catalogMeta = waysCatalog.find((w) => w.id === offer.way_id);
              const isSelected = selectedOffer?.slot_index === offer.slot_index;
              const isLoadedWay = activeWay?.way_id === offer.way_id;
              const keystones = isLoadedWay
                ? activeWay.nodes.filter((n) => n.kind.toLowerCase().includes("keystone") || n.kind.toLowerCase().includes("cap")).slice(0, 2)
                : [];

              return (
                <article
                  key={`${offer.slot_index}-${offer.way_id}`}
                  data-testid={`glimpse-offer-card-${offer.slot_index}`}
                  onClick={() => setSelectedSlot(offer.slot_index)}
                  style={{
                    display: "flex",
                    flexDirection: "column",
                    gap: 8,
                    padding: 10,
                    borderRadius: 4,
                    border: isSelected
                      ? "2px solid var(--ttd-crimson-lacquer)"
                      : "1px solid var(--ttd-sepia-line)",
                    backgroundColor: isSelected
                      ? "var(--ttd-parchment-light)"
                      : "var(--ttd-parchment-card)",
                    cursor: "pointer",
                    boxShadow: isSelected
                      ? "0 6px 16px var(--ttd-shadow)"
                      : "inset 0 1px 0 var(--ttd-parchment-light)",
                  }}
                >
                  <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                    <span
                      className="ttd-kit-crest-socket"
                      style={{ width: 42, height: 42, flexShrink: 0 }}
                    >
                      <img
                        src={resolveElementIcon(offer.category, useCb)}
                        alt=""
                        aria-hidden="true"
                        width={24}
                        height={24}
                        style={{ objectFit: "contain" }}
                      />
                    </span>
                    <div style={{ minWidth: 0 }}>
                      <h3
                        style={{
                          margin: 0,
                          fontFamily: "var(--ttd-font-heading)",
                          fontSize: 17,
                          color: "var(--ttd-ink-dark)",
                          lineHeight: 1.15,
                        }}
                      >
                        {offer.name}
                      </h3>
                      <div style={{ fontSize: 10.5, color: "var(--ttd-ink-muted)" }}>
                        {catalogMeta?.title ?? offer.category} · {offer.category}
                      </div>
                    </div>
                  </div>

                  <div
                    style={{
                      padding: "6px 8px",
                      borderRadius: 3,
                      border: "1px solid var(--ttd-parchment-border)",
                      backgroundColor: "var(--ttd-parchment-recess)",
                      fontSize: 12,
                      lineHeight: 1.45,
                      color: "var(--ttd-ink-dark)",
                    }}
                  >
                    {offer.summary || catalogMeta?.summary || "An ancient road inscribed on the Dao Tablet."}
                  </div>

                  <div
                    style={{
                      display: "flex",
                      flexWrap: "wrap",
                      gap: 5,
                      fontSize: 10.5,
                      color: "var(--ttd-ink-gilt)",
                      fontWeight: 700,
                    }}
                  >
                    <span>
                      {catalogMeta !== undefined
                        ? `${catalogMeta.nodeCount} nodes · ${catalogMeta.edgeCount} links`
                        : "Way Branch"}
                    </span>
                    <span>·</span>
                    <span>Cost: 1 Glimpse</span>
                  </div>

                  {keystones.length > 0 && (
                    <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
                      <div style={{ fontSize: 10, fontWeight: 700, textTransform: "uppercase", color: "var(--ttd-ink-muted)" }}>
                        Capstone / Branch Preview
                      </div>
                      {keystones.map((ks) => (
                        <div
                          key={ks.id}
                          style={{
                            padding: "4px 6px",
                            borderRadius: 3,
                            border: "1px solid var(--ttd-sepia-line)",
                            backgroundColor: "var(--ttd-parchment-light)",
                            fontSize: 11,
                          }}
                        >
                          <strong>{ks.label || `Node #${ks.id}`}</strong>
                          {ks.mod_summaries.length > 0 && (
                            <div style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>
                              {ks.mod_summaries.slice(0, 2).join(" · ")}
                            </div>
                          )}
                        </div>
                      ))}
                    </div>
                  )}

                  <div style={{ display: "flex", gap: 6, marginTop: "auto", paddingTop: 4 }}>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busy}
                      data-testid={`btn-modal-inspect-${offer.way_id}`}
                      onClick={(ev) => {
                        ev.stopPropagation();
                        onInspectWay(offer.way_id);
                        onClose();
                      }}
                    >
                      Inspect Graph
                    </button>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact ttd-btn-commit"
                      disabled={busy}
                      data-testid={`btn-modal-glimpse-${offer.slot_index}`}
                      onClick={(ev) => {
                        ev.stopPropagation();
                        onCommitGlimpse(offer.slot_index);
                        onClose();
                      }}
                    >
                      Commit Glimpse
                    </button>
                  </div>
                </article>
              );
            })}
          </div>
        )}

        {/* Footer confirm bar */}
        <footer
          style={{
            position: "relative",
            display: "flex",
            justifyContent: "space-between",
            alignItems: "center",
            gap: 8,
            paddingTop: 6,
            borderTop: "1px solid var(--ttd-sepia-line)",
            fontSize: 11,
            color: "var(--ttd-ink-muted)",
          }}
        >
          <span>
            {selectedOffer !== null
              ? `Selected: ${selectedOffer.name} (Slot ${selectedOffer.slot_index + 1})`
              : "Select a Way card to preview"}
          </span>
          <div style={{ display: "flex", gap: 6 }}>
            <button type="button" className="ttd-btn ttd-btn-compact" onClick={onClose}>
              Cancel
            </button>
            {selectedOffer !== null && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busy}
                onClick={() => {
                  onCommitGlimpse(selectedOffer.slot_index);
                  onClose();
                }}
              >
                Glimpse {selectedOffer.name}
              </button>
            )}
          </div>
        </footer>
      </div>
    </div>
  );
}
