/**
 * Collapsible Guard / Phù Bảo Inspector for `CharacterCombatTab` mirroring
 * v1 `character_window.gd:6131-6522`:
 * - Target selector pills across slotted combat talismans + Phù Bảo.
 * - Phù Bảo charge pips row (`● ● ○ X/Y`), realm-gap windup/Qi warning, trivial-guard warning,
 *   and `Blind Fight Auto-Arm` toggle (`talisman_op: set_phu_bao_blind_auto_arm`).
 * - 6 canonical Guard Presets + custom 1–2 predicate AND/OR guard editor.
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`, zero raw `checkmarks`.
 */

import { useState } from "react";
import type { TalismanItemDto } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  dispatchWindowCommand,
  formatUserCommandError,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { trChar } from "./character_helpers.js";
import { CHAR_TILE_STYLE } from "./character_styles.js";
import {
  GUARD_OPS,
  GUARD_PRESET_SPECS,
  GUARD_READ_OPTIONS,
  isTrivialGuardRule,
  serializeGuardPredicates,
  serializeRustGuardExpr,
  type GuardPredicate,
  type GuardPresetSpec,
} from "./character_guard_helpers.js";

export {
  GUARD_PRESET_SPECS,
  isTrivialGuardRule,
  serializeGuardPredicates,
  type GuardPredicate,
  type GuardPresetSpec,
};

export interface CharacterGuardInspectorProps {
  readonly slottedCombat: readonly TalismanItemDto[];
  readonly slottedPhuBao: TalismanItemDto | null;
  readonly blindAutoArm: boolean;
  readonly realmIndex: number;
  readonly lang: UiLang;
  readonly locked: boolean;
  readonly defaultOpen?: boolean;
  readonly onRefetch?: () => void;
}

/** Renders Phù Bảo charge pips (`● ● ○ X/Y`) using strictly semantic CSS variables. */
export function PhuBaoChargePips({
  charges,
  maxCharges,
}: {
  readonly charges: number;
  readonly maxCharges: number;
}) {
  const total = Math.max(1, Math.min(8, Math.trunc(maxCharges)));
  const filled = Math.max(0, Math.min(total, Math.trunc(charges)));
  return (
    <span
      data-testid="phu-bao-charge-pips"
      style={{ display: "inline-flex", alignItems: "center", gap: 4 }}
      aria-label={`${filled} / ${total} charges`}
    >
      {Array.from({ length: total }).map((_, idx) => (
        <span
          key={idx}
          style={{
            width: 9,
            height: 9,
            borderRadius: "50%",
            display: "inline-block",
            border: "1px solid var(--ttd-brass-bright)",
            backgroundColor: idx < filled ? "var(--ttd-brass-bright)" : "var(--ttd-lacquer-deep)",
          }}
        />
      ))}
      <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, fontVariantNumeric: "tabular-nums" }}>
        {filled}/{total}
      </span>
    </span>
  );
}

