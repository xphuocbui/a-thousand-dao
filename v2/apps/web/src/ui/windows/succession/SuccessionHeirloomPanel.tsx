/**
 * Heirloom priority picker with the estate settlement preview (`T-022`): the purse split, which items
 * are safe, which fill the spare slots, which are lost, and which can never pass on.
 */

import {
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatLt,
  formatRealm,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import type { ExtendedItemCardDto } from "./SuccessionHeirGrid.js";
import { resolveHeirloomIcon } from "./succession_helpers.js";
import {
  HEIRLOOM_CAP,
  MISC_ITEM_CAP,
  planHeirlooms,
  previewEstatePurse,
  type HeirloomBlock,
  type HeirloomFate,
} from "./succession_estate.js";
import type { ExtendedHeirCandidate } from "./succession_logic.js";
import type { BlockedHeirloom } from "./use_succession_inventory.js";

export interface SuccessionHeirloomPanelProps {
  readonly items: readonly ExtendedItemCardDto[];
  readonly blockedItems: readonly BlockedHeirloom[];
  readonly totalItems: number;
  readonly lockFlagsVerified: boolean;
  readonly priorityItemIds: readonly string[];
  /** Heir who settles this estate; `null` when a rebirth (or nobody) follows and nothing passes on. */
  readonly heir: ExtendedHeirCandidate | null;
  readonly rebirthSelected: boolean;
  /** Stones in the predecessor's purse, or `null` while unknown. */
  readonly grossPurse: number | null;
  /** Re-attunement fee the heir will be charged, or `0`. */
  readonly reattuneFee: number;
  readonly disabled: boolean;
  readonly lang: UiLang;
  readonly onTogglePriorityItem: (itemId: string) => void;
  readonly onClearPriorityItems: () => void;
}

const BLOCK_LABELS: Readonly<Record<HeirloomBlock, readonly [string, string, string]>> = {
  bound: ["Bound", "Đã khóa chủ", "已绑定"],
  consigned: ["Consigned at auction", "Đang ký gửi", "寄售中"],
  lost: ["Missing", "Đã thất lạc", "已遗失"],
  breakthrough: ["Breakthrough aid", "Vật phẩm đột phá", "突破之物"],
  planted: ["Planted in the garden", "Đang trồng trong dược viên", "栽于药圃"],
  tier: ["Technique above the heir's realm", "Công pháp vượt cảnh giới người kế vị", "功法高于继承人境界"],
};

const FATE_LABELS: Readonly<Record<HeirloomFate, readonly [string, string, string]>> = {
  pinned: ["Protected", "Được bảo vệ", "已保"],
  heirloom: ["Heirloom", "Di vật", "遗物"],
  misc: ["Spare slot", "Ô phụ", "杂项"],
  lost: ["Lost", "Thất lạc", "失落"],
};

const FATE_ORDER: Readonly<Record<HeirloomFate, number>> = { pinned: 0, heirloom: 0, misc: 1, lost: 2 };

/** Priority heirloom picker plus the purse and slot preview for the selected heir. */
export function SuccessionHeirloomPanel({
  items,
  blockedItems,
  totalItems,
  lockFlagsVerified,
  priorityItemIds,
  heir,
  rebirthSelected,
  grossPurse,
  reattuneFee,
  disabled,
  lang,
  onTogglePriorityItem,
  onClearPriorityItems,
}: SuccessionHeirloomPanelProps) {
  const passes = heir !== null;
  const plan = planHeirlooms(items, priorityItemIds);
  // Order by the unpinned forecast so rows stay put while the player pins them.
  const forecast = planHeirlooms(items, []).fates;
  const rows = [...items].sort(
    (a, b) => FATE_ORDER[forecast.get(a.id) ?? "lost"] - FATE_ORDER[forecast.get(b.id) ?? "lost"],
  );
  const pinsFull = priorityItemIds.length >= HEIRLOOM_CAP;

  return (
    <section
      className="ttd-v1-inset"
      style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }}
      data-testid="succession-priority-heirlooms"
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
          {uiText(lang, "HEIRLOOMS & PURSE", "DI VẬT & LINH THẠCH", "遗物与灵石")}
        </strong>
        <div style={{ display: "inline-flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
          <span style={PILL_BADGE_STYLE} data-testid="succession-priority-pin-count">
            {uiText(lang, `Priority Pins: ${priorityItemIds.length}/${HEIRLOOM_CAP}`, `Ưu tiên: ${priorityItemIds.length}/${HEIRLOOM_CAP}`, `优先遗物：${priorityItemIds.length}/${HEIRLOOM_CAP}`)}
          </span>
          {priorityItemIds.length > 0 && (
            <button
              type="button"
              className="ttd-wood-btn"
              style={{ fontSize: "var(--ttd-text-xs)", padding: "1px 6px" }}
              disabled={disabled}
              data-testid="btn-clear-priority-heirlooms"
              onClick={onClearPriorityItems}
            >
              {uiText(lang, "Clear Pins", "Bỏ ghim", "清空")}
            </button>
          )}
          <span style={SUBTLE_LABEL_STYLE} data-testid="succession-heirlooms-count">
            {totalItems > items.length
              ? uiText(lang, `${items.length} eligible / ${totalItems} total`, `${items.length} hợp lệ / ${totalItems} tổng`, `${items.length} 可传 / 共 ${totalItems}`)
              : items.length}
          </span>
        </div>
      </div>
      <hr style={FILIGREE_RULE_STYLE} />

      {heir !== null ? (
        <EstatePurseSummary heir={heir} grossPurse={grossPurse} reattuneFee={reattuneFee} lang={lang} />
      ) : (
        <div style={NOTICE_STYLE} data-testid="succession-estate-forfeit">
          {rebirthSelected
            ? uiText(
                lang,
                "A rebirth inherits no stones, heirlooms or Cave Abode. Select an heir to pass them on.",
                "Luân hồi không thừa kế linh thạch, di vật hay Động Phủ. Hãy chọn người kế vị để truyền lại.",
                "转世不继承灵石、遗物与洞府。如需传承，请选择继承人。",
              )
            : uiText(
                lang,
                "Without an heir, nothing here passes on.",
                "Không có người kế vị thì không gì ở đây được truyền lại.",
                "若无继承人，此处诸物皆无从传承。",
              )}
        </div>
      )}

      {!lockFlagsVerified && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }} data-testid="succession-heirlooms-lock-note">
          {uiText(
            lang,
            "Preview only: consigned and lost items are checked again when the mantle passes.",
            "Chỉ xem trước: vật ký gửi và thất lạc sẽ được kiểm tra lại khi truyền vị.",
            "仅供参考：寄售与遗失之物将于传位时再次核验。",
          )}
        </div>
      )}

      {items.length === 0 ? (
        <div style={NOTICE_STYLE} data-testid="succession-heirlooms-empty">
          {uiText(
            lang,
            "No items can pass on as heirlooms.",
            "Không có vật phẩm nào có thể truyền lại.",
            "没有可作为遗物传承的物品。",
          )}
        </div>
      ) : (
        <>
          {passes && (
            <div
              style={{ display: "flex", gap: 6, flexWrap: "wrap", alignItems: "center", fontSize: "var(--ttd-text-xs)" }}
              data-testid="succession-heirloom-plan"
            >
              <span style={PILL_BADGE_STYLE} data-testid="succession-plan-heirlooms">
                {uiText(lang, `Heirlooms ${plan.heirloomCount}/${HEIRLOOM_CAP}`, `Di vật ${plan.heirloomCount}/${HEIRLOOM_CAP}`, `遗物 ${plan.heirloomCount}/${HEIRLOOM_CAP}`)}
              </span>
              <span style={PILL_BADGE_STYLE} data-testid="succession-plan-misc">
                {uiText(lang, `Spare slots ${plan.miscCount}/${MISC_ITEM_CAP}`, `Ô phụ ${plan.miscCount}/${MISC_ITEM_CAP}`, `杂项 ${plan.miscCount}/${MISC_ITEM_CAP}`)}
              </span>
              <span
                style={{ ...PILL_BADGE_STYLE, color: plan.lostCount > 0 ? "var(--ttd-delta-neg)" : "var(--ttd-ink-dark)" }}
                data-testid="succession-plan-lost"
              >
                {uiText(lang, `Lost ${plan.lostCount}`, `Thất lạc ${plan.lostCount}`, `失落 ${plan.lostCount}`)}
              </span>
              <span style={{ color: "var(--ttd-ink-muted)", flex: "1 1 220px" }}>
                {uiText(
                  lang,
                  "Pinned items always reach the heir. The other places are a forecast.",
                  "Vật đã ghim luôn đến tay người kế vị. Các ô còn lại chỉ là dự đoán.",
                  "已优先之物必传继承人，其余名额仅为预估。",
                )}
              </span>
            </div>
          )}
          <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(230px, 1fr))", gap: 6, maxHeight: 260, overflowY: "auto" }}>
            {rows.map((item) => (
              <HeirloomRow
                key={item.id}
                item={item}
                fate={passes ? (plan.fates.get(item.id) ?? "lost") : "lost"}
                pinned={priorityItemIds.includes(item.id)}
                pinDisabled={disabled || !passes || (pinsFull && !priorityItemIds.includes(item.id))}
                lang={lang}
                onToggle={() => onTogglePriorityItem(item.id)}
              />
            ))}
          </div>
        </>
      )}

      {blockedItems.length > 0 && <BlockedItems blockedItems={blockedItems} lang={lang} />}
    </section>
  );
}

