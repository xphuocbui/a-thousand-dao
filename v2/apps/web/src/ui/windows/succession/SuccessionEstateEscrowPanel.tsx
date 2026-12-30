/**
 * Cave Abode, planted herbs, priority heirlooms and extra Destiny choices for the next life
 * (`src/ui/windows/succession_screen.gd:1656-2101`, `T-022`).
 */

import type { AbodeDetailView } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  PILL_BADGE_STYLE,
  formatLt,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import type { ExtendedItemCardDto } from "./SuccessionHeirGrid.js";
import { SuccessionHeirloomPanel } from "./SuccessionHeirloomPanel.js";
import { HEIRLOOM_CAP, resolveInheritableAbode } from "./succession_estate.js";
import {
  EXTRA_PERK_KARMA_COST,
  MAX_EXTRA_PERKS,
  type ExtendedHeirCandidate,
  type ExtendedSuccessionView,
} from "./succession_logic.js";
import type { BlockedHeirloom } from "./use_succession_inventory.js";

export interface SuccessionEstateEscrowPanelProps {
  readonly data: ExtendedSuccessionView;
  readonly abodeData: AbodeDetailView | null;
  readonly items: readonly ExtendedItemCardDto[];
  readonly blockedItems?: readonly BlockedHeirloom[];
  /** Heir who settles the estate; defaults to the first eligible heir. */
  readonly activeHeir?: ExtendedHeirCandidate | null;
  /** A rebirth inherits no estate, so the abode and heirloom choices are closed. */
  readonly rebirthSelected?: boolean;
  readonly totalItems: number;
  readonly lockFlagsVerified: boolean;
  readonly inheritAbode: boolean;
  readonly reattuneAbode: boolean;
  readonly priorityItemIds: readonly string[];
  readonly extraPerks: number;
  readonly karmaRemainingBeforePerks: number;
  /** Birth mode of the next life (`effectiveBirthMode`). */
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
  blockedItems = [],
  activeHeir,
  rebirthSelected = false,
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
  const abode = resolveInheritableAbode(data, abodeData);
  const { hasAbode, prevGrade, stepDownGrade, reattuneFee, canReattune } = abode;
  const abodeName = abode.placeName ?? uiText(lang, "Cave Abode", "Động Phủ", "洞府");
  const heir = rebirthSelected ? null : (activeHeir ?? data.heirs[0] ?? null);
  const abodePasses = hasAbode && heir !== null && inheritAbode;
  const reattuneChosen = abodePasses && canReattune && reattuneAbode;
  // The heir pays from the settled purse; stones the heir already owns are not on the wire.
  const feeAtRisk = reattuneChosen && heir !== null && heir.estate_lt < reattuneFee;
  // A rented residence passes nothing on, but its purse and planted herbs still belong to this estate.
  const plantedHerbs = (abodeData?.plots ?? []).filter((p) => p.herb_id !== null && p.herb_id.length > 0);

