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
import { trUiText } from "../../../l10n/ui_text.js";
import { WATERMARK_BAGUA_URL } from "../../components/asset_resolvers.js";
import { getWindowL10n, useWindowLocale } from "../../components/window_runtime.js";
import { shouldIgnoreWindowEscape } from "../fight/escape_guard.js";
import type { WayCatalogEntry } from "./dao_data_client.js";

export interface WayGlimpseModalProps {
  readonly offers: readonly DaoWayOfferDto[];
  readonly waysCatalog: readonly WayCatalogEntry[];
  readonly activeWay: DaoWayGraphView | null;
  readonly initialSlot?: number | null;
  readonly unspentPoints: number;
  readonly busy: boolean;
  readonly readOnly?: boolean;
  readonly hasPendingGlimpse?: boolean;
  readonly onCommitGlimpse: (slotIndex: number) => void;
  readonly onConfirmUnlock: (wayId: string, startNodeId: number) => void;
  readonly onDeclineGlimpse: () => void;
  readonly onInspectWay: (wayId: string) => void;
  readonly onClose: () => void;
}

const WAY_SEAL_ICON = "/assets/icons/ui/seal_way_glimpsed.png";

const WAY_CATEGORY_EMBLEMS: Readonly<Record<string, string>> = {
  arms: "/assets/icons/ui/badge_combat_jian.png",
  arts: "/assets/icons/ui/medallion_battle_clash.png",
  companion: "/assets/icons/ui/win_beasts.png",
  craft: "/assets/icons/ui/bubble_work.png",
  defense: "/assets/icons/ui/status_shield.png",
  element: "/assets/icons/ui/badge_star_dao.png",
  heaven: "/assets/icons/ui/badge_cat_tribulation.png",
  life: "/assets/icons/hud/res_lifespan.png",
  rules: "/assets/icons/ui/win_dao_do.png",
  soul: "/assets/icons/ui/tp_than_hon.png",
};

function resolveWayCategoryEmblem(category: string): string {
  return WAY_CATEGORY_EMBLEMS[category.trim().toLowerCase()] ?? WAY_SEAL_ICON;
}

