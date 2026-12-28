/**
 * Dedicated pre-populated `PhuBaoFightSlot` & Combat Belt `TalismanSlot` (`kim_cuong` / `than_hanh`)
 * grammar matching v1 `fight_slot.gd:165-182` and `fight_screen.gd:12540-12620`.
 */

import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { resolveItemIcon } from "../../components/index.js";
import { useActiveWindowTooltipRootKey } from "../../components/WindowTooltipPortal.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../components/use_tooltip_trigger.js";
import { trFight } from "./fight_l10n.js";

export interface PhuBaoSlotState {
  readonly name: string;
  readonly charges: number;
  readonly maxCharges: number;
  readonly armed: boolean;
  readonly realmGap: number;
  readonly windupPct?: number;
}

export interface CombatTalismanSlotState {
  readonly id: string;
  readonly kind: "kim_cuong" | "than_hanh" | "talisman";
  readonly name: string;
  readonly remaining: number;
  readonly tier: number;
}

export interface TalismanPhuBaoStripProps {
  readonly side: "A" | "B";
  readonly phuBao: PhuBaoSlotState | null;
  readonly talismans: readonly CombatTalismanSlotState[];
  readonly lang: SupportedUiLocale;
}

/** Pre-populated Phù Bảo combat slot (tabular `charges/max` numeral, windup bar, risk tip) + Talisman slots. */
export function TalismanPhuBaoStrip({
  side,
  phuBao,
  talismans,
  lang,
}: TalismanPhuBaoStripProps) {
  const activeTipKey = useActiveWindowTooltipRootKey();
  if (phuBao === null && talismans.length === 0) return null;

  const pbState =
    phuBao !== null
      ? phuBao.charges <= 0
        ? trFight(lang, `Exhausted (0/${phuBao.maxCharges})`, `Cạn lượt (0/${phuBao.maxCharges})`, `已耗尽（0/${phuBao.maxCharges}）`)
        : phuBao.armed
          ? trFight(lang, `ARMED (${phuBao.charges}/${phuBao.maxCharges})`, `SẴN SÀNG (${phuBao.charges}/${phuBao.maxCharges})`, `已解锁（${phuBao.charges}/${phuBao.maxCharges}）`)
          : trFight(lang, `SAFE / Unarmed (${phuBao.charges}/${phuBao.maxCharges})`, `AN TOÀN (${phuBao.charges}/${phuBao.maxCharges})`, `安全锁（${phuBao.charges}/${phuBao.maxCharges}）`)
      : "";
  const pbRisk =
    phuBao !== null && phuBao.realmGap >= 1
      ? trFight(
          lang,
          `Realm gap +${phuBao.realmGap}: requires windup channel & extra Spiritual Power (interruptible).`,
          `Chênh cảnh giới +${phuBao.realmGap}: cần tụ lực & tốn thêm linh lực (có thể bị ngắt).`,
          `跨境 +${phuBao.realmGap}：需蓄力引导并消耗额外灵力（可被打断）。`,
        )
      : trFight(
          lang,
          "Same-tier seal: activates instantly when its guard condition is met.",
          "Phù Bảo đồng cấp: kích hoạt tức thì khi thỏa điều kiện hộ thân.",
          "同阶符宝：满足守御条件时瞬发。",
        );

  const pbTip =
    phuBao !== null
      ? createTooltipTriggerProps<HTMLDivElement>(
          {
            entityKey: `ui:fight:phubao:${side}`,
            inlineFallback: buildInlineTooltip(
              `ui:fight:phubao:${side}`,
              `${phuBao.name} · ${Math.max(0, phuBao.charges)}/${Math.max(1, phuBao.maxCharges)}`,
              `${pbState}\n${pbRisk}`,
              trFight(lang, "Phù Bảo Combat Seal", "Phù Bảo Trợ Chiến", "战斗符宝"),
            ),
            placement: "top-left",
          },
          activeTipKey,
        )
      : null;

  return (
    <div
      data-testid={`talisman-phubao-strip-${side.toLowerCase()}`}
      style={{ display: "inline-flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}
    >
      {phuBao !== null && pbTip !== null && (
        <div
          tabIndex={0}
          data-testid={`phu-bao-fight-slot-${side.toLowerCase()}`}
          style={{
            position: "relative",
            width: 40,
            height: 40,
            borderRadius: 3,
            border: `1.5px solid ${phuBao.armed && phuBao.charges > 0 ? "var(--ttd-brass-bright)" : "var(--ttd-brass-dim)"}`,
            backgroundColor: "var(--ttd-lacquer-deep)",
            opacity: !phuBao.armed || phuBao.charges <= 0 ? 0.56 : 1,
            overflow: "hidden",
            cursor: "help",
            flexShrink: 0,
          }}
          {...pbTip}
        >
          <img
            src="/assets/icons/items/artifact_phu.png"
            alt={phuBao.name}
            width={36}
            height={36}
            style={{ width: "100%", height: "100%", objectFit: "contain", filter: !phuBao.armed || phuBao.charges <= 0 ? "grayscale(0.75)" : undefined }}
          />
          {phuBao.windupPct !== undefined && phuBao.windupPct > 0 && (
            <div
              data-testid={`phu-bao-windup-${side.toLowerCase()}`}
              style={{
                position: "absolute",
                left: 0,
                right: 0,
                top: 0,
                height: 4,
                backgroundColor: "var(--ttd-recess)",
              }}
            >
              <div style={{ height: "100%", width: `${Math.min(100, Math.round(phuBao.windupPct))}%`, backgroundColor: "var(--ttd-cinnabar-light)" }} />
            </div>
          )}
          <span
            style={{
              position: "absolute",
              right: 1,
              bottom: 0,
              padding: "0 3px",
              borderRadius: 2,
              backgroundColor: "var(--ttd-recess)",
              color: "var(--ttd-gold-tab)",
              fontSize: "var(--ttd-text-xs)",
              fontWeight: 700,
              lineHeight: 1.15,
              fontVariantNumeric: "tabular-nums",
            }}
          >
            {Math.max(0, phuBao.charges)}/{Math.max(1, phuBao.maxCharges)}
          </span>
        </div>
      )}

      {talismans.map((tal) => {
        const isKimCuong = tal.kind === "kim_cuong";
        const isThanHanh = tal.kind === "than_hanh";
        const tipKey = `ui:fight:talslot:${side}:${tal.id}`;
        const talTip = createTooltipTriggerProps<HTMLDivElement>(
          {
            entityKey: tipKey,
            inlineFallback: buildInlineTooltip(
              tipKey,
              `${tal.name} (T${tal.tier})`,
              trFight(
                lang,
                `${Math.max(0, tal.remaining)} remaining · Fires automatically when its guard is met.`,
                `Còn ${Math.max(0, tal.remaining)} lượt · Tự kích hoạt khi đủ điều kiện hộ thân.`,
                `剩余 ${Math.max(0, tal.remaining)} 次 · 满足条件时自动触发。`,
              ),
              isKimCuong
                ? trFight(lang, "Chamfered Ward Talisman", "Kim Cương Hộ Thuẫn Phù", "金刚护盾符")
                : isThanHanh
                  ? trFight(lang, "Diamond Utility Talisman", "Thần Hành Tiện Ích Phù", "神行效用符")
                  : trFight(lang, "Combat Talisman", "Phù Chiến Đấu", "斗法符箓"),
            ),
            placement: "top-left",
          },
          activeTipKey,
        );
        return (
          <div
            key={tal.id}
            tabIndex={0}
            data-testid={`talisman-slot-${side.toLowerCase()}-${tal.kind}`}
            style={{
              position: "relative",
              width: 40,
              height: 40,
              borderRadius: isKimCuong ? "8px 8px 14px 14px" : isThanHanh ? 2 : 3,
              border: `1.5px solid ${isKimCuong ? "var(--ttd-player-wood)" : "var(--ttd-brass-bright)"}`,
              backgroundColor: "var(--ttd-lacquer-deep)",
              opacity: tal.remaining <= 0 ? 0.5 : 1,
              overflow: "hidden",
              cursor: "help",
              flexShrink: 0,
              clipPath: isThanHanh ? "polygon(50% 0%, 100% 50%, 50% 100%, 0% 50%)" : undefined,
            }}
            {...talTip}
          >
            <img
              src={resolveItemIcon(tal.id, "talisman")}
              alt={tal.name}
              width={36}
              height={36}
              style={{ width: "100%", height: "100%", objectFit: "contain", padding: 3 }}
            />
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
                fontWeight: 700,
                lineHeight: 1.15,
              }}
            >
              ×{Math.max(0, tal.remaining)}
            </span>
          </div>
        );
      })}
    </div>
  );
}
