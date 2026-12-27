/**
 * Single parchment `NpcHeaderRow`, `LiquidityRow`, dark-styled peer switcher,
 * and R-3 dark mahogany 2-tab strip (`Tier-1 Spare Goods` | `Tier-2 Barter Tray`)
 * for the Barter window (`V12` `BRT-02`, `BRT-03`, `BRT-05`, `BRT-08`).
 *
 * Eliminates the duplicate dark-wood `.ttd-kit-header-ribbon` inside the parchment
 * body and eliminates native white OS `<select>` chrome.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import type { BarterDetailView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import {
  EntityLink,
  SpiritStoneAmount,
  formatLt,
  formatNum,
  formatRealm,
  navigateToWindow,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  classifyBarterAttitude,
  formatBarterAccessBadge,
  resolveBarterRealmCrestUrl,
  type BarterTabId,
  type BarterTier1Status,
  type PeerSummaryLike,
} from "./barter_helpers.js";
import { buildOptionPartnerIds } from "./barter_partner_panel.js";

export interface BarterHeaderBarProps {
  readonly data: BarterDetailView;
  readonly peerMeta: ReadonlyMap<string, PeerSummaryLike>;
  readonly activePartnerId: string;
  readonly activePartnerLabel: string;
  readonly activeRealmIndex: number;
  readonly partnerPortrait: string;
  readonly isHostActivePartner: boolean;
  readonly activeTab: BarterTabId;
  readonly tier1Status?: BarterTier1Status;
  readonly carryWeight: number;
  readonly cargoCap: number;
  readonly stoneFormat: "plain" | "graded";
  readonly lang: UiLang;
  readonly onSelectPartner: (partnerId: string) => void;
  readonly onSwitchToHostPartner: () => void;
  readonly onSelectTab: (tab: BarterTabId) => void;
  readonly onToggleStoneFormat: () => void;
}

/** v1 parchment NPC header + liquidity bar + R-3 dark 2-tab strip (`barter_window.gd:639-965`). */
export function BarterHeaderBar({
  data,
  peerMeta,
  activePartnerId,
  activePartnerLabel,
  activeRealmIndex,
  partnerPortrait,
  isHostActivePartner,
  activeTab,
  tier1Status = "unknown",
  carryWeight,
  cargoCap,
  stoneFormat,
  lang,
  onSelectPartner,
  onSwitchToHostPartner,
  onSelectTab,
  onToggleStoneFormat,
}: BarterHeaderBarProps) {
  const att = data.partner_attitude;
  const attInfo = classifyBarterAttitude(att);
  const realmCrestUrl = resolveBarterRealmCrestUrl(activeRealmIndex);
  const realmLabel = formatRealm(activeRealmIndex, lang);
  const npcCashMax = Math.max(0, Math.floor(data.partner_cash_max ?? 0));
  const optionPartnerIds = buildOptionPartnerIds(data);
  const selectValue = optionPartnerIds.includes(activePartnerId)
    ? activePartnerId
    : (data.partner_id ?? optionPartnerIds[0] ?? "");

  const fmtStones = (val: number): string =>
    stoneFormat === "graded" ? formatLt(val, lang, "graded") : formatNum(Math.round(val), 0, lang);
  const realmTip = createTooltipTriggerProps<HTMLImageElement>({
    entityKey: `realm:${activeRealmIndex}`,
    placement: "bottom-left",
    inlineFallback: buildInlineTooltip(`realm:${activeRealmIndex}`, realmLabel, uiText(lang, "Counterparty cultivation realm", "Cảnh giới đối phương", "对方修为境界")),
  });
  const fmtToggleTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: "ui:barter:stone_format",
    placement: "bottom-left",
    inlineFallback: buildInlineTooltip(
      "ui:barter:stone_format",
      uiText(lang, "Spirit Stone Display Format", "Định dạng hiển thị linh thạch", "灵石显示格式"),
      uiText(
        lang,
        "Switch between grouped plain numbers (1,000) and graded denomination format (High / Mid / Low).",
        "Chuyển giữa số nguyên nhóm (1,000) và định dạng phân phẩm (Thượng / Trung / Hạ).",
        "在千分位数字（1,000）与品阶换算显示间切换。",
      ),
    ),
  });
  const isSinglePartner = optionPartnerIds.length <= 1 && isHostActivePartner;

  const willWontText = formatBarterAccessBadge(att, tier1Status, lang);

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
      {/* Single warm parchment NpcHeaderRow (zero double dark-wood ribbon!) */}
      <div
        data-testid="barter-npc-header"
        style={{
          display: "flex",
          alignItems: "center",
          gap: 10,
          flexWrap: "wrap",
          padding: "6px 10px",
          borderRadius: 2,
          border: "1px solid var(--ttd-parchment-border)",
          backgroundColor: "var(--ttd-parchment-card)",
        }}
      >
        <span
          style={{
            width: 50,
            height: 50,
            borderRadius: "50%",
            border: "2px solid var(--ttd-brass-bright)",
            backgroundColor: "var(--ttd-lacquer-deep)",
            overflow: "hidden",
            flexShrink: 0,
            display: "inline-flex",
            alignItems: "center",
            justifyContent: "center",
          }}
        >
          <img
            src={partnerPortrait}
            alt={activePartnerLabel}
            width={46}
            height={46}
            style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center" }}
          />
        </span>

        <div style={{ flex: 1, minWidth: 160, display: "flex", flexDirection: "column", gap: 3 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
            <h2
              data-testid="barter-partner-name"
              style={{
                margin: 0,
                fontFamily: "var(--ttd-font-heading)",
                fontSize: "var(--ttd-text-large)",
                fontWeight: 700,
                color: attInfo.nameColorVar,
                lineHeight: 1.15,
              }}
            >
              {activePartnerId.length > 0 ? (
                <EntityLink
                  entityKey={activePartnerId}
                  label={activePartnerLabel}
                  targetKind="character"
                  style={{ color: attInfo.nameColorVar, fontWeight: 700 }}
                />
              ) : (
                activePartnerLabel
              )}
            </h2>
            <img {...realmTip} src={realmCrestUrl} alt={realmLabel} width={24} height={24} decoding="sync" style={{ objectFit: "contain" }} />
            <span
              data-testid="barter-attitude-pill"
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 4,
                padding: "2px 8px",
                borderRadius: 2,
                border: "1px solid var(--ttd-brass-dim)",
                backgroundColor: "var(--ttd-parchment-well)",
                fontSize: "var(--ttd-text-small)",
                fontWeight: 700,
                color: attInfo.nameColorVar,
              }}
            >
              <img src={attInfo.iconUrl} alt="" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, attInfo.en, attInfo.vi, attInfo.zh)} ({att})
            </span>
          </div>

          <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
            <span
              data-testid="barter-will-wont-badge"
              style={{
                display: "inline-flex",
                alignItems: "center",
                padding: "2px 8px",
                borderRadius: 2,
                border: "1px solid var(--ttd-brass-dim)",
                backgroundColor: "var(--ttd-lacquer-bg)",
                color: "var(--ttd-gold-text)",
                fontSize: "var(--ttd-text-xs)",
                fontWeight: 600,
              }}
            >
              {willWontText}
            </span>
          </div>
        </div>

        {/* Static plate when single counterparty, dark-wood dropdown when multiple (`W21-10-10`) */}
        <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
          {isSinglePartner ? (
            <span
              data-testid="barter-partner-static-plate"
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 5,
                minHeight: 32,
                padding: "4px 10px",
                borderRadius: 2,
                border: "1px solid var(--ttd-brass-dim)",
                backgroundColor: "var(--ttd-parchment-well)",
                color: "var(--ttd-ink-dark)",
                fontSize: "var(--ttd-text-small)",
                fontWeight: 600,
              }}
            >
              {activePartnerLabel}
            </span>
          ) : optionPartnerIds.length > 0 ? (
            <select
              value={selectValue}
              aria-label={uiText(lang, "Counterparty", "Đối phương", "交易对象")}
              data-testid="barter-partner-select"
              onChange={(ev) => {
                onSelectPartner(ev.target.value);
                playUiCue("tab_switch");
              }}
              style={{
                minWidth: 168,
                height: 32,
                padding: "4px 10px",
                borderRadius: 2,
                border: "1px solid var(--ttd-brass-dim)",
                backgroundColor: "var(--ttd-lacquer-bg)",
                color: "var(--ttd-gold-text)",
                fontFamily: "var(--ttd-font-body)",
                fontSize: "var(--ttd-text-small)",
                fontWeight: 600,
                cursor: "pointer",
              }}
            >
              {optionPartnerIds.map((pid) => (
                <option key={pid} value={pid}>
                  {peerMeta.get(pid)?.name ?? (pid === data.partner_id ? data.partner_name : pid)}
                </option>
              ))}
            </select>
          ) : null}
          {!isHostActivePartner && data.partner_id !== null && (
            <button
              type="button"
              className="ttd-wood-btn"
              data-testid="btn-barter-switch-host-partner"
              onClick={onSwitchToHostPartner}
            >
              {uiText(lang, `Switch to ${data.partner_name}`, `Chuyển sang ${data.partner_name}`, `切换至 ${data.partner_name}`)}
            </button>
          )}
        </div>
      </div>

      {/* LiquidityRow matching v1 barter_window.gd:778-870 */}
      <div
        data-testid="barter-liquidity-row"
        style={{
          display: "flex",
          alignItems: "center",
          gap: 10,
          flexWrap: "wrap",
          padding: "4px 8px",
          borderRadius: 2,
          border: "1px solid var(--ttd-parchment-border)",
          backgroundColor: "var(--ttd-parchment-base)",
          fontSize: "var(--ttd-text-small)",
          fontVariantNumeric: "tabular-nums",
        }}
      >
        {npcCashMax <= 0 ? (
          <span style={{ color: "var(--ttd-delta-warn)", fontWeight: 600 }}>
            {uiText(
              lang,
              "NPC has 0 disposable Spirit Stones — item-for-item barter only",
              "Đối phương không có linh thạch nhàn rỗi — chỉ đổi vật lấy vật",
              "对方无可用灵石——仅限以物易物",
            )}
          </span>
        ) : (
          <span style={{ display: "inline-flex", alignItems: "center", gap: 4, color: "var(--ttd-ink-dark)" }}>
            <span style={{ color: "var(--ttd-ink-gilt)" }}>{uiText(lang, "NPC Purse:", "Túi NPC:", "对方灵石：")}</span>
            <SpiritStoneAmount amount={fmtStones(npcCashMax)} size={14} style={{ fontWeight: 700 }} />
          </span>
        )}

        <div style={{ marginLeft: "auto", display: "flex", alignItems: "center", gap: 10, flexWrap: "wrap" }}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
            <span style={{ color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>{uiText(lang, "Your Purse:", "Túi bạn:", "你的灵石：")}</span>
            <SpiritStoneAmount amount={fmtStones(data.player_balance)} size={14} style={{ fontWeight: 700 }} />
          </span>
          <button
            type="button"
            onClick={() => navigateToWindow("inventory")}
            style={{
              display: "inline-flex",
              alignItems: "center",
              gap: 4,
              background: "none",
              border: "none",
              padding: 0,
              color: "var(--ttd-ink-gilt)",
              fontFamily: "var(--ttd-font-body)",
              fontSize: "var(--ttd-text-small)",
              fontWeight: 600,
              textDecoration: "underline",
              cursor: "pointer",
            }}
          >
            <img src="/assets/icons/ui/win_inventory.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
            {uiText(lang, "Cargo:", "Hành lý:", "负重：")} {carryWeight}/{cargoCap} wt ›
          </button>
          <button
            type="button"
            className="ttd-wood-btn"
            {...fmtToggleTip}
            data-testid="btn-barter-stone-format"
            style={{ minHeight: 28, fontSize: "var(--ttd-text-small)" }}
            onClick={onToggleStoneFormat}
          >
            <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
            {stoneFormat === "plain"
              ? uiText(lang, "Fmt: 1,000", "Kiểu: 1,000", "格式: 1,000")
              : uiText(lang, "Fmt: Graded", "Kiểu: Phẩm cấp", "格式: 品阶")}
          </button>
        </div>
      </div>

      {/* R-3 Dark-Rosewood 2-Tab Strip with brightened brass icon sockets (`W21-10-10`) */}
      <div role="tablist" aria-label={uiText(lang, "Barter tabs", "Mục trao đổi", "易物分页")} className="ttd-tab-bar" style={{ gap: 6 }}>
        <button
          type="button"
          role="tab"
          aria-selected={activeTab === "tier1"}
          data-testid="barter-tab-tier1"
          className={activeTab === "tier1" ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"}
          style={{ flex: 1, minHeight: 34, fontSize: "var(--ttd-text-small)" }}
          onClick={() => {
            playUiCue("tab_switch");
            onSelectTab("tier1");
          }}
        >
          <span
            aria-hidden="true"
            style={{
              width: 22,
              height: 22,
              borderRadius: 2,
              backgroundColor: "var(--ttd-parchment-well)",
              border: "1px solid var(--ttd-brass-dim)",
              display: "inline-flex",
              alignItems: "center",
              justifyContent: "center",
              flexShrink: 0,
            }}
          >
            <img src="/assets/icons/trade_goods/class_herb1.png" alt="" width={16} height={16} decoding="sync" style={{ objectFit: "contain" }} />
          </span>
          {uiText(lang, "Tier-1 Spare Goods", "Bậc 1 · Hàng Dư", "一阶 · 散货交易")}
        </button>
        <button
          type="button"
          role="tab"
          aria-selected={activeTab === "tier2"}
          data-testid="barter-tab-tier2"
          className={activeTab === "tier2" ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"}
          style={{ flex: 1, minHeight: 34, fontSize: "var(--ttd-text-small)" }}
          onClick={() => {
            playUiCue("tab_switch");
            onSelectTab("tier2");
          }}
        >
          <span
            aria-hidden="true"
            style={{
              width: 22,
              height: 22,
              borderRadius: 2,
              backgroundColor: "var(--ttd-parchment-well)",
              border: "1px solid var(--ttd-brass-dim)",
              display: "inline-flex",
              alignItems: "center",
              justifyContent: "center",
              flexShrink: 0,
            }}
          >
            <img src="/assets/icons/ui/medallion_trade_flow.png" alt="" width={16} height={16} decoding="sync" style={{ objectFit: "contain" }} />
          </span>
          {uiText(
            lang,
            `Tier-2 Barter Tray (${data.player_items.length} / ${data.partner_items.length})`,
            `Bậc 2 · Dĩ Vật Dịch Vật (${data.player_items.length} / ${data.partner_items.length})`,
            `二阶 · 以物易物 (${data.player_items.length} / ${data.partner_items.length})`,
          )}
        </button>
      </div>
    </div>
  );
}
