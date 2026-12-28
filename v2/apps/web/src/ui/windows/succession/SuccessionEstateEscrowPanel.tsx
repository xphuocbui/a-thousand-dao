/**
 * Heir Estate Legacy, Cave Abode Escrow, Priority Heirloom Selection, Protected Planted Herbs,
 * and Extra-Perk Karma Purchase panels (`src/ui/windows/succession_screen.gd:1656-2101`).
 */

import type { AbodeDetailView } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatLt,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import type { ExtendedItemCardDto } from "./SuccessionHeirGrid.js";
import { resolveHeirloomIcon } from "./succession_helpers.js";
import {
  DEFAULT_HEIRLOOM_CAP,
  EXTRA_PERK_KARMA_COST,
  MAX_EXTRA_PERKS,
  type ExtendedSuccessionView,
} from "./succession_logic.js";

export interface SuccessionEstateEscrowPanelProps {
  readonly data: ExtendedSuccessionView;
  readonly abodeData: AbodeDetailView | null;
  readonly items: readonly ExtendedItemCardDto[];
  readonly totalItems: number;
  readonly lockFlagsVerified: boolean;
  readonly inheritAbode: boolean;
  readonly reattuneAbode: boolean;
  readonly priorityItemIds: readonly string[];
  readonly extraPerks: number;
  readonly karmaRemainingBeforePerks: number;
  readonly birthMode: "thien_dinh" | "tu_dinh";
  readonly disabled: boolean;
  readonly lang: UiLang;
  readonly onToggleInheritAbode: (next: boolean) => void;
  readonly onToggleReattuneAbode: (next: boolean) => void;
  readonly onTogglePriorityItem: (itemId: string) => void;
  readonly onClearPriorityItems: () => void;
  readonly onChangeExtraPerks: (next: number) => void;
}

