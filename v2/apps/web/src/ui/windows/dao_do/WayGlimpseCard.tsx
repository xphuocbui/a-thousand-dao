/**
 * Individual Dao Way offer card for `WayGlimpseModal.tsx` mirroring `way_glimpse_modal.gd:1225-1565`.
 * - Enlarged `64x64` Way crest socket, category pill, `CardSlotSourceBadge`
 * - Italic `CardDaoQuote` epigraph + summary inset
 * - `Five Facets` chip grid, formatted `req` thresholds met, `CardNotRunBadge` warning
 * - Capstones preview rendered on ALL 3 offer cards (from `wayExtra.capstones`, never gated on activeWay!)
 * - Rich hover/focus tooltip card summarizing facets, quote, and capstones
 *
 * Strictly zero raw color literals, zero unsafe casts, zero raw checkmarks, LF only.
 */

import { useCallback, useLayoutEffect, useRef, useState, type CSSProperties } from "react";
import { createPortal } from "react-dom";
import type { DaoWayGraphView, DaoWayOfferDto } from "@ttd/bridge-types";
import { trUiText } from "../../../l10n/ui_text.js";
import type { L10nStore } from "../../../l10n/index.js";
import { InlineSymbol } from "../../components/InlineSymbol.js";
import type { UiLang } from "../../components/index.js";
import {
  resolveDaoNodeTitle,
  type FloatingCardPosition,
  type FloatingCardRect,
  type FloatingCardSize,
} from "./dao_card_format.js";
import {
  formatWayReqMet,
  resolveSlotSourceBadge,
  type WayCapstoneMeta,
  type WayExtraMeta,
} from "./dao_catalog_extras.js";
import type { WayCatalogEntry } from "./dao_data_client.js";
import { formatWayCategory } from "./dao_filters.js";
import { resolveWayEmblem } from "./WayHeaderPlaque.js";

/** Places a portaled `WayGlimpseCard` tooltip clear of the card's action button and within the viewport (`T-034`). */
export function computeGlimpseTooltipPosition(
  cardRect: FloatingCardRect,
  buttonRect: FloatingCardRect | null,
  tipSize: FloatingCardSize,
  viewport: FloatingCardSize,
  margin = 10,
): FloatingCardPosition {
  const w = Math.min(Math.max(tipSize.width, 180), Math.max(180, viewport.width - margin * 2));
  const h = Math.min(Math.max(tipSize.height, 44), Math.max(44, viewport.height - margin * 2));
  const clamp = (v: number, lo: number, hi: number): number => (hi < lo ? lo : Math.min(hi, Math.max(lo, v)));
  const maxX = Math.max(margin, viewport.width - w - margin);
  const maxY = Math.max(margin, viewport.height - h - margin);
  const centeredX = clamp(cardRect.x + (cardRect.width - w) * 0.5, margin, maxX);

  const candidates: FloatingCardPosition[] = [
    { left: centeredX, top: cardRect.y - h - 8 },
    { left: cardRect.x + cardRect.width + 8, top: cardRect.y + 8 },
    { left: cardRect.x - w - 8, top: cardRect.y + 8 },
    { left: centeredX, top: buttonRect !== null ? buttonRect.y - h - 10 : cardRect.y + 8 },
  ];

  const overlapsBtn = (left: number, top: number): boolean => {
    if (buttonRect === null || buttonRect.width <= 0 || buttonRect.height <= 0) return false;
    return (
      left < buttonRect.x + buttonRect.width + 4 &&
      left + w > buttonRect.x - 4 &&
      top < buttonRect.y + buttonRect.height + 4 &&
      top + h > buttonRect.y - 4
    );
  };

  for (const c of candidates) {
    const left = clamp(c.left, margin, maxX);
    const top = clamp(c.top, margin, maxY);
    if (!overlapsBtn(left, top)) {
      return { left: Math.round(left), top: Math.round(top) };
    }
  }
  return { left: Math.round(centeredX), top: Math.round(margin) };
}

export interface WayGlimpseCardProps {
  readonly offer: DaoWayOfferDto;
  readonly catalogMeta: WayCatalogEntry | undefined;
  readonly wayExtra: WayExtraMeta | undefined;
  readonly activeWay: DaoWayGraphView | null;
  readonly isSelected: boolean;
  readonly busy: boolean;
  readonly locale: UiLang;
  readonly l10n: L10nStore;
  readonly onSelect: () => void;
  readonly onInspect: () => void;
}