/** Collapsible Guard / Phù Bảo Inspector drawer with 6 presets and 1–2 predicate custom editor. */
export function CharacterGuardInspector({
  slottedCombat,
  slottedPhuBao,
  blindAutoArm,
  realmIndex,
  lang,
  locked,
  defaultOpen = false,
  onRefetch,
}: CharacterGuardInspectorProps) {
  const [open, setOpen] = useState(defaultOpen);
  const [selectedKey, setSelectedKey] = useState<string>(slottedPhuBao ? "phu_bao" : (slottedCombat[0]?.item_id ?? ""));
  const [pred1, setPred1] = useState<GuardPredicate>({ read: "own.hp_share", op: "<=", value: 0.5 });
  const [usePred2, setUsePred2] = useState(false);
  const [pred2, setPred2] = useState<GuardPredicate>({ read: "fight.time", op: ">=", value: 10 });
  const [combinator, setCombinator] = useState<"AND" | "OR">("AND");
  const [localRuleOverrides, setLocalRuleOverrides] = useState<Readonly<Record<string, string>>>({});
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);

  const isPbTarget = selectedKey === "phu_bao" && slottedPhuBao !== null;
  const activeItem = isPbTarget
    ? slottedPhuBao
    : (slottedCombat.find((t) => t.item_id === selectedKey) ?? slottedPhuBao ?? slottedCombat[0] ?? null);
  const activeId = activeItem?.item_id ?? "";
  const activeRule = localRuleOverrides[activeId] ?? activeItem?.guard_rule ?? "always";

  const summaryParts: string[] = [];
  if (slottedCombat.length > 0) {
    summaryParts.push(
      trChar(
        lang,
        `${slottedCombat.length} ${slottedCombat.length === 1 ? "talisman" : "talismans"}`,
        `${slottedCombat.length} phù`,
        `${slottedCombat.length} 道符箓`,
      ),
    );
  }
  if (slottedPhuBao !== null) {
    summaryParts.push(trChar(lang, "1 Phù Bảo", "1 Phù Bảo", "1 符宝"));
  }

  const applyGuardRule = async (ruleExpr: string): Promise<void> => {
    if (locked || busy || activeItem === null) return;
    setBusy(true);
    setStatus(null);
    const res = await dispatchWindowCommand({
      kind: "talisman_op",
      op: "set_talisman_guard",
      pattern_id: ruleExpr,
      item_id: activeItem.item_id,
      slot_index: activeItem.slot_index ?? null,
      flag: activeItem.is_phu_bao,
    });
    setBusy(false);
    setLocalRuleOverrides((prev) => ({ ...prev, [activeItem.item_id]: ruleExpr }));
    setStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) onRefetch?.();
  };

  const toggleBlindAutoArm = async (): Promise<void> => {
    if (locked || busy) return;
    setBusy(true);
    setStatus(null);
    const res = await dispatchWindowCommand({
      kind: "talisman_op",
      op: "set_phu_bao_blind_auto_arm",
      pattern_id: null,
      item_id: slottedPhuBao?.item_id ?? null,
      slot_index: null,
      flag: !blindAutoArm,
    });
    setBusy(false);
    setStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) onRefetch?.();
  };

  const realmGap = activeItem !== null && activeItem.is_phu_bao ? Math.max(0, activeItem.tier - realmIndex) : 0;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6 }} data-testid="char-guard-inspector">
      <button
        type="button"
        className={`ttd-btn ttd-btn-compact ${open ? "ttd-btn-active" : ""}`}
        data-testid="char-guard-inspector-toggle"
        onClick={() => setOpen((prev) => !prev)}
        style={{ display: "flex", alignItems: "center", justifyContent: "space-between", width: "100%", textAlign: "left" }}
      >
        <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
          <img src="/assets/icons/symbols/sym_talisman.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
          <strong>
            {open
              ? trChar(lang, "▾ Guard / Phù Bảo Inspector", "▾ Trình Chỉnh Quy Tắc Phù / Phù Bảo", "▾ 符箓 / 符宝守御检视器")
              : trChar(lang, "▸ Guard / Phù Bảo Inspector", "▸ Trình Chỉnh Quy Tắc Phù / Phù Bảo", "▸ 符箓 / 符宝守御检视器")}
          </strong>
        </span>
        {summaryParts.length > 0 && (
          <span style={{ fontSize: "var(--ttd-text-xs)", opacity: 0.85 }}>{summaryParts.join(" · ")}</span>
        )}
      </button>

      {open && (
        <div
          data-testid="char-guard-inspector-panel"
          style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 7, padding: "8px 10px" }}
        >
          {status !== null && (
            <div style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={status.ok ? "status" : "alert"}>
              {status.ok ? status.message : formatUserCommandError(status, lang)}
            </div>
          )}

          {activeItem === null ? (
            <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
              {trChar(
                lang,
                "Slot a combat talisman or Phù Bảo in the pouch above to configure firing guards and blind-fight auto-arm.",
                "Khảm chiến phù hoặc Phù Bảo vào túi trên để cấu hình điều kiện kích hoạt.",
                "请先在上方符囊装配战斗符或符宝，再配置触发条件与盲战自启。",
              )}
            </div>
          ) : (
            <>
              {/* Target selector pills */}
              <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
                {slottedCombat.map((t) => (
                  <button
                    key={t.item_id}
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${activeItem.item_id === t.item_id ? "ttd-btn-active" : ""}`}
                    onClick={() => setSelectedKey(t.item_id)}
                  >
                    {t.name}
                  </button>
                ))}
                {slottedPhuBao !== null && (
                  <button
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${activeItem.item_id === slottedPhuBao.item_id ? "ttd-btn-active" : ""}`}
                    onClick={() => setSelectedKey("phu_bao")}
                  >
                    {slottedPhuBao.name} (Phù Bảo)
                  </button>
                )}
              </div>

              {/* Charges & Phù Bảo disclosures */}
              <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", justifyContent: "space-between", gap: 6, width: "100%" }}>
                <strong style={{ fontSize: "var(--ttd-text-small)" }}>
                  {activeItem.name} · T{activeItem.tier}
                </strong>
                <PhuBaoChargePips charges={activeItem.charges} maxCharges={Math.max(1, activeItem.max_charges)} />
              </div>

              {activeItem.is_phu_bao && realmGap >= 1 && (
                <div
                  data-testid="phu-bao-realm-gap-warning"
                  style={{
                    display: "flex",
                    alignItems: "center",
                    gap: 6,
                    padding: "4px 7px",
                    borderRadius: 3,
                    border: "1px solid var(--ttd-amber-wood)",
                    backgroundColor: "var(--ttd-danger-mid-bg)",
                    color: "var(--ttd-danger-mid-fg)",
                    fontSize: "var(--ttd-text-xs)",
                    fontWeight: 600,
                  }}
                >
                  <img src="/assets/icons/ui/badge_warn_brass.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
                  <span>
                    {trChar(
                      lang,
                      `+${realmGap} realm-gap seal: ${realmGap === 1 ? "1.5" : "2.5"}s channel windup · ${realmGap === 1 ? "35" : "60"}% Spiritual Power cost.`,
                      `Vượt +${realmGap} cảnh giới: tụ lực ${realmGap === 1 ? "1.5" : "2.5"} giây · tốn ${realmGap === 1 ? "35" : "60"}% Linh lực.`,
                      `跨 +${realmGap} 阶御宝：蓄力 ${realmGap === 1 ? "1.5" : "2.5"} 秒 · 消耗 ${realmGap === 1 ? "35" : "60"}% 灵力。`,
                    )}
                  </span>
                </div>
              )}

              {activeItem.is_phu_bao && isTrivialGuardRule(activeRule) && (
                <div
                  data-testid="phu-bao-trivial-guard-warning"
                  style={{
                    display: "flex",
                    alignItems: "center",
                    gap: 6,
                    padding: "4px 7px",
                    borderRadius: 3,
                    border: "1px solid var(--ttd-amber-wood)",
                    backgroundColor: "var(--ttd-danger-mid-bg)",
                    color: "var(--ttd-danger-mid-fg)",
                    fontSize: "var(--ttd-text-xs)",
                  }}
                >
                  <img src="/assets/icons/ui/badge_warn_brass.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
                  <span>
                    {trChar(
                      lang,
                      "Always-true guard: this Phù Bảo will fire immediately on round 1 unless restricted.",
                      "Điều kiện luôn đúng: Phù Bảo này sẽ kích hoạt ngay lượt đầu nếu không đặt ngưỡng.",
                      "常真条件：未设阈值时，此符宝将在开场立即消耗充能。",
                    )}
                  </span>
                </div>
              )}

              {activeItem.is_phu_bao && (
                <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, width: "100%" }}>
                  <span
                    style={{ display: "inline-flex" }}
                    {...createTooltipTriggerProps<HTMLSpanElement>({
                      entityKey: "ui:char:pb:blind_auto_arm",
                      inlineFallback: buildInlineTooltip(
                        "ui:char:pb:blind_auto_arm",
                        trChar(lang, "Blind Fight Auto-Arm", "Tự Nạp Khi Phục Kích", "遭遇战自动启宝"),
                        trChar(
                          lang,
                          "Automatically arms this Phù Bảo in surprise / blind fights when ON.",
                          "Tự động nạp Phù Bảo trong các trận phục kích bất ngờ khi bật.",
                          "开启后在突发遭遇战中自动启用此符宝。",
                        ),
                      ),
                    })}
                  >
                    <button
                      type="button"
                      className={`ttd-btn ttd-btn-compact ${blindAutoArm ? "ttd-btn-active" : ""}`}
                      disabled={locked || busy}
                      data-testid="btn-blind-fight-auto-arm"
                      onClick={() => void toggleBlindAutoArm()}
                    >
                      {trChar(lang, "Blind Fight Auto-Arm:", "Tự nạp phục kích:", "遭遇战自动启宝：")}{" "}
                      {blindAutoArm ? trChar(lang, "ON", "BẬT", "开") : trChar(lang, "OFF", "TẮT", "关")}
                    </button>
                  </span>
                </div>
              )}

              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }} data-testid="guard-active-rule">
                <strong>{trChar(lang, "Active guard:", "Quy tắc hiện tại:", "当前条件：")}</strong> {activeRule}
              </div>

              {/* 6 Canonical Guard Presets */}
              <div style={{ display: "flex", flexDirection: "column", gap: 3, width: "100%" }}>
                <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-muted)" }}>
                  {trChar(lang, "Guard Presets", "Mẫu Quy Tắc Hộ Thân", "守御预设")}
                </span>
                <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }} data-testid="guard-preset-row">
                  {GUARD_PRESET_SPECS.map((preset) => (
                    <button
                      key={preset.id}
                      type="button"
                      className={`ttd-btn ttd-btn-compact ${activeRule === preset.ruleExpr ? "ttd-btn-active" : ""}`}
                      disabled={locked || busy}
                      data-testid={`btn-guard-preset-${preset.id}`}
                      onClick={() => void applyGuardRule(preset.ruleExpr)}
                      style={{ fontSize: "var(--ttd-text-xs)" }}
                    >
                      {trChar(lang, preset.en, preset.vi, preset.zh)}
                    </button>
                  ))}
                </div>
              </div>

              {/* Custom 1–2 AND/OR Predicate Guard Editor */}
              <div style={{ display: "flex", flexDirection: "column", gap: 5, width: "100%", paddingTop: 4, borderTop: "1px solid var(--ttd-parchment-border)" }} data-testid="custom-guard-editor">
                <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-muted)" }}>
                  {trChar(lang, "Custom Guard (1–2 Predicates)", "Quy Tắc Tùy Chỉnh (1–2 Điều Kiện)", "自定义条件（1–2 项）")}
                </span>
                <div style={{ display: "flex", flexWrap: "wrap", gap: 4, alignItems: "center" }}>
                  <select
                    className="ttd-input"
                    value={pred1.read}
                    disabled={locked || busy}
                    data-testid="select-guard-pred1-read"
                    onChange={(ev) => setPred1({ ...pred1, read: ev.currentTarget.value as GuardPredicate["read"] })}
                    style={{ fontSize: "var(--ttd-text-xs)" }}
                  >
                    {GUARD_READ_OPTIONS.map((ro) => (
                      <option key={ro.id} value={ro.id}>{trChar(lang, ro.en, ro.vi, ro.zh)}</option>
                    ))}
                  </select>
                  <select
                    className="ttd-input"
                    value={pred1.op}
                    disabled={locked || busy}
                    data-testid="select-guard-pred1-op"
                    onChange={(ev) => setPred1({ ...pred1, op: ev.currentTarget.value as GuardPredicate["op"] })}
                    style={{ fontSize: "var(--ttd-text-xs)" }}
                  >
                    {GUARD_OPS.map((o) => <option key={o} value={o}>{o}</option>)}
                  </select>
                  <input
                    type="number"
                    className="ttd-input"
                    style={{ width: 64, fontSize: "var(--ttd-text-xs)" }}
                    disabled={locked || busy}
                    data-testid="input-guard-pred1-val"
                    value={pred1.read === "fight.time" ? Math.round(pred1.value) : Math.round(pred1.value * 100)}
                    onChange={(ev) => {
                      const raw = Number(ev.currentTarget.value) || 0;
                      setPred1({ ...pred1, value: pred1.read === "fight.time" ? raw : Math.max(0, Math.min(1, raw / 100)) });
                    }}
                  />
                </div>

                <div style={{ display: "flex", gap: 5, alignItems: "center" }}>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={locked || busy}
                    data-testid="btn-guard-combinator"
                    onClick={() => setCombinator((c) => (c === "AND" ? "OR" : "AND"))}
                    style={{ fontSize: "var(--ttd-text-xs)" }}
                  >
                    {trChar(lang, `Combinator: ${combinator}`, `Kết hợp: ${combinator}`, `逻辑：${combinator}`)}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={locked || busy}
                    data-testid="btn-guard-toggle-pred2"
                    onClick={() => setUsePred2((prev) => !prev)}
                    style={{ fontSize: "var(--ttd-text-xs)" }}
                  >
                    {usePred2
                      ? trChar(lang, "Remove 2nd condition", "Bỏ điều kiện 2", "移除第 2 条件")
                      : trChar(lang, "Add 2nd condition", "Thêm điều kiện 2", "添加第 2 条件")}
                  </button>
                </div>

                {usePred2 && (
                  <div style={{ display: "flex", flexWrap: "wrap", gap: 4, alignItems: "center" }}>
                    <select
                      className="ttd-input"
                      value={pred2.read}
                      disabled={locked || busy}
                      data-testid="select-guard-pred2-read"
                      onChange={(ev) => setPred2({ ...pred2, read: ev.currentTarget.value as GuardPredicate["read"] })}
                      style={{ fontSize: "var(--ttd-text-xs)" }}
                    >
                      {GUARD_READ_OPTIONS.map((ro) => (
                        <option key={ro.id} value={ro.id}>{trChar(lang, ro.en, ro.vi, ro.zh)}</option>
                      ))}
                    </select>
                    <select
                      className="ttd-input"
                      value={pred2.op}
                      disabled={locked || busy}
                      data-testid="select-guard-pred2-op"
                      onChange={(ev) => setPred2({ ...pred2, op: ev.currentTarget.value as GuardPredicate["op"] })}
                      style={{ fontSize: "var(--ttd-text-xs)" }}
                    >
                      {GUARD_OPS.map((o) => <option key={o} value={o}>{o}</option>)}
                    </select>
                    <input
                      type="number"
                      className="ttd-input"
                      style={{ width: 64, fontSize: "var(--ttd-text-xs)" }}
                      disabled={locked || busy}
                      data-testid="input-guard-pred2-val"
                      value={pred2.read === "fight.time" ? Math.round(pred2.value) : Math.round(pred2.value * 100)}
                      onChange={(ev) => {
                        const raw = Number(ev.currentTarget.value) || 0;
                        setPred2({ ...pred2, value: pred2.read === "fight.time" ? raw : Math.max(0, Math.min(1, raw / 100)) });
                      }}
                    />
                  </div>
                )}

                <div
                  data-testid="custom-guard-preview"
                  style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}
                >
                  {trChar(lang, "Expression:", "Biểu thức:", "表达式：")}{" "}
                  <code>{serializeRustGuardExpr(usePred2 ? [pred1, pred2] : [pred1], combinator)}</code>
                </div>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={locked || busy}
                  data-testid="btn-apply-custom-guard"
                  style={{ alignSelf: "flex-start" }}
                  onClick={() => void applyGuardRule(serializeRustGuardExpr(usePred2 ? [pred1, pred2] : [pred1], combinator))}
                >
                  {trChar(lang, "Apply Custom Guard", "Áp Dụng Quy Tắc Tùy Chỉnh", "应用自定义条件")}
                </button>
              </div>
            </>
          )}
        </div>
      )}
    </div>
  );
}