function EstatePurseSummary({
  heir,
  grossPurse,
  reattuneFee,
  lang,
}: {
  readonly heir: ExtendedHeirCandidate;
  readonly grossPurse: number | null;
  readonly reattuneFee: number;
  readonly lang: UiLang;
}) {
  const split = grossPurse !== null ? previewEstatePurse(grossPurse, heir.estate_lt) : null;
  const rows: (readonly [string, string, string])[] = [];
  if (split !== null) {
    rows.push(["gross", uiText(lang, "Purse", "Túi linh thạch", "灵石"), formatLt(split.gross)]);
    rows.push(["tax", uiText(lang, "Estate tax (50%)", "Thuế di sản (50%)", "遗产税（50%）"), `−${formatLt(split.tax)}`]);
    if (split.overCap > 0) {
      const realm = formatRealm(heir.realm_index, lang);
      rows.push(["overcap", uiText(lang, `Over ${realm} limit`, `Vượt hạn mức ${realm}`, `超出${realm}上限`), `−${formatLt(split.overCap)}`]);
    }
  }
  rows.push(["heir", uiText(lang, `${heir.name} receives`, `${heir.name} nhận`, `${heir.name} 所得`), formatLt(heir.estate_lt)]);
  if (reattuneFee > 0) {
    rows.push(["fee", uiText(lang, "Re-attunement, paid by heir", "Tái điều hòa, người kế vị trả", "重调费（继承人支付）"), `−${formatLt(reattuneFee)}`]);
  }
  return (
    <dl
      data-testid="succession-estate-purse"
      style={{ margin: 0, display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(128px, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }}
    >
      {rows.map(([key, label, value]) => (
        <div
          key={key}
          style={{
            padding: "4px 8px",
            borderRadius: 2,
            border: `1px solid ${key === "heir" ? "var(--ttd-ink-gilt)" : "var(--ttd-parchment-border)"}`,
            backgroundColor: key === "heir" ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-base)",
          }}
        >
          <dt style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{label}</dt>
          <dd data-testid={`succession-purse-${key}`} style={{ margin: 0, fontWeight: 700, color: "var(--ttd-ink-dark)" }}>{value}</dd>
        </div>
      ))}
    </dl>
  );
}

