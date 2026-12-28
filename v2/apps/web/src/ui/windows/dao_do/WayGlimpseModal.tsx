/**
 * Song-Ming carved-rosewood & warm-parchment `WayGlimpseModal` mirroring
 * `dao_do/way_glimpse_modal.gd` (`V20` M-WG-01..02 + Wave 25a parity).
 *
 * Includes `FocusCategoryBar` (Sect-Stele Attunement) wired to reroll,
 * `GlimpseResumeBanner`, `is_avatar` fifth-slot banner, `WayGlimpseCard`s
 * with all capstones, inline armed confirm, and pinned commit footer.
 * Strictly zero raw color literals, zero unsafe casts, LF only.
 */

import { useEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import type { DaoWayGraphView, DaoWayOfferDto } from "@ttd/bridge-types";
import { trUiText } from "../../../l10n/ui_text.js";
import { WATERMARK_BAGUA_URL } from "../../components/asset_resolvers.js";
import { InlineSymbol } from "../../components/InlineSymbol.js";
import { RosewoodModalFrame } from "../../components/RosewoodModalFrame.js";
import { getWindowL10n, useWindowLocale } from "../../components/window_runtime.js";
import { useModalFocusTrap } from "../../overlays/modal_focus.js";
import { useFullScreenEscUnwind } from "../fight/escape_guard.js";
import type { WayExtraMeta } from "./dao_catalog_extras.js";
import type { WayCatalogEntry } from "./dao_data_client.js";
import { WayGlimpseCard } from "./WayGlimpseCard.js";

const FOCUS_CATEGORIES = [
  "",
  "arms",
  "arts",
  "companion",
  "craft",
  "defense",
  "element",
  "heaven",
  "life",
  "rules",
  "soul",
] as const;

export interface WayGlimpseModalProps {
  readonly offers: readonly DaoWayOfferDto[];
  readonly waysCatalog: readonly WayCatalogEntry[];
  readonly wayExtrasById?: ReadonlyMap<string, WayExtraMeta>;
  readonly activeWay: DaoWayGraphView | null;
  readonly initialSlot?: number | null;
  readonly unspentPoints: number;
  readonly unlockedWayCount?: number;
  readonly hasFifthDaoSlot?: boolean | null;
  readonly avatarWayId?: string | null;
  readonly isAvatarGlimpse?: boolean | null;
  readonly focusCategory?: string;
  readonly busy: boolean;
  readonly readOnly?: boolean;
  readonly hasPendingGlimpse?: boolean;
  readonly rerollsUsed?: number;
  readonly pinnedWayId?: string | null;
  readonly onSetFocusCategory?: (category: string) => void;
  readonly onCommitGlimpse: (slotIndex: number) => void;
  readonly onRerollGlimpse?: (focusCategory: string) => void;
  readonly onConfirmUnlock: (wayId: string, startNodeId: number) => void;
  readonly onDeclineGlimpse: () => void;
  readonly onInspectWay: (wayId: string) => void;
  readonly onClose: () => void;
}

const WAY_SEAL_ICON = "/assets/icons/ui/seal_way_glimpsed.png";

/** Interactive modal previewing Dao Way glimpse offers before permanent commitment. */
export function WayGlimpseModal({
  offers,
  waysCatalog,
  wayExtrasById,
  activeWay,
  initialSlot = null,
  unspentPoints,
  unlockedWayCount = 0,
  hasFifthDaoSlot = null,
  avatarWayId = null,
  isAvatarGlimpse = null,
  focusCategory = "",
  busy,
  readOnly = false,
  hasPendingGlimpse = false,
  rerollsUsed = 0,
  pinnedWayId = null,
  onSetFocusCategory,
  onCommitGlimpse,
  onRerollGlimpse,
  onConfirmUnlock,
  onDeclineGlimpse,
  onInspectWay,
  onClose,
}: WayGlimpseModalProps) {
  const locale = useWindowLocale();
  const l10n = getWindowL10n();
  const dialogRef = useRef<HTMLDivElement | null>(null);
  const defaultSlot = initialSlot ?? offers[0]?.slot_index ?? 0;
  const [selectedSlot, setSelectedSlot] = useState<number>(defaultSlot);
  const [armedAction, setArmedAction] = useState<string | null>(null);
  const [selectedFocus, setSelectedFocus] = useState<string>(focusCategory);

  useModalFocusTrap(dialogRef);

  useEffect(() => {
    setSelectedSlot(initialSlot ?? offers[0]?.slot_index ?? 0);
    setArmedAction(null);
  }, [initialSlot, offers]);

  useEffect(() => {
    setSelectedFocus(focusCategory);
  }, [focusCategory]);

  useFullScreenEscUnwind(() => {
    if (armedAction !== null) setArmedAction(null);
    else onClose();
    return true;
  });

  const isAvatarSlot =
    isAvatarGlimpse === true ||
    (isAvatarGlimpse == null &&
      hasFifthDaoSlot === true &&
      (avatarWayId === null || avatarWayId.trim().length === 0) &&
      unlockedWayCount >= 4);
  const canReroll =
    hasPendingGlimpse &&
    rerollsUsed < 1 &&
    (pinnedWayId === null || pinnedWayId === undefined || pinnedWayId.trim().length === 0) &&
    onRerollGlimpse !== undefined;

  const selectedOffer = offers.find((o) => o.slot_index === selectedSlot) ?? offers[0] ?? null;

  const handleCommitSelected = (): void => {
    if (selectedOffer === null) return;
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
  };

  const unspentBadge = (
    <span className="dao-glimpse-unspent-badge">
      {trUiText(locale, `Unspent: ${unspentPoints} pt`, `Chưa dùng: ${unspentPoints} điểm`, `未分配：${unspentPoints} 点`, l10n)}
    </span>
  );

  const footerNode = (
    <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 8, width: "100%", flexWrap: "wrap" }}>
      <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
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
      <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
        {hasPendingGlimpse && onRerollGlimpse !== undefined && (
          <button
            type="button"
            className="ttd-v1-footer-btn"
            disabled={busy || readOnly || !canReroll}
            data-testid="btn-modal-reroll-glimpse"
            title={
              rerollsUsed >= 1
                ? trUiText(locale, "Reroll already used (1 max per glimpse).", "Đã dùng lượt đổi cơ duyên (tối đa 1 lần).", "本轮灵光已重随过（最多1次）。", l10n)
                : pinnedWayId !== null && pinnedWayId.trim().length > 0
                  ? trUiText(locale, "Fixed Way offers cannot be rerolled.", "Cơ duyên cố định không thể đổi.", "固定机缘无法重随。", l10n)
                  : undefined
            }
            onClick={() => onRerollGlimpse(selectedFocus)}
          >
            {trUiText(locale, "Reroll Glimpse", "Đổi Cơ Duyên", "重随灵光", l10n)} ({Math.max(0, 1 - rerollsUsed)}/1)
          </button>
        )}
        {hasPendingGlimpse && (
          <button
            type="button"
            className={`ttd-v1-footer-btn ${armedAction === "decline" ? "ttd-btn-commit" : ""}`}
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
          <button type="button" className="ttd-v1-footer-btn" onClick={() => setArmedAction(null)}>
            {trUiText(locale, "Cancel", "Hủy", "取消", l10n)}
          </button>
        )}
        <button type="button" className="ttd-v1-footer-btn" onClick={onClose}>
          {hasPendingGlimpse
            ? trUiText(locale, "Keep Open", "Giữ Mở", "保持打开", l10n)
            : trUiText(locale, "Close", "Đóng", "关闭", l10n)}
        </button>
        {selectedOffer !== null && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={busy || readOnly}
            data-testid={`btn-modal-glimpse-${selectedOffer.slot_index}`}
            onClick={handleCommitSelected}
          >
            {hasPendingGlimpse
              ? armedAction === `unlock:${selectedOffer.way_id}`
                ? trUiText(locale, `Confirm Unlock: ${selectedOffer.name}?`, `Xác nhận mở: ${selectedOffer.name}?`, `确认开启：${selectedOffer.name}？`, l10n)
                : trUiText(locale, `Unlock: ${selectedOffer.name}`, `Mở: ${selectedOffer.name}`, `开启：${selectedOffer.name}`, l10n)
              : trUiText(locale, `Glimpse ${selectedOffer.name}`, `Cảm ngộ ${selectedOffer.name}`, `感悟 ${selectedOffer.name}`, l10n)}
          </button>
        )}
      </div>
    </div>
  );

  const modalTitle = isAvatarSlot
    ? trUiText(locale, "Fifth Way — Avatar Ascension Glimpse", "Đạo Thứ Năm — Cơ Duyên Hóa Thần", "第五大道 — 化神灵光", l10n)
    : trUiText(locale, "Glimpse of The Way (Đạo)", "Cảm Ngộ Đại Đạo", "大道灵光", l10n);

  const modalNode = (
    <div ref={dialogRef} style={{ display: "contents" }}>
      <RosewoodModalFrame
        width={1140}
        maxWidth="calc(100vw - 28px)"
        maxHeight="calc(100vh - 36px)"
        title={modalTitle}
        emblemUrl={WAY_SEAL_ICON}
        badges={unspentBadge}
        footer={footerNode}
        scrimClose
        onClose={onClose}
        closeTestId="btn-close-way-glimpse-modal"
        testId="way-glimpse-modal"
        backdropTestId="way-glimpse-modal-backdrop"
        zIndexVar="--ttd-z-event-modal"
        showCorners
      >
        <div style={{ position: "relative", display: "flex", flexDirection: "column", gap: 9 }}>
          <img
            src={WATERMARK_BAGUA_URL}
            alt=""
            aria-hidden="true"
            style={{ position: "absolute", right: -28, bottom: -28, width: 240, height: 240, objectFit: "contain", opacity: 0.08, pointerEvents: "none" }}
          />

          {/* GlimpseContext dark context strip */}
          <div data-testid="way-glimpse-context-bar" className="dao-glimpse-context-bar">
            {trUiText(
              locale,
              "Preview each Way's crest, facets, requirements, and capstones before committing your Glimpse.",
              "Xem trước biểu ấn, ngũ diện, yêu cầu và đỉnh cao của từng Đại Đạo trước khi cảm ngộ.",
              "消耗顿悟前可预览每条大道的道印、五相、要求与核心顶点。",
              l10n,
            )}
          </div>

          {hasPendingGlimpse && (
            <div className="dao-glimpse-resume-banner" role="status" data-testid="glimpse-resume-banner">
              <InlineSymbol id="status_warn" size={14} gapRight={6} />
              <span>
                {trUiText(
                  locale,
                  "Resumed pending Glimpse — choose one Way below, reroll with Focus, or decline to continue.",
                  "Tiếp tục cơ duyên đang chờ — chọn một Đại Đạo bên dưới, đổi với Tập Trung, hoặc từ chối.",
                  "已恢复待决灵光——请选择一条大道、切换聚焦重随或放弃。",
                  l10n,
                )}
              </span>
            </div>
          )}

          {isAvatarSlot && (
            <div className="dao-glimpse-avatar-banner" role="status" data-testid="glimpse-avatar-banner">
              <InlineSymbol id="badge_star_dao" size={14} gapRight={6} />
              <span>
                {trUiText(
                  locale,
                  "Fifth Way (Avatar Dao): grants a bonus Dao slot beyond the standard 4-Way limit.",
                  "Đại Đạo thứ 5 (Hóa Thần): mở thêm một ô Đại Đạo vượt giới hạn 4 Đại Đạo thường.",
                  "第五大道（化神）：在常规四条大道上限外额外开启一个大道槽位。",
                  l10n,
                )}
              </span>
            </div>
          )}

          {/* FocusCategoryBar (Sect-Stele Attunement) */}
          <div className="dao-glimpse-focus-bar" data-testid="glimpse-focus-category-bar">
            <label htmlFor="dao-glimpse-focus-select" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-text)", fontWeight: 600 }}>
              {trUiText(locale, "Sect-Stele Attunement (Focus):", "Cảm Ứng Đạo Bia (Tập trung):", "道碑感应（聚焦类别）：", l10n)}
            </label>
            <select
              id="dao-glimpse-focus-select"
              className="dao-select"
              value={selectedFocus}
              disabled={busy || readOnly}
              data-testid="select-glimpse-focus-category"
              onChange={(ev) => {
                const next = ev.currentTarget.value;
                setSelectedFocus(next);
                onSetFocusCategory?.(next);
              }}
            >
              {FOCUS_CATEGORIES.map((cat) => (
                <option key={cat || "all"} value={cat}>
                  {cat ? cat : trUiText(locale, "Balanced (All)", "Cân bằng (Tất cả)", "均衡（全部）", l10n)}
                </option>
              ))}
            </select>
          </div>

          {offers.length === 0 ? (
            <div style={{ padding: 20, textAlign: "center", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
              {trUiText(locale, "No Dao Way glimpse offers are currently waiting.", "Hiện không có cơ duyên Đại Đạo nào đang chờ.", "当前暂无待决大道感悟。", l10n)}
            </div>
          ) : (
            <div
              style={{
                position: "relative",
                zIndex: 1,
                display: "grid",
                gridTemplateColumns: `repeat(${Math.min(3, offers.length)}, minmax(0, 1fr))`,
                gap: 12,
              }}
            >
              {offers.map((offer) => (
                <WayGlimpseCard
                  key={`${offer.slot_index}-${offer.way_id}`}
                  offer={offer}
                  catalogMeta={waysCatalog.find((w) => w.id === offer.way_id)}
                  wayExtra={wayExtrasById?.get(offer.way_id)}
                  activeWay={activeWay}
                  isSelected={selectedOffer?.slot_index === offer.slot_index}
                  busy={busy}
                  locale={locale}
                  l10n={l10n}
                  onSelect={() => { setSelectedSlot(offer.slot_index); setArmedAction(null); }}
                  onInspect={() => { onInspectWay(offer.way_id); onClose(); }}
                />
              ))}
            </div>
          )}
        </div>
      </RosewoodModalFrame>
    </div>
  );

  return typeof document !== "undefined" ? createPortal(modalNode, document.body) : modalNode;
}
