/**
 * 3-row mirrored `LowerTrays` + vertical stat plates matching v1 `26_combat.png`
 * (`V06` P1-7, `W21-06-03`, `W21-06-04`, `W21-06-09`):
 * - Row 1: `WARDS` (1x `40px` dashed slot) | `ITEMS` (2x `40px` dashed slots)
 * - Row 2: `BUFFS` | `DEBUFFS` (live-expiring & cleanse-pruned chips w/ Rosewood tooltips)
 * - Row 3: `STATUS` (deduplicated battle states) | 4 vertical stat plates wired with distinct
 *   painted `<InlineSymbol>` icons (`sym_ward`, `status_shield`, `sym_dodge`, `sym_crit`)
 *   and transparent Rosewood running-telemetry tooltips (zero native `title=` attributes).
 */

import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { InlineSymbol } from "../../components/InlineSymbol.js";
import { useActiveWindowTooltipRootKey } from "../../components/WindowTooltipPortal.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../components/use_tooltip_trigger.js";
import {
  ICON_BADGE_STAR_DAO,
  ICON_STATUS_SHIELD,
  ICON_STATUS_WARN,
  ICON_WIN_INVENTORY,
  type FighterTraySummary,
  type TrayChip,
} from "./fight_dashboard_data.js";
import { CompanionsStrip, type FightCompanionTile } from "./CompanionsStrip.js";
import {
  TalismanPhuBaoStrip,
  type CombatTalismanSlotState,
  type PhuBaoSlotState,
} from "./TalismanPhuBaoStrip.js";
import { trFight } from "./fight_l10n.js";

export interface FightTrayGridProps {
  readonly side: "A" | "B";
  readonly tray: FighterTraySummary;
  readonly lang: SupportedUiLocale;
  readonly companions?: readonly FightCompanionTile[];
  readonly phuBao?: PhuBaoSlotState | null;
  readonly talismans?: readonly CombatTalismanSlotState[];
  readonly activeFilterArtId?: string | null;
  readonly onToggleArtFilter?: ((side: "A" | "B", artId: string, label: string) => void) | undefined;
}

function chipBorderColor(tone: TrayChip["tone"]): string {
  if (tone === "debuff") return "var(--ttd-cinnabar-light)";
  if (tone === "buff") return "var(--ttd-jade)";
  if (tone === "ward") return "var(--ttd-player-wood)";
  if (tone === "state") return "var(--ttd-amber-wood)";
  return "var(--ttd-brass-bright)";
}

function chipToneSubtitle(tone: TrayChip["tone"], lang: SupportedUiLocale): string {
  if (tone === "ward") return trFight(lang, "Active Ward", "Hộ Thuẫn Đang Bật", "生效护盾");
  if (tone === "buff") return trFight(lang, "Active Buff", "Tăng Ích Hiện Tại", "当前增益");
  if (tone === "debuff") return trFight(lang, "Active Debuff", "Bất Lợi Hiện Tại", "当前减益");
  if (tone === "state") return trFight(lang, "Battle State", "Trạng Thái Chiến Đấu", "战斗状态");
  return trFight(lang, "Combat Item", "Vật Phẩm Chiến Đấu", "战斗道具");
}

function formatChipTooltipBody(chip: TrayChip, lang: SupportedUiLocale): string {
  const parts: string[] = [];
  if (chip.count > 1) {
    parts.push(trFight(lang, `Stacks: ×${chip.count}`, `Tầng: ×${chip.count}`, `层数：×${chip.count}`));
  }
  if (chip.remainingMs !== undefined) {
    const sec = (chip.remainingMs / 1000).toFixed(1);
    parts.push(trFight(lang, `Remaining: ${sec} s`, `Còn lại: ${sec} giây`, `剩余：${sec} 秒`));
  }
  if (chip.detail !== undefined && chip.detail.length > 0) {
    parts.push(chip.detail);
  }
  if (parts.length === 0) {
    parts.push(trFight(lang, "Active in this bout.", "Đang có hiệu lực trong trận.", "本场生效中。"));
  }
  return parts.join(" · ");
}

