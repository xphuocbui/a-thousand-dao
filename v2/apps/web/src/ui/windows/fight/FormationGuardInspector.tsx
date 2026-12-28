/**
 * Formation Board Talisman Pouch, collapsible Phù Bảo Guard Inspector, and Plain Row
 * priority reorder controls (`src/ui/windows/character_window.gd:5805-6522`, Lane 2 #4/#28/#49).
 */

import { useState } from "react";
import type { PlainArtEntryDto, TalismanDetailView, TalismanItemDto } from "@ttd/bridge-types";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { trFight } from "./fight_l10n.js";

export interface FormationGuardInspectorProps {
  readonly locale: SupportedUiLocale;
  readonly disabled: boolean;
  readonly talismanDetail: TalismanDetailView | null;
  readonly plainArts: readonly PlainArtEntryDto[];
  readonly onToggleBlindAutoArm: (next: boolean) => void;
  readonly onToggleSafetyLatch: (next: boolean) => void;
  readonly onMovePlainArt: (index: number, delta: -1 | 1) => void;
}

/** Talisman Pouch + Phù Bảo Guard Inspector + Plain Row Priority Controls inside `FormationBoard`. */
export function FormationGuardInspector({
  locale,
  disabled,
  talismanDetail,
  plainArts,
  onToggleBlindAutoArm,
  onToggleSafetyLatch,
  onMovePlainArt,
}: FormationGuardInspectorProps) {
  const [inspectorOpen, setInspectorOpen] = useState(true);
  const allTals: readonly TalismanItemDto[] = talismanDetail?.talismans ?? [];
  const pouchTalismans = allTals.filter((t) => !t.is_phu_bao && t.charges > 0 && !t.reserved && !t.consigned);
  const phuBaos = allTals.filter((t) => t.is_phu_bao && !t.reserved && !t.consigned);
  const activePb = phuBaos.find((t) => t.charges > 0) ?? phuBaos[0] ?? null;
  const playerRealm = talismanDetail?.player_realm_index ?? 0;
  const pbGap = activePb !== null ? Math.max(0, activePb.tier - playerRealm) : 0;
  const blindAutoArm = talismanDetail?.phu_bao_blind_auto_arm ?? false;
  const safetyLatch = talismanDetail?.phu_bao_safety_latch ?? true;

  const blindTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: "ui:formation:pb-blind-auto-arm",
    inlineFallback: buildInlineTooltip(
      "ui:formation:pb-blind-auto-arm",
      trFight(locale, "Blind Fight Auto-Arm", "Tự Mở Khóa Khi Bị Phục Kích", "遭遇战自动解锁"),
      trFight(
        locale,
        "When enabled, ambushes and blind encounters automatically arm your slotted Phù Bảo.",
        "Khi bật, trận phục kích bất ngờ sẽ tự động mở khóa Phù Bảo đang gắn.",
        "开启后，遭遇突袭时将自动解除符宝安全锁。",
      ),
    ),
  });

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8, paddingTop: 6, borderTop: "1px solid var(--ttd-tile-edge)" }}>
      {/* Talisman Pouch Sub-Row */}
      <section data-testid="formation-talisman-pouch" style={{ display: "flex", flexDirection: "column", gap: 4 }}>
        <span style={{ color: "var(--ttd-brass)", fontWeight: 600 }}>
          {trFight(locale, `Talisman Pouch (${pouchTalismans.length})`, `Túi Phù Lục (${pouchTalismans.length})`, `符袋（${pouchTalismans.length}）`)}
        </span>
        {pouchTalismans.length === 0 ? (
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {trFight(locale, "No charged combat talismans in pouch.", "Chưa có phù chiến đấu trong túi.", "符袋中暂无充能斗法符。")}
          </span>
        ) : (
          <div style={{ display: "flex", gap: 4, flexWrap: "wrap" }}>
            {pouchTalismans.slice(0, 6).map((t) => (
              <span
                key={t.item_id}
                style={{
                  padding: "2px 6px",
                  borderRadius: 2,
                  border: "1px solid var(--ttd-brass-dim)",
                  backgroundColor: "var(--ttd-rosewood)",
                  color: "var(--ttd-gold-text)",
                  fontSize: "var(--ttd-text-xs)",
                }}
              >
                {t.name} ×{Math.max(1, Math.round(t.charges))}
              </span>
            ))}
          </div>
        )}
      </section>

      {/* Collapsible Phù Bảo Guard Inspector */}
      <section
        data-testid="formation-phu-bao-inspector"
        style={{
          padding: "6px 8px",
          borderRadius: 3,
          border: "1px solid var(--ttd-brass-dim)",
          backgroundColor: "var(--ttd-rosewood)",
          display: "flex",
          flexDirection: "column",
          gap: 5,
        }}
      >
        <button
          type="button"
          onClick={() => setInspectorOpen((v) => !v)}
          data-testid="btn-toggle-pb-inspector"
          style={{
            background: "transparent",
            border: "none",
            padding: 0,
            color: "var(--ttd-brass-bright)",
            fontWeight: 700,
            fontSize: "var(--ttd-text-xs)",
            textAlign: "left",
            cursor: "pointer",
          }}
        >
          {inspectorOpen ? "▾" : "▸"}{" "}
          {trFight(locale, "Guard / Phù Bảo Inspector", "Kiểm Soát Hộ Thân & Phù Bảo", "守御与符宝检视")}
        </button>

        {inspectorOpen && (
          <div style={{ display: "flex", flexDirection: "column", gap: 5, fontSize: "var(--ttd-text-xs)" }}>
            {activePb !== null ? (
              <>
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
                  <strong style={{ color: "var(--ttd-gold-tab)" }}>{activePb.name}</strong>
                  <span data-testid="formation-pb-pips" style={{ letterSpacing: "0.1em", color: "var(--ttd-brass-bright)" }}>
                    {Array.from({ length: Math.max(1, activePb.max_charges) }, (_, idx) =>
                      idx < activePb.charges ? "●" : "○",
                    ).join(" ")}{" "}
                    {activePb.charges}/{Math.max(1, activePb.max_charges)}
                  </span>
                </div>
                <div style={{ color: pbGap >= 1 ? "var(--ttd-cinnabar-light)" : "var(--ttd-bone-muted)" }}>
                  {pbGap >= 1
                    ? trFight(locale, `Realm Gap +${pbGap}: windup channel + extra Qi required.`, `Chênh Cảnh Giới +${pbGap}: cần tụ lực & thêm linh lực.`, `跨境 +${pbGap}：需蓄力与额外灵力。`)
                    : trFight(locale, "Same-tier seal: instant activation on guard trigger.", "Đồng cấp: kích hoạt tức thì khi thỏa hộ thân.", "同阶符宝：满足条件瞬发。")}
                </div>
              </>
            ) : (
              <span style={{ color: "var(--ttd-bone-muted)" }}>
                {trFight(locale, "No Phù Bảo currently slotted.", "Chưa gắn Phù Bảo.", "未装配符宝。")}
              </span>
            )}

            <div style={{ display: "flex", gap: 5, flexWrap: "wrap" }}>
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${!safetyLatch ? "ttd-btn-commit" : ""}`}
                disabled={disabled}
                data-testid="btn-formation-pb-latch"
                onClick={() => onToggleSafetyLatch(!safetyLatch)}
              >
                {safetyLatch
                  ? trFight(locale, "Latch: SAFE", "Khóa: AN TOÀN", "安全锁：开")
                  : trFight(locale, "Latch: ARMED", "Khóa: SẴN SÀNG", "安全锁：解")}
              </button>
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${blindAutoArm ? "ttd-btn-active" : ""}`}
                disabled={disabled}
                data-testid="btn-formation-pb-blind-auto"
                onClick={() => onToggleBlindAutoArm(!blindAutoArm)}
                {...blindTip}
              >
                {blindAutoArm
                  ? trFight(locale, "Blind Auto-Arm: ON", "Phục Kích Tự Mở: BẬT", "遭遇自解：开")
                  : trFight(locale, "Blind Auto-Arm: OFF", "Phục Kích Tự Mở: TẮT", "遭遇自解：关")}
              </button>
            </div>
          </div>
        )}
      </section>

      {/* Plain Row Priority Controls (Lane 2 #49) */}
      <section data-testid="formation-plain-row-controls" style={{ display: "flex", flexDirection: "column", gap: 4 }}>
        <span style={{ color: "var(--ttd-brass)", fontWeight: 600 }}>
          {trFight(locale, "Plain Row Priority", "Thứ Tự Ưu Tiên Hàng Ngang", "平排施法优先级")}
        </span>
        {plainArts.length === 0 ? (
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {trFight(locale, "No regular combat arts to reorder.", "Chưa có chiêu thức thường để sắp xếp.", "暂无常规斗法术可排序。")}
          </span>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
            {plainArts.map((art, idx) => (
              <div
                key={art.art_id}
                data-testid={`formation-plain-art-${art.art_id}`}
                style={{
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "space-between",
                  gap: 6,
                  padding: "3px 6px",
                  borderRadius: 2,
                  border: "1px solid var(--ttd-tile-edge)",
                  backgroundColor: "var(--ttd-rosewood)",
                  fontSize: "var(--ttd-text-xs)",
                }}
              >
                <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  <strong>{idx + 1}.</strong> {art.name}
                </span>
                <span style={{ display: "inline-flex", gap: 3, flexShrink: 0 }}>
                  <button
                    type="button"
                    className="ttd-wood-btn"
                    style={{ padding: "0 5px", fontSize: "var(--ttd-text-xs)" }}
                    disabled={disabled || idx === 0}
                    data-testid={`btn-plain-art-up-${art.art_id}`}
                    onClick={() => onMovePlainArt(idx, -1)}
                  >
                    ▲
                  </button>
                  <button
                    type="button"
                    className="ttd-wood-btn"
                    style={{ padding: "0 5px", fontSize: "var(--ttd-text-xs)" }}
                    disabled={disabled || idx === plainArts.length - 1}
                    data-testid={`btn-plain-art-down-${art.art_id}`}
                    onClick={() => onMovePlainArt(idx, 1)}
                  >
                    ▼
                  </button>
                </span>
              </div>
            ))}
          </div>
        )}
      </section>
    </div>
  );
}