/** Interactive modal previewing Dao Way glimpse offers before permanent commitment. */
export function WayGlimpseModal({
  offers,
  waysCatalog,
  activeWay,
  initialSlot = null,
  unspentPoints,
  busy,
  readOnly = false,
  hasPendingGlimpse = false,
  onCommitGlimpse,
  onConfirmUnlock,
  onDeclineGlimpse,
  onInspectWay,
  onClose,
}: WayGlimpseModalProps) {
  const locale = useWindowLocale();
  const l10n = getWindowL10n();
  const defaultSlot = initialSlot ?? offers[0]?.slot_index ?? 0;
  const [selectedSlot, setSelectedSlot] = useState<number>(defaultSlot);
  const [armedAction, setArmedAction] = useState<string | null>(null);

  useEffect(() => {
    setSelectedSlot(initialSlot ?? offers[0]?.slot_index ?? 0);
    setArmedAction(null);
  }, [initialSlot, offers]);

  useEffect(() => {
    const onKey = (ev: KeyboardEvent): void => {
      if (shouldIgnoreWindowEscape(ev)) return;
      ev.preventDefault();
      if (armedAction !== null) setArmedAction(null);
      else onClose();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [armedAction, onClose]);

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
                  fontSize: "var(--ttd-text-heading)",
                  fontWeight: 700,
                  color: "var(--ttd-gold-text)",
                  lineHeight: 1.1,
                }}
              >
                {trUiText(locale, "Glimpse of The Way (Đạo)", "Cảm Ngộ Đại Đạo", "大道灵光", l10n)}
              </h2>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                {trUiText(
                  locale,
                  "Preview a Way's capstone, branches, and lore before spending a glimpse",
                  "Xem trước then chốt, nhánh và điển tích của Đại Đạo trước khi cảm ngộ",
                  "消耗感悟前可预览此大道核心、分支与典故",
                  l10n,
                )}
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
                fontSize: "var(--ttd-text-xs)",
                fontVariantNumeric: "tabular-nums",
              }}
            >
              {trUiText(locale, `Unspent: ${unspentPoints} pt`, `Chưa dùng: ${unspentPoints} điểm`, `未分配：${unspentPoints} 点`, l10n)}
            </span>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              onClick={onClose}
              aria-label={trUiText(locale, "Close glimpse modal", "Đóng cửa sổ cảm ngộ", "关闭感悟弹窗", l10n)}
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
            {trUiText(locale, "No Dao Way glimpse offers are currently waiting.", "Hiện không có cơ duyên Đại Đạo nào đang chờ.", "当前暂无待决大道感悟。", l10n)}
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
              const keystones = isLoadedWay && activeWay !== null
                ? activeWay.nodes
                    .filter((n) => {
                      const k = n.kind.trim().toLowerCase();
                      return k === "k" || k.includes("keystone") || k.includes("cap");
                    })
                    .slice(0, 2)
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
                        src={resolveWayCategoryEmblem(offer.category)}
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
                          fontSize: "var(--ttd-text-large)",
                          color: "var(--ttd-ink-dark)",
                          lineHeight: 1.15,
                        }}
                      >
                        {offer.name}
                      </h3>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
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
                      fontSize: "var(--ttd-text-compact)",
                      lineHeight: 1.45,
                      color: "var(--ttd-ink-dark)",
                    }}
                  >
                    {offer.summary || catalogMeta?.summary || trUiText(locale, "An ancient road inscribed on the Dao Tablet.", "Một cổ đạo khắc ghi trên Đạo Bia.", "铭刻于道碑上的古老大道。", l10n)}
                  </div>

                  <div
                    style={{
                      display: "flex",
                      flexWrap: "wrap",
                      gap: 5,
                      fontSize: "var(--ttd-text-xs)",
                      color: "var(--ttd-ink-gilt)",
                      fontWeight: 700,
                    }}
                  >
                    <span>
                      {catalogMeta !== undefined
                        ? trUiText(
                            locale,
                            `${catalogMeta.nodeCount} nodes · ${catalogMeta.edgeCount} links`,
                            `${catalogMeta.nodeCount} nút · ${catalogMeta.edgeCount} liên kết`,
                            `${catalogMeta.nodeCount} 节点 · ${catalogMeta.edgeCount} 连线`,
                            l10n,
                          )
                        : trUiText(locale, "Way Branch", "Nhánh Đại Đạo", "大道分支", l10n)}
                    </span>
                    <span>·</span>
                    <span>{trUiText(locale, "Cost: 1 Glimpse", "Tốn: 1 Đốn Ngộ", "消耗：1 次顿悟", l10n)}</span>
                  </div>

                  {keystones.length > 0 && (
                    <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
                      <div style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, textTransform: "uppercase", color: "var(--ttd-ink-muted)" }}>
                        {trUiText(locale, "Capstone / Branch Preview", "Xem Trước Đỉnh Cao / Nhánh", "顶点 / 分支预览", l10n)}
                      </div>
                      {keystones.map((ks) => (
                        <div
                          key={ks.id}
                          style={{
                            padding: "4px 6px",
                            borderRadius: 3,
                            border: "1px solid var(--ttd-sepia-line)",
                            backgroundColor: "var(--ttd-parchment-light)",
                            fontSize: "var(--ttd-text-xs)",
                          }}
                        >
                          <strong>{ks.label || `Node #${ks.id}`}</strong>
                          {ks.mod_summaries.length > 0 && (
                            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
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
                      {trUiText(locale, "Inspect Graph", "Xem Tinh Đồ", "查看星图", l10n)}
                    </button>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact ttd-btn-commit"
                      disabled={busy || readOnly}
                      data-testid={`btn-modal-glimpse-${offer.slot_index}`}
                      onClick={(ev) => {
                        ev.stopPropagation();
                        if (hasPendingGlimpse) {
                          const armKey = `unlock:${offer.way_id}`;
                          if (armedAction !== armKey) {
                            setArmedAction(armKey);
                            return;
                          }
                          setArmedAction(null);
                          const startId = isLoadedWay && activeWay !== null ? activeWay.start_id : 0;
                          onConfirmUnlock(offer.way_id, startId);
                        } else {
                          onCommitGlimpse(offer.slot_index);
                        }
                      }}
                    >
                      {hasPendingGlimpse
                        ? armedAction === `unlock:${offer.way_id}`
                          ? trUiText(locale, "Confirm Unlock?", "Xác nhận mở?", "确认开启？", l10n)
                          : trUiText(locale, "Unlock Way", "Mở Đại Đạo", "开启大道", l10n)
                        : trUiText(locale, "Commit Glimpse", "Cảm Ngộ", "确认感悟", l10n)}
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
            fontSize: "var(--ttd-text-xs)",
            color: "var(--ttd-ink-muted)",
          }}
        >
          <span>
            {selectedOffer !== null
              ? trUiText(
                  locale,
                  `Selected: ${selectedOffer.name} (Slot ${selectedOffer.slot_index + 1})`,
                  `Đã chọn: ${selectedOffer.name} (Ô ${selectedOffer.slot_index + 1})`,
                  `已选：${selectedOffer.name}（槽位 ${selectedOffer.slot_index + 1}）`,
                  l10n,
                )
              : trUiText(locale, "Select a Way card to preview", "Chọn thẻ Đại Đạo để xem trước", "请选择大道卡片预览", l10n)}
          </span>
          <div style={{ display: "flex", gap: 6 }}>
            {hasPendingGlimpse && (
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${armedAction === "decline" ? "ttd-btn-commit" : ""}`}
                disabled={busy || readOnly}
                data-testid="btn-modal-decline-glimpse"
                onClick={() => {
                  if (armedAction !== "decline") {
                    setArmedAction("decline");
                    return;
                  }
                  setArmedAction(null);
                  onDeclineGlimpse();
                }}
              >
                {armedAction === "decline"
                  ? trUiText(locale, "Confirm Decline?", "Xác nhận từ chối?", "确认放弃？", l10n)
                  : trUiText(locale, "Decline Glimpse", "Từ Chối Cơ Duyên", "放弃感悟", l10n)}
              </button>
            )}
            {armedAction !== null && (
              <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => setArmedAction(null)}>
                {trUiText(locale, "Cancel", "Hủy", "取消", l10n)}
              </button>
            )}
            <button type="button" className="ttd-btn ttd-btn-compact" onClick={onClose}>
              {hasPendingGlimpse
                ? trUiText(locale, "Keep Open", "Giữ Mở", "保持打开", l10n)
                : trUiText(locale, "Cancel", "Hủy", "取消", l10n)}
            </button>
            {selectedOffer !== null && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busy || readOnly}
                onClick={() => {
                  if (hasPendingGlimpse) {
                    const armKey = `unlock:${selectedOffer.way_id}`;
                    if (armedAction !== armKey) {
                      setArmedAction(armKey);
                      return;
                    }
                    setArmedAction(null);
                    const startId = activeWay?.way_id === selectedOffer.way_id ? activeWay.start_id : 0;
                    onConfirmUnlock(selectedOffer.way_id, startId);
                  } else {
                    onCommitGlimpse(selectedOffer.slot_index);
                  }
                }}
              >
                {hasPendingGlimpse
                  ? armedAction === `unlock:${selectedOffer.way_id}`
                    ? trUiText(locale, `Confirm Unlock: ${selectedOffer.name}?`, `Xác nhận mở: ${selectedOffer.name}?`, `确认开启：${selectedOffer.name}？`, l10n)
                    : trUiText(locale, `Unlock: ${selectedOffer.name}`, `Mở: ${selectedOffer.name}`, `开启：${selectedOffer.name}`, l10n)
                  : trUiText(locale, `Glimpse ${selectedOffer.name}`, `Cảm ngộ ${selectedOffer.name}`, `感悟 ${selectedOffer.name}`, l10n)}
              </button>
            )}
          </div>
        </footer>
      </div>
    </div>
  );
}