function TrayPlate({
  side,
  plateKey,
  title,
  iconUrl,
  chips,
  emptySlotCount,
  slotSize,
  alignRight,
  lang,
  testId,
}: {
  readonly side: "A" | "B";
  readonly plateKey: string;
  readonly title: string;
  readonly iconUrl: string;
  readonly chips: readonly TrayChip[];
  readonly emptySlotCount: number;
  readonly slotSize: number;
  readonly alignRight: boolean;
  readonly lang: SupportedUiLocale;
  readonly testId?: string;
}) {
  const activeTipKey = useActiveWindowTooltipRootKey();
  const blanks = emptySlotCount > 0 ? Math.max(0, emptySlotCount - chips.length) : 0;
  return (
    <div className="ttd-fight-tray-plate" data-testid={testId}>
      <div
        style={{
          display: "flex",
          alignItems: "center",
          flexDirection: alignRight ? "row-reverse" : "row",
          gap: 5,
          marginBottom: 4,
          fontSize: "var(--ttd-text-xs)",
          fontWeight: 600,
          letterSpacing: "0.06em",
          color: "var(--ttd-brass-bright)",
          textTransform: "uppercase",
        }}
      >
        <img src={iconUrl} alt="" width={14} height={14} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
        <span>{title}</span>
      </div>

      <div
        style={{
          flex: 1,
          display: "flex",
          flexWrap: "wrap",
          alignItems: "center",
          justifyContent: alignRight ? "flex-end" : "flex-start",
          gap: 6,
          overflow: "hidden",
        }}
      >
        {chips.map((c) => {
          const tipKey = `ui:fight:chip:${side}:${plateKey}:${c.id}`;
          const tipProps = createTooltipTriggerProps(
            {
              entityKey: tipKey,
              inlineFallback: buildInlineTooltip(
                tipKey,
                c.label,
                formatChipTooltipBody(c, lang),
                chipToneSubtitle(c.tone, lang),
              ),
              placement: "top-left",
            },
            activeTipKey,
          );
          return (
            <div
              key={c.id}
              tabIndex={0}
              role="note"
              aria-label={c.label}
              style={{
                position: "relative",
                width: slotSize,
                height: slotSize,
                flexShrink: 0,
                borderRadius: 3,
                border: `1.5px solid ${chipBorderColor(c.tone)}`,
                backgroundColor: "var(--ttd-lacquer-deep)",
                overflow: "hidden",
                cursor: "help",
              }}
              data-testid={`fight-chip-${side.toLowerCase()}-${plateKey}-${c.id}`}
              {...tipProps}
            >
              <img
                src={c.iconUrl}
                alt={c.label}
                width={slotSize - 2}
                height={slotSize - 2}
                decoding="sync"
                style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
                onError={(ev) => {
                  if (!ev.currentTarget.src.endsWith(c.fallbackUrl)) {
                    ev.currentTarget.src = c.fallbackUrl;
                  }
                }}
              />
              {c.count > 1 && (
                <span
                  style={{
                    position: "absolute",
                    right: 1,
                    bottom: 0,
                    padding: "0 3px",
                    borderRadius: 2,
                    backgroundColor: "var(--ttd-recess)",
                    color: "var(--ttd-gold-text)",
                    fontSize: "var(--ttd-text-xs)",
                    lineHeight: 1.15,
                    fontWeight: 700,
                    fontVariantNumeric: "tabular-nums",
                  }}
                >
                  {c.count}
                </span>
              )}
            </div>
          );
        })}

        {Array.from({ length: blanks }, (_, idx) => (
          <div
            key={`empty-${idx}`}
            aria-hidden="true"
            style={{
              width: slotSize,
              height: slotSize,
              flexShrink: 0,
              borderRadius: 3,
              border: "1.5px dashed var(--ttd-brass-dim)",
              backgroundColor: "var(--ttd-recess)",
              opacity: 0.85,
            }}
          />
        ))}

        {chips.length === 0 && emptySlotCount === 0 && (
          <span style={{ color: "var(--ttd-bone-muted)", fontSize: "var(--ttd-text-body)", padding: "0 4px" }}>—</span>
        )}
      </div>
    </div>
  );
}

