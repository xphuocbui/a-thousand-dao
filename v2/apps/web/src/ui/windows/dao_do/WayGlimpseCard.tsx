/**
 * Individual Dao Way offer card for `WayGlimpseModal.tsx` (`V20` M-WG-01..02).
 * Enlarged `64x64` Way crest socket, category/slot-source pills, italic lore/summary
 * inset, dark lacquer requirement pill, and capstone preview without competing red CTAs.
 * Strictly zero raw `#hex` literals and zero `three` imports.
 */

import type { CSSProperties } from "react";
import type { DaoWayGraphView, DaoWayOfferDto } from "@ttd/bridge-types";
import { trUiText } from "../../../l10n/ui_text.js";
import type { L10nStore } from "../../../l10n/index.js";
import { InlineSymbol } from "../../components/InlineSymbol.js";
import type { UiLang } from "../../components/index.js";
import type { WayCatalogEntry } from "./dao_data_client.js";

export interface WayGlimpseCardProps {
  readonly offer: DaoWayOfferDto;
  readonly catalogMeta: WayCatalogEntry | undefined;
  readonly activeWay: DaoWayGraphView | null;
  readonly isSelected: boolean;
  readonly busy: boolean;
  readonly locale: UiLang;
  readonly l10n: L10nStore;
  readonly onSelect: () => void;
  readonly onInspect: () => void;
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

/** Song-Ming Way Glimpse card with `64x64` Way crest socket and capstone preview. */
export function WayGlimpseCard({
  offer,
  catalogMeta,
  activeWay,
  isSelected,
  busy,
  locale,
  l10n,
  onSelect,
  onInspect,
}: WayGlimpseCardProps) {
  const isLoadedWay = activeWay?.way_id === offer.way_id;
  const keystones =
    isLoadedWay && activeWay !== null
      ? activeWay.nodes
          .filter((n) => {
            const k = n.kind.trim().toLowerCase();
            return k === "k" || k.includes("keystone") || k.includes("cap");
          })
          .slice(0, 2)
      : [];

  return (
    <article
      data-testid={`glimpse-offer-card-${offer.slot_index}`}
      onClick={onSelect}
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 9,
        padding: 11,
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
          padding: "8px 9px",
          borderRadius: 2,
          border: "1px solid var(--ttd-brass-line)",
          backgroundColor: "var(--ttd-lacquer-header)",
        }}
      >
        <span className="ttd-kit-crest-socket" style={{ width: 64, height: 64, flexShrink: 0 }}>
          <img
            src={resolveWayCategoryEmblem(offer.category)}
            alt=""
            aria-hidden="true"
            width={40}
            height={40}
            style={{ objectFit: "contain" }}
          />
        </span>
        <div style={{ minWidth: 0, flex: 1, display: "flex", flexDirection: "column", gap: 3 }}>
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
            {catalogMeta?.title ?? offer.category}
          </div>
        </div>
      </div>

      {/* Category & slot-source affinity pills */}
      <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
        <span style={TAG_PILL_STYLE}>{offer.category}</span>
        <span style={TAG_PILL_STYLE}>
          {trUiText(locale, `Slot #${offer.slot_index + 1}`, `Ô #${offer.slot_index + 1}`, `槽位 #${offer.slot_index + 1}`, l10n)}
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

      {/* Italic quote & summary inset */}
      <div
        style={{
          padding: "7px 9px",
          borderRadius: 2,
          border: "1px solid var(--ttd-parchment-border)",
          backgroundColor: "var(--ttd-parchment-recess)",
          fontSize: "var(--ttd-text-compact)",
          lineHeight: 1.48,
          color: "var(--ttd-ink-dark)",
          fontStyle: "italic",
        }}
      >
        {offer.summary || catalogMeta?.summary || trUiText(locale, "An ancient road inscribed on the Dao Tablet.", "Một cổ đạo khắc ghi trên Đạo Bia.", "铭刻于道碑上的古老大道。", l10n)}
      </div>

      {/* Dark requirement & graph telemetry pill */}
      <div style={REQ_PILL_STYLE}>
        <img src={WAY_SEAL_ICON} alt="" width={14} height={14} style={{ objectFit: "contain" }} />
        <span>
          {catalogMeta !== undefined
            ? trUiText(
                locale,
                `${catalogMeta.nodeCount} nodes · ${catalogMeta.edgeCount} links · Cost: 1 Glimpse`,
                `${catalogMeta.nodeCount} nút · ${catalogMeta.edgeCount} liên kết · Tốn: 1 Đốn Ngộ`,
                `${catalogMeta.nodeCount} 节点 · ${catalogMeta.edgeCount} 连线 · 消耗：1 次顿悟`,
                l10n,
              )
            : trUiText(locale, "Way Branch · Cost: 1 Glimpse", "Nhánh Đại Đạo · Tốn: 1 Đốn Ngộ", "大道分支 · 消耗：1 次顿悟", l10n)}
        </span>
      </div>

      {keystones.length > 0 && (
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
          <div style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, textTransform: "uppercase", color: "var(--ttd-ink-muted)" }}>
            {trUiText(locale, "Capstone / Branch Preview", "Xem Trước Đỉnh Cao / Nhánh", "顶点 / 分支预览", l10n)}
          </div>
          {keystones.map((ks) => (
            <div
              key={ks.id}
              style={{
                padding: "4px 7px",
                borderRadius: 2,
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
          className="ttd-wood-btn"
          style={{ width: "100%", padding: "4px 10px", fontSize: "var(--ttd-text-xs)" }}
          disabled={busy}
          data-testid={`btn-modal-inspect-${offer.way_id}`}
          onClick={(ev) => {
            ev.stopPropagation();
            onInspect();
          }}
        >
          {trUiText(locale, "Inspect Graph", "Xem Tinh Đồ", "查看星图", l10n)}
        </button>
      </div>
    </article>
  );
}