const WAY_SEAL_ICON = "/assets/icons/ui/seal_way_glimpsed.png";

const REQ_PILL_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 6,
  padding: "3px 8px",
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-bg)",
  color: "var(--ttd-gold-text)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
};

const TAG_PILL_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  padding: "1px 6px",
  borderRadius: 2,
  border: "1px solid var(--ttd-parchment-border)",
  backgroundColor: "var(--ttd-parchment-well)",
  color: "var(--ttd-ink-gilt)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 700,
};

/** Song-Ming Way Glimpse card with full v1 metadata parity & all-card capstone preview. */
export function WayGlimpseCard({
  offer,
  catalogMeta,
  wayExtra,
  activeWay,
  isSelected,
  busy,
  locale,
  l10n,
  onSelect,
  onInspect,
}: WayGlimpseCardProps) {
  const [tipOpen, setTipOpen] = useState(false);
  const [overBtn, setOverBtn] = useState(false);
  const [tipPos, setTipPos] = useState<FloatingCardPosition>({ left: 16, top: 16 });
  const cardRef = useRef<HTMLElement | null>(null);
  const inspectBtnRef = useRef<HTMLButtonElement | null>(null);
  const tipRef = useRef<HTMLDivElement | null>(null);
  const showTip = tipOpen && !overBtn;

  const updateTipPos = useCallback((): void => {
    if (typeof window === "undefined") return;
    const cardEl = cardRef.current;
    if (cardEl === null) return;
    const cr = cardEl.getBoundingClientRect();
    const br = inspectBtnRef.current?.getBoundingClientRect() ?? null;
    const tipEl = tipRef.current;
    const next = computeGlimpseTooltipPosition(
      { x: cr.left, y: cr.top, width: cr.width, height: cr.height },
      br !== null ? { x: br.left, y: br.top, width: br.width, height: br.height } : null,
      { width: tipEl?.offsetWidth || Math.min(340, Math.max(240, cr.width)), height: tipEl?.offsetHeight || 78 },
      { width: window.innerWidth, height: window.innerHeight },
    );
    setTipPos((prev) => (prev.left === next.left && prev.top === next.top ? prev : next));
  }, []);

  useLayoutEffect(() => {
    if (!showTip) return undefined;
    updateTipPos();
    if (typeof window === "undefined") return undefined;
    window.addEventListener("resize", updateTipPos);
    window.addEventListener("scroll", updateTipPos, true);
    return () => {
      window.removeEventListener("resize", updateTipPos);
      window.removeEventListener("scroll", updateTipPos, true);
    };
  }, [showTip, updateTipPos]);

  const srcBadge = resolveSlotSourceBadge(offer.source, locale);
  const reqText = formatWayReqMet(wayExtra?.req, locale);
  const facets = wayExtra?.facets ?? [];
  const daoQuote = wayExtra?.daoQuote ?? "";
  const gloss = wayExtra?.gloss ?? "";

  // Render capstones on ALL 3 offer cards from catalog extras; fall back to loaded graph if catalog is empty.
  const capstones: readonly WayCapstoneMeta[] =
    wayExtra && wayExtra.capstones.length > 0
      ? wayExtra.capstones
      : activeWay?.way_id === offer.way_id
        ? activeWay.nodes
            .filter((n) => {
              const k = n.kind.trim().toLowerCase();
              return k === "k" || k.includes("keystone") || k.includes("cap");
            })
            .map((n) => ({
              name: resolveDaoNodeTitle(n.label, n.kind, locale),
              effect: n.effect ?? "",
              tier: n.effect_tier ?? "",
              closes: n.closes ?? "",
              rivals: n.rivals ?? [],
              notRun: n.not_run === true,
            }))
        : [];
  const hasNotRun = (wayExtra?.hasNotRunCapstone ?? false) || capstones.some((c) => c.notRun);

  const tooltipNode = showTip ? (
    <div
      ref={tipRef}
      className="dao-glimpse-card-tooltip dao-glimpse-card-tooltip-portaled"
      role="tooltip"
      data-testid={`glimpse-card-tooltip-${offer.slot_index}`}
      style={{ left: `${tipPos.left}px`, top: `${tipPos.top}px` }}
    >
      <strong style={{ color: "var(--ttd-brass-bright)" }}>{offer.name}</strong>
      <div className="dao-muted">{srcBadge.label} · {reqText}</div>
      {capstones.length > 0 && (
        <div style={{ fontSize: "var(--ttd-text-xs)", marginTop: 2 }}>
          {trUiText(locale, "Capstones:", "Đỉnh cao:", "顶点：", l10n)}{" "}
          {capstones.map((c) => c.name).join(" · ")}
        </div>
      )}
    </div>
  ) : null;

  return (
    <article
      ref={cardRef}
      data-testid={`glimpse-offer-card-${offer.slot_index}`}
      tabIndex={0}
      onClick={onSelect}
      onMouseEnter={() => setTipOpen(true)}
      onMouseLeave={() => { setTipOpen(false); setOverBtn(false); }}
      onFocus={() => setTipOpen(true)}
      onBlur={() => setTipOpen(false)}
      onKeyDown={(ev) => {
        if (ev.key === "Enter" || ev.key === " ") {
          ev.preventDefault();
          onSelect();
        }
      }}
      style={{
        position: "relative",
        display: "flex",
        flexDirection: "column",
        gap: 7,
        padding: 10,
        borderRadius: 2,
        border: isSelected
          ? "2px solid var(--ttd-crimson-lacquer)"
          : "1px solid var(--ttd-sepia-line)",
        backgroundColor: isSelected
          ? "var(--ttd-row-paper-sel)"
          : "var(--ttd-parchment-card)",
        cursor: "pointer",
        boxShadow: isSelected
          ? "0 0 0 1px var(--ttd-gold-underline), 0 6px 18px var(--ttd-shadow)"
          : "inset 0 1px 0 var(--ttd-parchment-light)",
      }}
    >
      {/* Carved header crest plaque with 64x64 socket */}
      <div
        style={{
          display: "flex",
          alignItems: "center",
          gap: 10,
          padding: "7px 9px",
          borderRadius: 2,
          border: "1px solid var(--ttd-brass-line)",
          backgroundColor: "var(--ttd-lacquer-header)",
        }}
      >
        <span className="ttd-kit-crest-socket" style={{ width: 64, height: 64, flexShrink: 0 }}>
          <img
            src={resolveWayEmblem(offer.category)}
            alt=""
            aria-hidden="true"
            width={40}
            height={40}
            style={{ objectFit: "contain" }}
          />
        </span>
        <div style={{ minWidth: 0, flex: 1, display: "flex", flexDirection: "column", gap: 2 }}>
          <h3
            className="ttd-heading-on-wood"
            style={{
              margin: 0,
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-heading)",
              color: "var(--ttd-gold-tab)",
              lineHeight: 1.12,
            }}
          >
            {offer.name}
          </h3>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-brass-bright)", fontStyle: "italic" }}>
            {catalogMeta?.title || gloss || formatWayCategory(offer.category, locale)}
          </div>
        </div>
      </div>

      {/* Category, slot-source affinity & selected badges */}
      <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
        <span style={TAG_PILL_STYLE}>{formatWayCategory(offer.category, locale)}</span>
        <span
          className={`dao-slot-source-pill dao-slot-source-${srcBadge.id}`}
          data-testid={`glimpse-slot-source-${offer.slot_index}`}
        >
          {srcBadge.label}
        </span>
        {isSelected && (
          <span
            style={{
              ...TAG_PILL_STYLE,
              gap: 4,
              backgroundColor: "var(--ttd-crimson-lacquer)",
              color: "var(--ttd-gold-tab)",
              borderColor: "var(--ttd-crimson-edge)",
            }}
          >
            <InlineSymbol id="check_done" size={14} />
            <span>{trUiText(locale, "Selected", "Đang chọn", "已选中", l10n)}</span>
          </span>
        )}
      </div>

      {/* Italic Đạo Ngôn epigraph */}
      {daoQuote && (
        <div
          data-testid={`glimpse-dao-quote-${offer.slot_index}`}
          style={{
            fontSize: "var(--ttd-text-xs)",
            fontStyle: "italic",
            textAlign: "center",
            color: "var(--ttd-ink-gilt)",
            lineHeight: 1.38,
            padding: "2px 6px",
          }}
        >
          {daoQuote}
        </div>
      )}

      {/* Summary inset */}
      <div
        style={{
          padding: "6px 8px",
          borderRadius: 2,
          border: "1px solid var(--ttd-parchment-border)",
          backgroundColor: "var(--ttd-parchment-recess)",
          fontSize: "var(--ttd-text-compact)",
          lineHeight: 1.42,
          color: "var(--ttd-ink-dark)",
        }}
      >
        {offer.summary || catalogMeta?.summary || trUiText(locale, "An ancient road inscribed on the Dao Tablet.", "Một cổ đạo khắc ghi trên Đạo Bia.", "铭刻于道碑上的古老大道。", l10n)}
      </div>

      {/* Five Facets chip grid */}
      {facets.length > 0 && (
        <div data-testid={`glimpse-facets-${offer.slot_index}`} style={{ display: "flex", flexDirection: "column", gap: 3 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-muted)" }}>
            <InlineSymbol id="badge_star_dao" size={12} />
            <span>{trUiText(locale, "Five Facets", "Ngũ Diện", "五重道相", l10n)}</span>
          </div>
          <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
            {facets.map((f) => (
              <span key={f.id} style={TAG_PILL_STYLE}>
                {f.gloss ? `${f.name} · ${f.gloss}` : f.name}
              </span>
            ))}
          </div>
        </div>
      )}

      {/* Formatted requirement thresholds met */}
      <div style={REQ_PILL_STYLE} data-testid={`glimpse-req-${offer.slot_index}`}>
        <img src={WAY_SEAL_ICON} alt="" width={14} height={14} style={{ objectFit: "contain" }} />
        <span>
          {reqText}
          {catalogMeta !== undefined ? ` · ${catalogMeta.nodeCount}n/${catalogMeta.edgeCount}e` : ""}
        </span>
      </div>

      {/* Capstones preview (ALL capstones on ALL 3 offer cards) */}
      {capstones.length > 0 && (
        <div data-testid={`glimpse-capstones-${offer.slot_index}`} style={{ display: "flex", flexDirection: "column", gap: 3 }}>
          <div style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, textTransform: "uppercase", color: "var(--ttd-ink-muted)" }}>
            {trUiText(locale, `Capstones (${capstones.length})`, `Đỉnh Cao (${capstones.length})`, `核心顶点 (${capstones.length})`, l10n)}
          </div>
          {capstones.map((ks, idx) => (
            <div
              key={`${ks.name}-${idx}`}
              style={{
                padding: "3px 6px",
                borderRadius: 2,
                border: "1px solid var(--ttd-sepia-line)",
                backgroundColor: "var(--ttd-parchment-light)",
                fontSize: "var(--ttd-text-xs)",
              }}
            >
              <strong>{ks.name}</strong>
              {ks.closes && (
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  {trUiText(locale, `Price: ${ks.closes}`, `Cái giá: ${ks.closes}`, `代价：${ks.closes}`, l10n)}
                </div>
              )}
            </div>
          ))}
        </div>
      )}

      {hasNotRun && (
        <div className="dao-hover-badge-warn" data-testid={`glimpse-not-run-${offer.slot_index}`}>
          <InlineSymbol id="status_warn" size={13} gapRight={5} />
          <span>{trUiText(locale, "Out-of-fight rule — not yet active", "Quy tắc ngoài chiến đấu — chưa kích hoạt", "非战斗规则 — 暂未生效", l10n)}</span>
        </div>
      )}

      <div style={{ display: "flex", gap: 6, marginTop: "auto", paddingTop: 4 }}>
        <button
          ref={inspectBtnRef}
          type="button"
          className="ttd-wood-btn"
          style={{ width: "100%", padding: "4px 10px", fontSize: "var(--ttd-text-xs)" }}
          disabled={busy}
          data-testid={`btn-modal-inspect-${offer.way_id}`}
          onMouseEnter={() => setOverBtn(true)}
          onMouseLeave={() => setOverBtn(false)}
          onClick={(ev) => {
            ev.stopPropagation();
            onInspect();
          }}
        >
          {trUiText(locale, "Inspect Graph", "Xem Tinh Đồ", "查看星图", l10n)}
        </button>
      </div>

      {/* Portaled hover/focus card tooltip positioned strictly clear of buttons (`T-034`) */}
      {tooltipNode !== null &&
        (typeof document !== "undefined" ? createPortal(tooltipNode, document.body) : tooltipNode)}
    </article>
  );
}