function VerticalStatPlates({
  side,
  tray,
  lang,
}: {
  readonly side: "A" | "B";
  readonly tray: FighterTraySummary;
  readonly lang: SupportedUiLocale;
}) {
  const activeTipKey = useActiveWindowTooltipRootKey();
  const critDisplay = tray.hitsDealt > 0 ? `${tray.critPct}%` : "—";
  const evadeDisplay = tray.hitsTargeted > 0 ? `${tray.evadePct}%` : "—";
  const cells = [
    {
      key: "ward",
      symbolId: "sym_ward",
      label: trFight(lang, "Ward Qi", "Linh Thuẫn", "盾耗灵"),
      val: String(tray.wardStat),
      tipTitle: trFight(lang, "Ward Qi Spent", "Linh Lực Hộ Thuẫn Đã Tiêu", "护盾累计耗灵"),
      tipBody: trFight(
        lang,
        `${tray.wardStat} Spiritual Power drained by active wards so far.`,
        `Hộ thuẫn đã tiêu hao ${tray.wardStat} linh lực tính tới thời điểm hiện tại.`,
        `护盾目前已消耗 ${tray.wardStat} 点灵力。`,
      ),
    },
    {
      key: "block",
      symbolId: "status_shield",
      label: trFight(lang, "Soak", "Hấp Thụ", "吸收"),
      val: tray.blockStat.toFixed(1),
      tipTitle: trFight(lang, "Ward & Shield Soak", "Sát Thương Hộ Thuẫn Hấp Thụ", "护盾累计吸收"),
      tipBody: trFight(
        lang,
        `${tray.blockStat.toFixed(2)} incoming damage absorbed by shields so far.`,
        `Hộ thuẫn đã hấp thụ ${tray.blockStat.toFixed(2)} sát thương tính tới hiện tại.`,
        `护盾目前已吸收 ${tray.blockStat.toFixed(2)} 点伤害。`,
      ),
    },
    {
      key: "evade",
      symbolId: "sym_dodge",
      label: trFight(lang, "Evade", "Né", "闪避"),
      val: evadeDisplay,
      tipTitle: trFight(lang, "Realized Evade Rate", "Tỉ Lệ Né Thực Tế", "实际闪避率"),
      tipBody: trFight(
        lang,
        `Evaded ${tray.evadesCount} of ${tray.hitsTargeted} incoming attacks so far (${tray.evadePct}%).`,
        `Đã né ${tray.evadesCount}/${tray.hitsTargeted} đòn đánh tới hiện tại (${tray.evadePct}%).`,
        `目前闪避 ${tray.evadesCount}/${tray.hitsTargeted} 次来袭攻击（${tray.evadePct}%）。`,
      ),
    },
    {
      key: "crit",
      symbolId: "sym_crit",
      label: trFight(lang, "Crits", "Bạo Kích", "暴击"),
      val: critDisplay,
      tipTitle: trFight(lang, "Realized Crit Rate", "Tỉ Lệ Bạo Thực Tế", "实际暴击率"),
      tipBody: trFight(
        lang,
        `${tray.critsDealt} critical hits out of ${tray.hitsDealt} landed hits so far (${tray.critPct}%).`,
        `${tray.critsDealt}/${tray.hitsDealt} đòn đánh trúng đã bạo kích tới hiện tại (${tray.critPct}%).`,
        `目前已命中 ${tray.hitsDealt} 次，其中暴击 ${tray.critsDealt} 次（${tray.critPct}%）。`,
      ),
    },
  ] as const;

  return (
    <div className="ttd-fight-stat-grid">
      {cells.map((c) => {
        const tipKey = `ui:fight:stat:${side}:${c.key}`;
        const tipProps = createTooltipTriggerProps(
          {
            entityKey: tipKey,
            inlineFallback: buildInlineTooltip(
              tipKey,
              c.tipTitle,
              c.tipBody,
              trFight(lang, "Running Bout Telemetry", "Thống Kê Trong Trận", "本场实时统计"),
            ),
            placement: "top-left",
          },
          activeTipKey,
        );
        return (
          <div
            key={c.key}
            tabIndex={0}
            className="ttd-fight-stat-plate"
            data-testid={`fight-stat-${side.toLowerCase()}-${c.key}`}
            {...tipProps}
          >
            <div className="ttd-fight-stat-head">
              <span className="ttd-fight-stat-icon">
                <InlineSymbol id={c.symbolId} size={12} />
              </span>
              <span className="ttd-fight-stat-label">{c.label}</span>
            </div>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-gold-text)" }}>{c.val}</strong>
          </div>
        );
      })}
    </div>
  );
}