function HeirloomRow({
  item,
  fate,
  pinned,
  pinDisabled,
  lang,
  onToggle,
}: {
  readonly item: ExtendedItemCardDto;
  readonly fate: HeirloomFate;
  readonly pinned: boolean;
  readonly pinDisabled: boolean;
  readonly lang: UiLang;
  readonly onToggle: () => void;
}) {
  const itemTip = createTooltipTriggerProps<HTMLDivElement>({
    entityKey: `item:${item.template_id ?? item.id}`,
    inlineFallback: buildInlineTooltip(
      `item:${item.template_id ?? item.id}`,
      item.name,
      `${humanizeSlug(item.kind)} · G${item.grade} · ${formatLt(item.value_lt)}`,
    ),
  });
  return (
    <div
      tabIndex={0}
      data-testid={`heirloom-item-${item.id}`}
      data-fate={fate}
      {...itemTip}
      style={{
        display: "flex",
        alignItems: "center",
        gap: 8,
        padding: "6px 8px",
        borderRadius: 2,
        border: `1px solid ${pinned ? "var(--ttd-ink-gilt)" : "var(--ttd-parchment-border)"}`,
        backgroundColor: pinned ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-base)",
        fontSize: "var(--ttd-text-compact)",
      }}
    >
      <img
        src={resolveHeirloomIcon(item.template_id ?? item.id, item.kind)}
        alt=""
        width={28}
        height={28}
        decoding="sync"
        style={{ flexShrink: 0, objectFit: "contain", borderRadius: 2, backgroundColor: "var(--ttd-lacquer-header)", padding: 2 }}
      />
      <div style={{ flex: 1, minWidth: 0 }}>
        <strong style={{ display: "block", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{item.name}</strong>
        <span style={{ display: "block", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          <strong style={{ color: fate === "lost" ? "var(--ttd-delta-neg)" : fate === "misc" ? "var(--ttd-ink-dark)" : "var(--ttd-jade)" }}>
            {uiText(lang, ...FATE_LABELS[fate])}
          </strong>
          {` · ${formatLt(item.value_lt)} · G${item.grade}`}
          {item.is_phu_bao ? ` · ${uiText(lang, "Phù Bảo", "Phù Bảo", "符宝")}` : ""}
        </span>
      </div>
      <button
        type="button"
        disabled={pinDisabled}
        aria-pressed={pinned}
        data-testid={`btn-pin-heirloom-${item.id}`}
        className={`ttd-v1-tab ${pinned ? "ttd-v1-tab-active" : ""}`}
        style={{ minHeight: 24, padding: "1px 7px", fontSize: "var(--ttd-text-xs)", flexShrink: 0 }}
        onClick={onToggle}
      >
        {pinned ? uiText(lang, "Pinned", "Đã ghim", "已优先") : uiText(lang, "Pin", "Ghim", "优先")}
      </button>
    </div>
  );
}

function BlockedItems({ blockedItems, lang }: { readonly blockedItems: readonly BlockedHeirloom[]; readonly lang: UiLang }) {
  return (
    <details data-testid="succession-blocked-heirlooms" style={{ fontSize: "var(--ttd-text-xs)" }}>
      <summary style={{ cursor: "pointer", color: "var(--ttd-ink-dark)", fontWeight: 600 }}>
        {uiText(lang, `Cannot pass on (${blockedItems.length})`, `Không thể truyền lại (${blockedItems.length})`, `无法传承（${blockedItems.length}）`)}
      </summary>
      <ul style={{ margin: "4px 0 0", padding: 0, listStyle: "none", display: "flex", flexDirection: "column", gap: 2, maxHeight: 120, overflowY: "auto" }}>
        {blockedItems.map(({ item, block }) => (
          <li key={item.id} data-testid={`heirloom-blocked-${item.id}`} style={{ display: "flex", justifyContent: "space-between", gap: 8 }}>
            <span style={{ color: "var(--ttd-ink-dark)" }}>{item.name}</span>
            <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, ...BLOCK_LABELS[block])}</span>
          </li>
        ))}
      </ul>
    </details>
  );
}