  const escrowTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: "ui:succession:abode-escrow",
    inlineFallback: buildInlineTooltip(
      "ui:succession:abode-escrow",
      uiText(lang, "Inherit Cave Abode", "Kế Thừa Động Phủ", "继承洞府"),
      uiText(
        lang,
        canReattune
          ? `${abodeName} passes free at G${stepDownGrade}, or stays G${prevGrade} if the heir pays ${formatLt(reattuneFee)}. An heir who already owns an equal or better abode keeps their own.`
          : `${abodeName} passes free and stays G1. An heir who already owns an abode keeps their own.`,
        canReattune
          ? `${abodeName} truyền miễn phí ở Bậc ${stepDownGrade}, hoặc giữ Bậc ${prevGrade} nếu người kế vị trả ${formatLt(reattuneFee)}. Người đã có động phủ ngang hoặc tốt hơn sẽ giữ động phủ của mình.`
          : `${abodeName} truyền miễn phí và giữ Bậc 1. Người đã có động phủ sẽ giữ động phủ của mình.`,
        canReattune
          ? `${abodeName} 免费传承降为${stepDownGrade}阶；继承人付 ${formatLt(reattuneFee)} 可保${prevGrade}阶。已有同阶或更佳洞府者保留自有洞府。`
          : `${abodeName} 免费传承，仍为1阶。已有洞府者保留自有洞府。`,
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
            {uiText(lang, "CAVE ABODE & HERB GARDEN", "ĐỘNG PHỦ & DƯỢC VIÊN", "洞府与药圃")}
          </strong>
          {hasAbode && <span style={PILL_BADGE_STYLE}>G{prevGrade}</span>}
        </div>
        <hr style={FILIGREE_RULE_STYLE} />

        {hasAbode ? (
          <div style={{ display: "flex", flexDirection: "column", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
            <div style={{ fontWeight: 600, color: "var(--ttd-ink-dark)" }}>{abodeName}</div>
            {heir === null ? (
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)" }} data-testid="succession-abode-forfeit">
                {rebirthSelected
                  ? uiText(lang, "A rebirth does not inherit the Cave Abode.", "Luân hồi không thừa kế Động Phủ.", "转世不继承洞府。")
                  : uiText(lang, "No heir can take over the Cave Abode.", "Không có người kế vị tiếp quản Động Phủ.", "无继承人可接管洞府。")}
              </div>
            ) : (
            <div style={FILTER_ROW_STYLE}>
              <button
                type="button"
                disabled={disabled}
                aria-pressed={inheritAbode}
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
                    className={`ttd-v1-tab ${!reattuneChosen ? "ttd-v1-tab-active" : ""}`}
                    style={{ minHeight: 26, padding: "2px 9px", fontSize: "var(--ttd-text-xs)" }}
                    onClick={() => onToggleReattuneAbode(false)}
                  >
                    {canReattune
                      ? uiText(lang, `Free (drops to G${stepDownGrade})`, `Miễn phí (hạ còn Bậc ${stepDownGrade})`, `免费（降为${stepDownGrade}阶）`)
                      : uiText(lang, "Free (stays G1)", "Miễn phí (giữ Bậc 1)", "免费（仍为1阶）")}
                  </button>
                  {canReattune && (
                  <button
                    type="button"
                    disabled={disabled}
                    data-testid="btn-abode-escrow-reattune"
                    className={`ttd-v1-tab ${reattuneChosen ? "ttd-v1-tab-active" : ""}`}
                    style={{ minHeight: 26, padding: "2px 9px", fontSize: "var(--ttd-text-xs)" }}
                    onClick={() => onToggleReattuneAbode(true)}
                  >
                    {uiText(
                      lang,
                      `Keep G${prevGrade} (heir pays ${formatLt(reattuneFee)})`,
                      `Giữ Bậc ${prevGrade} (người kế vị trả ${formatLt(reattuneFee)})`,
                      `保${prevGrade}阶（继承人付 ${formatLt(reattuneFee)}）`,
                    )}
                  </button>
                  )}
                </>
              )}
            </div>
            )}
            {feeAtRisk && heir !== null && (
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)" }} data-testid="succession-reattune-warning">
                {uiText(
                  lang,
                  `${heir.name} receives ${formatLt(heir.estate_lt)}, less than the fee. If their own stones do not cover the rest, the abode drops to G${stepDownGrade} and no fee is taken.`,
                  `${heir.name} chỉ nhận ${formatLt(heir.estate_lt)}, thấp hơn phí. Nếu linh thạch riêng không đủ bù, Động Phủ hạ còn Bậc ${stepDownGrade} và không thu phí.`,
                  `${heir.name} 所得 ${formatLt(heir.estate_lt)}，不足以支付费用。若其自有灵石仍不足，洞府降为${stepDownGrade}阶，且不收费。`,
                )}
              </div>
            )}
            {heir !== null && !inheritAbode && (
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)" }}>
                {uiText(
                  lang,
                  "The Cave Abode and its planted herbs are left behind.",
                  "Động Phủ cùng linh thảo đang trồng sẽ bị bỏ lại.",
                  "洞府及在圃灵草将一并舍弃。",
                )}
              </div>
            )}
          </div>
        ) : (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "No Cave Abode to pass on.", "Không có Động Phủ để truyền lại.", "没有可传承的洞府。")}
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
          <strong style={{ color: plantedHerbs.length === 0 ? "var(--ttd-ink-muted)" : abodePasses ? "var(--ttd-jade)" : "var(--ttd-delta-neg)" }}>
            {plantedHerbs.length === 0 || abodePasses
              ? uiText(
                  lang,
                  `Planted herbs pass with the abode (${plantedHerbs.length}, outside the ${HEIRLOOM_CAP}-heirloom cap)`,
                  `Linh thảo đang trồng truyền cùng Động Phủ (${plantedHerbs.length}, ngoài giới hạn ${HEIRLOOM_CAP} di vật)`,
                  `在圃灵草随洞府传承（${plantedHerbs.length} 株，不占 ${HEIRLOOM_CAP} 件遗物名额）`,
                )
              : uiText(
                  lang,
                  `Planted herbs are lost without the abode (${plantedHerbs.length})`,
                  `Không kế thừa Động Phủ thì mất linh thảo đang trồng (${plantedHerbs.length})`,
                  `不继承洞府则在圃灵草尽失（${plantedHerbs.length} 株）`,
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

      <SuccessionHeirloomPanel
        items={items}
        blockedItems={blockedItems}
        totalItems={totalItems}
        lockFlagsVerified={lockFlagsVerified}
        priorityItemIds={priorityItemIds}
        heir={heir}
        rebirthSelected={rebirthSelected}
        grossPurse={abodeData?.player_balance ?? null}
        reattuneFee={reattuneChosen ? reattuneFee : 0}
        disabled={disabled}
        lang={lang}
        onTogglePriorityItem={onTogglePriorityItem}
        onClearPriorityItems={onClearPriorityItems}
      />

      {/* Extra Destiny Perk Purchases */}
      <section
        className="ttd-v1-inset"
        style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }}
        data-testid="succession-extra-perks-panel"
      >
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
            {uiText(lang, "EXTRA DESTINY CHOICES", "THÊM LƯỢT THIÊN MỆNH", "加购天命抉择")}
          </strong>
          <span style={PILL_BADGE_STYLE}>
            +{extraPerks} ({extraPerks * EXTRA_PERK_KARMA_COST} {uiText(lang, "Karma", "Nghiệp", "业力")})
          </span>
        </div>
        <hr style={FILIGREE_RULE_STYLE} />
        {birthMode === "tu_dinh" ? (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {uiText(
              lang,
              "A Self-Made life gets the standard Destiny choice only. Extra choices need a Fated life.",
              "Đời Tự Định chỉ có một lượt Thiên Mệnh mặc định. Mua thêm cần đời Thiên Định.",
              "自定之命仅有一次默认天命抉择，加购须为天定之命。",
            )}
          </div>
        ) : (
          <>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {uiText(
              lang,
              "Each choice picks 1 of 3 Destiny Perks at the start of the next life.",
              "Mỗi lượt chọn 1 trong 3 Thiên Mệnh khi bắt đầu kiếp sau.",
              "每次抉择于来世之初三选一天命气运。",
            )}
          </div>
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
                    : uiText(lang, `+${count} (${cost} Karma)`, `+${count} (${cost} Nghiệp)`, `+${count}（${cost} 业力）`)}
                </button>
              );
            })}
          </div>
          </>
        )}
      </section>
    </div>
  );
}