/** Mirrored 3-row LowerTrays stack (WARDS/ITEMS + Phù Bảo/Talisman slots, BUFFS/DEBUFFS, STATUS + stats + CompanionsStrip). */
export function FightTrayGrid({
  side,
  tray,
  lang,
  companions = [],
  phuBao = null,
  talismans = [],
  activeFilterArtId = null,
  onToggleArtFilter,
}: FightTrayGridProps) {
  const alignRight = side === "B";
  const prePopSlotsCount = (phuBao !== null ? 1 : 0) + talismans.length;
  const wards = (
    <TrayPlate
      side={side}
      plateKey="wards"
      title={trFight(lang, "WARDS", "HỘ THUẪN", "护盾")}
      iconUrl={ICON_STATUS_SHIELD}
      chips={tray.wards}
      emptySlotCount={1}
      slotSize={40}
      alignRight={alignRight}
      lang={lang}
    />
  );
  const items = (
    <div className="ttd-fight-tray-plate" data-testid={`fight-tray-items-${side.toLowerCase()}`}>
      <div
        style={{
          display: "flex",
          alignItems: "center",
          flexDirection: alignRight ? "row-reverse" : "row",
          gap: 5,
          marginBottom: 4,
          fontSize: "var(--ttd-text-xs)",
          fontWeight: 600,
          letterSpacing: "0.06em",
          color: "var(--ttd-brass-bright)",
          textTransform: "uppercase",
        }}
      >
        <img src={ICON_WIN_INVENTORY} alt="" width={14} height={14} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
        <span>{trFight(lang, "ITEMS", "VẬT PHẨM", "道具")}</span>
      </div>
      <div style={{ flex: 1, display: "flex", flexWrap: "wrap", alignItems: "center", justifyContent: alignRight ? "flex-end" : "flex-start", gap: 6 }}>
        <TalismanPhuBaoStrip side={side} phuBao={phuBao} talismans={talismans} lang={lang} />
        {tray.items.map((c) => (
          <div
            key={c.id}
            style={{
              position: "relative",
              width: 40,
              height: 40,
              borderRadius: 3,
              border: "1.5px solid var(--ttd-brass-bright)",
              backgroundColor: "var(--ttd-lacquer-deep)",
              overflow: "hidden",
              flexShrink: 0,
            }}
            data-testid={`fight-chip-${side.toLowerCase()}-items-${c.id}`}
          >
            <img src={c.iconUrl} alt={c.label} width={38} height={38} style={{ width: "100%", height: "100%", objectFit: "cover" }} />
          </div>
        ))}
        {Array.from({ length: Math.max(0, 2 - prePopSlotsCount - tray.items.length) }, (_, idx) => (
          <div
            key={`empty-item-${idx}`}
            aria-hidden="true"
            style={{
              width: 40,
              height: 40,
              flexShrink: 0,
              borderRadius: 3,
              border: "1.5px dashed var(--ttd-brass-dim)",
              backgroundColor: "var(--ttd-recess)",
              opacity: 0.85,
            }}
          />
        ))}
      </div>
    </div>
  );
  const buffs = (
    <TrayPlate
      side={side}
      plateKey="buffs"
      title={trFight(lang, "BUFFS", "TĂNG ÍCH", "增益")}
      iconUrl={ICON_BADGE_STAR_DAO}
      chips={tray.buffs}
      emptySlotCount={0}
      slotSize={32}
      alignRight={alignRight}
      lang={lang}
    />
  );
  const debuffs = (
    <TrayPlate
      side={side}
      plateKey="debuffs"
      title={trFight(lang, "DEBUFFS", "BẤT LỢI", "减益")}
      iconUrl={ICON_STATUS_WARN}
      chips={tray.debuffs}
      emptySlotCount={0}
      slotSize={32}
      alignRight={alignRight}
      lang={lang}
    />
  );
  const status = (
    <TrayPlate
      side={side}
      plateKey="status"
      title={trFight(lang, "STATUS", "TRẠNG THÁI", "状态")}
      iconUrl={ICON_STATUS_WARN}
      chips={tray.statusStrip}
      emptySlotCount={0}
      slotSize={32}
      alignRight={alignRight}
      lang={lang}
      testId={`fight-tray-status-${side.toLowerCase()}`}
    />
  );
  const stats = <VerticalStatPlates side={side} tray={tray} lang={lang} />;

  return (
    <div className="ttd-fight-trays-col">
      <div className="ttd-fight-tray-row">
        {alignRight ? (
          <>
            {items}
            {wards}
          </>
        ) : (
          <>
            {wards}
            {items}
          </>
        )}
      </div>
      <div className="ttd-fight-tray-row">
        {alignRight ? (
          <>
            {debuffs}
            {buffs}
          </>
        ) : (
          <>
            {buffs}
            {debuffs}
          </>
        )}
      </div>
      <div className={`ttd-fight-tray-row ${alignRight ? "ttd-fight-tray-row-stats-left" : "ttd-fight-tray-row-stats-right"}`}>
        {alignRight ? (
          <>
            {stats}
            {status}
          </>
        ) : (
          <>
            {status}
            {stats}
          </>
        )}
      </div>
      <CompanionsStrip
        side={side}
        companions={companions}
        activeFilterArtId={activeFilterArtId}
        lang={lang}
        onToggleArtFilter={onToggleArtFilter}
      />
    </div>
  );
}