/** Cave Abode Escrow + Full Priority Heirloom Picker + Protected Planted Herbs + Extra Perks. */
export function SuccessionEstateEscrowPanel({
  data,
  abodeData,
  items,
  totalItems,
  lockFlagsVerified,
  inheritAbode,
  reattuneAbode,
  priorityItemIds,
  extraPerks,
  karmaRemainingBeforePerks,
  birthMode,
  disabled,
  lang,
  onToggleInheritAbode,
  onToggleReattuneAbode,
  onTogglePriorityItem,
  onClearPriorityItems,
  onChangeExtraPerks,
}: SuccessionEstateEscrowPanelProps) {
  const esc = data.abode_escrow;
  const flatPlaceName = typeof data.abode_place_name === "string" && data.abode_place_name.trim().length > 0
    ? data.abode_place_name.trim()
    : null;
  const flatGrade = typeof data.abode_grade === "number" && Number.isFinite(data.abode_grade) && data.abode_grade > 0
    ? Math.trunc(data.abode_grade)
    : null;
  const flatReattuneFee = typeof data.abode_reattune_fee_lt === "number" && Number.isFinite(data.abode_reattune_fee_lt)
    ? data.abode_reattune_fee_lt
    : null;
  const hasAbode = Boolean(flatPlaceName || esc?.place_name || esc?.place_id) || Boolean(abodeData?.has_abode);
  const abodeName = flatPlaceName || esc?.place_name || abodeData?.place_name || uiText(lang, "Cave Abode", "Động Phủ", "洞府");
  const prevGrade = Math.max(1, flatGrade ?? esc?.grade ?? abodeData?.abode_grade ?? 1);
  const stepDownGrade = Math.max(1, prevGrade - 1);
  const reattuneFee = flatReattuneFee ?? esc?.reattune_fee_lt ?? Math.round(prevGrade * 120);
  const reattuneAfford =
    esc?.reattune_affordable ?? ((abodeData?.player_balance ?? data.estate_lt) >= reattuneFee);
  const plantedHerbs = (abodeData?.plots ?? []).filter((p) => p.herb_id !== null && p.herb_id.length > 0);
  const pinnedSet = new Set(priorityItemIds);
  const cap = DEFAULT_HEIRLOOM_CAP;

  const escrowTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: "ui:succession:abode-escrow",
    inlineFallback: buildInlineTooltip(
      "ui:succession:abode-escrow",
      uiText(lang, "Cave Abode Escrow", "Bảo Lưu Động Phủ", "洞府托管继承"),
      uiText(
        lang,
        `Pass ${abodeName} (G${prevGrade}) to your heir: free step-down to G${stepDownGrade}, or pay a 1-season re-attunement fee (${formatLt(reattuneFee)}) to keep G${prevGrade}.`,
        `Truyền ${abodeName} (Bậc ${prevGrade}) cho người kế thừa: miễn phí hạ xuống Bậc ${stepDownGrade}, hoặc trả phí tái điều hòa 1 mùa (${formatLt(reattuneFee)}) để giữ nguyên Bậc ${prevGrade}.`,
        `将 ${abodeName}（${prevGrade}阶）传予继承人：免费降为${stepDownGrade}阶，或付 1 季重调费（${formatLt(reattuneFee)}）保留${prevGrade}阶。`,
      ),
    ),
  });

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
      {/* Cave Abode Escrow & Protected Planted Herbs */}
      <section
        className="ttd-v1-inset"
        style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }}
        data-testid="succession-abode-escrow-panel"
      >
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
            {uiText(lang, "CAVE ABODE ESCROW & HERB GARDEN", "BẢO LƯU ĐỘNG PHỦ & DƯỢC VIÊN", "洞府托管与药圃")}
          </strong>
          {hasAbode && <span style={PILL_BADGE_STYLE}>G{prevGrade}</span>}
        </div>
        <hr style={FILIGREE_RULE_STYLE} />

        {hasAbode ? (
          <div style={{ display: "flex", flexDirection: "column", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
            <div style={{ fontWeight: 600, color: "var(--ttd-ink-dark)" }}>
              {abodeName} · G{prevGrade}
            </div>
            <div style={FILTER_ROW_STYLE}>
              <button
                type="button"
                disabled={disabled}
                data-testid="btn-abode-escrow-toggle"
                className={`ttd-v1-tab ${inheritAbode ? "ttd-v1-tab-active" : ""}`}
                style={{ minHeight: 26, padding: "2px 9px", fontSize: "var(--ttd-text-xs)" }}
                onClick={() => onToggleInheritAbode(!inheritAbode)}
                {...escrowTip}
              >
                {inheritAbode
                  ? uiText(lang, "✓ Inherit Cave Abode", "✓ Kế Thừa Động Phủ", "✓ 继承洞府")
                  : uiText(lang, "Decline Cave Abode", "Từ Chối Động Phủ", "放弃洞府")}
              </button>

              {inheritAbode && (
                <>
                  <button
                    type="button"
                    disabled={disabled}
                    data-testid="btn-abode-escrow-free"
                    className={`ttd-v1-tab ${!reattuneAbode ? "ttd-v1-tab-active" : ""}`}
                    style={{ minHeight: 26, padding: "2px 9px", fontSize: "var(--ttd-text-xs)" }}
                    onClick={() => onToggleReattuneAbode(false)}
                  >
                    {uiText(lang, `Free (−1 grade → G${stepDownGrade})`, `Miễn phí (hạ → Bậc ${stepDownGrade})`, `免费（降一阶 → ${stepDownGrade}阶）`)}
                  </button>
                  <button
                    type="button"
                    disabled={disabled || !reattuneAfford}
                    data-testid="btn-abode-escrow-reattune"
                    className={`ttd-v1-tab ${reattuneAbode && reattuneAfford ? "ttd-v1-tab-active" : ""}`}
                    style={{ minHeight: 26, padding: "2px 9px", fontSize: "var(--ttd-text-xs)" }}
                    onClick={() => onToggleReattuneAbode(true)}
                  >
                    {uiText(
                      lang,
                      `Keep G${prevGrade} (1-season · ${formatLt(reattuneFee)})`,
                      `Giữ Bậc ${prevGrade} (1 mùa · ${formatLt(reattuneFee)})`,
                      `保${prevGrade}阶（1季 · ${formatLt(reattuneFee)}）`,
                    )}
                  </button>
                </>
              )}
            </div>
            {!inheritAbode && (
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-cinnabar)" }}>
                {uiText(
                  lang,
                  "Declining releases the Cave Abode back to the wild upon succession.",
                  "Từ chối sẽ trả Động Phủ về tự nhiên sau khi truyền vị.",
                  "放弃后洞府将于传承结算时归还天地。",
                )}
              </div>
            )}
          </div>
        ) : (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "No Cave Abode currently held in escrow.", "Hiện chưa có Động Phủ nào trong diện bảo lưu.", "当前暂无可托管继承的洞府。")}
          </div>
        )}

        {/* Protected Planted Herbs (outside 3-heirloom cap) */}
        <div
          data-testid="succession-protected-herbs"
          style={{
            padding: "6px 8px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-base)",
            fontSize: "var(--ttd-text-xs)",
            display: "flex",
            flexDirection: "column",
            gap: 4,
          }}
        >
          <strong style={{ color: plantedHerbs.length > 0 ? "var(--ttd-jade)" : "var(--ttd-ink-muted)" }}>
            {uiText(
              lang,
              `Protected Planted Herbs (${plantedHerbs.length} · outside ${cap}-heirloom cap)`,
              `Linh Thảo Đang Trồng Được Bảo Vệ (${plantedHerbs.length} · ngoài giới hạn ${cap} di vật)`,
              `受保护在圃灵草（${plantedHerbs.length} 株 · 不占 ${cap} 件遗物名额）`,
            )}
          </strong>
          {plantedHerbs.length > 0 ? (
            <div style={{ display: "flex", gap: 4, flexWrap: "wrap" }}>
              {plantedHerbs.map((plot) => (
                <span key={`plot-${plot.plot_index}`} style={PILL_BADGE_STYLE}>
                  {plot.herb_name || plot.herb_id} (#{plot.plot_index + 1})
                </span>
              ))}
            </div>
          ) : (
            <span style={{ color: "var(--ttd-ink-muted)" }}>
              {uiText(lang, "No planted herbs currently in garden plots.", "Hiện không có linh thảo nào đang trồng.", "药圃中暂无在培灵草。")}
            </span>
          )}
        </div>
      </section>

      {/* Priority Heirloom Picker (NO `.slice(0, 12)` cap!) */}
      <section
        className="ttd-v1-inset"
        style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }}
        data-testid="succession-priority-heirlooms"
      >
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
            {uiText(lang, "HEIRLOOM & DAO LEGACY", "DI SẢN & ĐẠO THỐNG", "遗泽与道统")}
          </strong>
          <div style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <span style={PILL_BADGE_STYLE} data-testid="succession-priority-pin-count">
              {uiText(lang, `Priority Pins: ${priorityItemIds.length}/${cap}`, `Ưu tiên: ${priorityItemIds.length}/${cap}`, `优先遗物：${priorityItemIds.length}/${cap}`)}
            </span>
            {priorityItemIds.length > 0 && (
              <button
                type="button"
                className="ttd-wood-btn"
                style={{ fontSize: "var(--ttd-text-xs)", padding: "1px 6px" }}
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
        {!lockFlagsVerified && (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }} data-testid="succession-heirlooms-lock-note">
            {uiText(
              lang,
              "Preview only — reserved, consigned, and natal item locks are verified by the server during transfer.",
              "Chỉ xem trước — khóa bảo lưu, ký gửi và bản mệnh sẽ được máy chủ kiểm tra khi truyền thừa.",
              "仅供参考——预留、寄售与本命锁定将于传承结算时由服务器校验。",
            )}
          </div>
        )}
        {items.length === 0 ? (
          <div style={NOTICE_STYLE} data-testid="succession-heirlooms-empty">
            {uiText(
              lang,
              "No unbound, unlocked items currently held to pass on as heirlooms.",
              "Hiện không có vật phẩm tự do nào để truyền lại.",
              "当前没有未绑定且未锁定的物品可作为遗物传承。",
            )}
          </div>
        ) : (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(210px, 1fr))", gap: 6, maxHeight: 260, overflowY: "auto" }}>
            {items.map((item) => {
              const isPinned = pinnedSet.has(item.id);
              const pinDisabled = disabled || (!isPinned && priorityItemIds.length >= cap);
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
                  key={item.id}
                  tabIndex={0}
                  data-testid={`heirloom-item-${item.id}`}
                  {...itemTip}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    gap: 8,
                    padding: "6px 8px",
                    borderRadius: 2,
                    border: `${isPinned ? 1.5 : 1}px solid ${isPinned ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"}`,
                    backgroundColor: isPinned ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-base)",
                    fontSize: "var(--ttd-text-compact)",
                  }}
                >
                  <img
                    src={resolveHeirloomIcon(item.template_id ?? item.id, item.kind)}
                    alt={item.name}
                    width={28}
                    height={28}
                    decoding="sync"
                    style={{
                      flexShrink: 0,
                      objectFit: "contain",
                      borderRadius: 2,
                      backgroundColor: "var(--ttd-lacquer-header)",
                      padding: 2,
                    }}
                  />
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <strong style={{ display: "block", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                      {item.name}
                    </strong>
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      {formatLt(item.value_lt)} · G{item.grade}
                      {item.is_phu_bao ? ` · ${uiText(lang, "Phù Bảo", "Phù Bảo", "符宝")}` : ""}
                    </span>
                  </div>
                  <button
                    type="button"
                    disabled={pinDisabled}
                    data-testid={`btn-pin-heirloom-${item.id}`}
                    className={`ttd-v1-tab ${isPinned ? "ttd-v1-tab-active" : ""}`}
                    style={{ minHeight: 24, padding: "1px 7px", fontSize: "var(--ttd-text-xs)", flexShrink: 0 }}
                    onClick={() => onTogglePriorityItem(item.id)}
                  >
                    {isPinned ? uiText(lang, "Pinned", "Đã ghim", "已优先") : uiText(lang, "Pin", "Ưu tiên", "优先")}
                  </button>
                </div>
              );
            })}
          </div>
        )}
      </section>

      {/* Extra Destiny Perk Purchases */}
      <section
        className="ttd-v1-inset"
        style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }}
        data-testid="succession-extra-perks-panel"
      >
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
            {uiText(lang, "EXTRA DESTINY PERK PURCHASES", "MUA THÊM THIÊN MỆNH", "额外天命气运")}
          </strong>
          <span style={PILL_BADGE_STYLE}>
            +{extraPerks} ({extraPerks * EXTRA_PERK_KARMA_COST} {uiText(lang, "Karma", "Nghiệp", "业力")})
          </span>
        </div>
        <hr style={FILIGREE_RULE_STYLE} />
        {birthMode === "tu_dinh" ? (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "Self-Made birth grants free Destiny Perk selection with 0 Karma cost.", "Chế độ Tự Định cho chọn Thiên Mệnh tự do không tốn Nghiệp lực.", "自定命格可自由挑选天命气运，无需业力。")}
          </div>
        ) : (
          <div style={FILTER_ROW_STYLE}>
            {[0, 1, 2, MAX_EXTRA_PERKS].map((count) => {
              const cost = count * EXTRA_PERK_KARMA_COST;
              const affordable = cost <= karmaRemainingBeforePerks;
              const active = extraPerks === count;
              return (
                <button
                  key={`perk-extra-${count}`}
                  type="button"
                  disabled={disabled || (!active && !affordable)}
                  data-testid={`btn-extra-perks-${count}`}
                  className={`ttd-v1-tab ${active ? "ttd-v1-tab-active" : ""}`}
                  style={{ minHeight: 26, padding: "2px 9px", fontSize: "var(--ttd-text-xs)" }}
                  onClick={() => onChangeExtraPerks(count)}
                >
                  {count === 0
                    ? uiText(lang, "Standard (0 Karma)", "Mặc định (0 Nghiệp)", "默认（0 业力）")
                    : uiText(lang, `+${count} Perk (${cost} Karma)`, `+${count} Thiên Mệnh (${cost} Nghiệp)`, `+${count} 气运（${cost} 业力）`)}
                </button>
              );
            })}
          </div>
        )}
      </section>
    </div>
  );
}
