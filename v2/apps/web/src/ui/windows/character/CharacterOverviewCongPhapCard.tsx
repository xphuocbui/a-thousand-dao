/**
 * Tall vertical `CÔNG PHÁP` slot card deck for `CharacterOverviewTab` matching v1
 * `06_character.png` (`V07 CHAR-P0-04`):
 * - Header `CÔNG PHÁP` + `sym_scroll.png` + `10px` `BrassDivider` (no `1 / 3` badge).
 * - Subline `[res_cultivation.png] Speed factor: <manual> (layer X/Y) = xZ.ZZ`.
 * - 3 equal-width tall vertical `Illustrated.card` tiles with centered `64×64` icon frame
 *   (`/assets/icons/techniques/tech_<id>.png` fallback to element `cong_phap_*.png`),
 *   slot label, manual name, layer (`L1/6`), and carved `Change` button wired to an inline chooser
 *   (`collectEligibleManualOptions` + `set_cong_phap_slot`).
 * - `Not slotted: None` / spare learned manuals row with `24×24` icons below.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties via `character_styles.ts`.
 */

import { useEffect, useState } from "react";
import type { CharacterView, CongPhapSlotDto } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  dispatchWindowCommand,
  formatNum,
  formatUserCommandError,
  humanizeSlug,
  warmImageUrls,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  buildUnlockedCongPhapSlots,
  collectEligibleManualOptions,
} from "./character_logic.js";
import { buildConfirmCongPhapSlotCommand } from "./character_interact_catalog.js";
import {
  findStatTotal,
  formatCongPhapSlotLabel,
  isCongPhapSlotFilled,
  resolveCongPhapIconUrl,
  resolveTechniqueIconUrl,
  trChar,
} from "./character_helpers.js";
import {
  CHAR_INSET_STYLE,
  CHAR_SUBHEAD_STYLE,
  charCongPhapCardStyle,
  charCongPhapIconFrameStyle,
} from "./character_styles.js";
import { BrassDivider } from "./CharacterPortraitFrame.js";

export interface CharacterOverviewCongPhapCardProps {
  readonly data: CharacterView;
  readonly lang: UiLang;
  readonly locked?: boolean;
  readonly onRefetch?: () => void;
}

function TechniqueSlotIcon({
  slot,
  size,
}: {
  readonly slot: CongPhapSlotDto;
  readonly size: number;
}) {
  const filled = isCongPhapSlotFilled(slot);
  const fallback = resolveCongPhapIconUrl(slot.elements);
  const primary = filled ? resolveTechniqueIconUrl(slot.tech_id, slot.elements, slot.tech_kind) : fallback;
  const [src, setSrc] = useState(primary);

  useEffect(() => {
    setSrc(primary);
  }, [primary]);

  if (!filled) return null;
  return (
    <img
      src={src}
      alt=""
      width={size}
      height={size}
      decoding="sync"
      onError={() => {
        if (src !== fallback) setSrc(fallback);
      }}
      style={{ objectFit: "cover", width: "100%", height: "100%", display: "block" }}
    />
  );
}

/** v1-parity `CÔNG PHÁP` section with `64×64` vertical slot cards, inline `Change` chooser, and spare list. */
export function CharacterOverviewCongPhapCard({
  data,
  lang,
  locked = false,
  onRefetch,
}: CharacterOverviewCongPhapCardProps) {
  const [chooserSlot, setChooserSlot] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);
  const [pendingConfirm, setPendingConfirm] = useState<{
    readonly slotKey: string;
    readonly techId: string | null;
    readonly message: string;
  } | null>(null);

  useEffect(() => {
    setChooserSlot(null);
    setStatus(null);
    setPendingConfirm(null);
  }, [data.person_id]);

  const slots = buildUnlockedCongPhapSlots(data.cong_phap);
  const filled = slots.filter(isCongPhapSlotFilled);

  useEffect(() => {
    void warmImageUrls([
      "/assets/icons/symbols/sym_scroll.png",
      "/assets/icons/hud/res_cultivation.png",
      ...filled.map((s) => resolveTechniqueIconUrl(s.tech_id, s.elements, s.tech_kind)),
      ...filled.map((s) => resolveCongPhapIconUrl(s.elements)),
    ]);
  }, [data.person_id, filled.length]);
  const mainSlot = slots.find((s) => s.slot === "main" && isCongPhapSlotFilled(s)) ?? filled[0] ?? null;
  const speedPct = findStatTotal(data, "cultivation_speed_pct") ?? 0;
  const speedFactor = Math.max(0.01, 1 + speedPct / 100);
  const mainName =
    mainSlot !== null ? mainSlot.name.trim() || humanizeSlug(mainSlot.tech_id ?? "") : null;

  const slottedIds = new Set(filled.map((s) => (s.tech_id ?? "").trim()).filter((id) => id.length > 0));
  const spareManuals = data.known_manuals.filter((m) => {
    const id = (m.tech_id ?? "").trim();
    return id.length > 0 && !slottedIds.has(id);
  });

  const applySlot = async (slotKey: string, techId: string | null, confirmed = false): Promise<void> => {
    setBusy(true);
    setStatus(null);
    const cmd = confirmed
      ? buildConfirmCongPhapSlotCommand(slotKey, techId)
      : ({ kind: "set_cong_phap_slot", slot: slotKey, tech_id: techId } as const);
    const res = await dispatchWindowCommand(cmd);
    setBusy(false);
    if (!res.ok && res.errorCode === "needs_confirm") {
      setPendingConfirm({ slotKey, techId, message: res.message });
      playUiCue("refusal");
      return;
    }
    setPendingConfirm(null);
    setStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) {
      setChooserSlot(null);
      onRefetch?.();
    }
  };

  const activeChooserObj = chooserSlot !== null ? slots.find((s) => s.slot === chooserSlot) ?? null : null;
  const chooserOptions =
    activeChooserObj !== null
      ? collectEligibleManualOptions(
          data,
          activeChooserObj.slot,
          isCongPhapSlotFilled(activeChooserObj) ? activeChooserObj.tech_id : null,
        )
      : [];

  return (
    <section
      style={{ ...CHAR_INSET_STYLE, padding: "3px 9px", gap: 2 }}
      data-testid="character-overview-cong-phap-card"
    >
      <div style={CHAR_SUBHEAD_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
          <img src="/assets/icons/symbols/sym_scroll.png" alt="" width={16} height={16} style={{ objectFit: "contain" }} />
          {trChar(lang, "CÔNG PHÁP", "CÔNG PHÁP", "功法")}
        </span>
      </div>
      <BrassDivider height={6} />

      <div style={{ display: "flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums", lineHeight: 1.15 }}>
        <img src="/assets/icons/hud/res_cultivation.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
        {mainName !== null && mainSlot !== null ? (
          <span>
            {trChar(lang, "Speed factor:", "Hệ số tốc độ:", "修炼倍率：")}{" "}
            <strong>{mainName}</strong>{" "}
            <span style={{ color: "var(--ttd-ink-muted)" }}>
              ({trChar(lang, "layer", "tầng", "层")} {Math.max(1, mainSlot.layer)}/6)
            </span>{" "}
            = <strong>×{formatNum(speedFactor, 2)}</strong>
          </span>
        ) : (
          <span style={{ color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
            {trChar(lang, "No active cultivation manual slotted.", "Chưa tu luyện công pháp chủ đạo.", "尚未装备主修功法。")}
          </span>
        )}
      </div>

      {pendingConfirm !== null && (
        <div
          style={{ ...ERROR_NOTICE_STYLE, display: "flex", flexWrap: "wrap", alignItems: "center", justifyContent: "space-between", gap: 6 }}
          role="alert"
        >
          <span>{pendingConfirm.message}</span>
          <div style={{ display: "flex", gap: 6 }}>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={locked || busy}
              onClick={() => void applySlot(pendingConfirm.slotKey, pendingConfirm.techId, true)}
            >
              {trChar(lang, "Confirm Swap (Fatal)", "Xác Nhận Đổi (Tử Vong)", "确认更换（致命）")}
            </button>
            <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => setPendingConfirm(null)}>
              {trChar(lang, "Cancel", "Hủy", "取消")}
            </button>
          </div>
        </div>
      )}

      {status !== null && (
        <div style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={status.ok ? "status" : "alert"}>
          {status.ok ? status.message : formatUserCommandError(status, lang)}
        </div>
      )}

      <div style={{ display: "grid", gridTemplateColumns: `repeat(${Math.min(4, Math.max(3, slots.length))}, minmax(0, 1fr))`, gap: 5 }}>
        {slots.map((slot) => {
          const hasManual = isCongPhapSlotFilled(slot);
          const isChooserOpen = chooserSlot === slot.slot;
          const label = hasManual
            ? slot.name.trim() || humanizeSlug(slot.tech_id ?? "")
            : trChar(lang, "Empty", "Trống", "空槽");
          const slotTitle = formatCongPhapSlotLabel(slot.slot, lang);
          const tipKey = hasManual ? `manual:${slot.tech_id ?? slot.slot}` : `ui:char:cp:${slot.slot}`;
          return (
            <div key={slot.slot} style={{ display: "flex", flexDirection: "column", gap: 2, minWidth: 0 }}>
              <div
                tabIndex={0}
                data-testid={`overview-cong-phap-slot-${slot.slot}`}
                style={charCongPhapCardStyle(isChooserOpen)}
                {...createTooltipTriggerProps({
                  entityKey: tipKey,
                  inlineFallback: buildInlineTooltip(
                    tipKey,
                    label,
                    hasManual
                      ? `${slotTitle} · L${Math.max(1, slot.layer)}/6${slot.elements.length > 0 ? ` · ${slot.elements.join(", ")}` : ""}`
                      : trChar(lang, "Empty cultivation manual slot.", "Ô công pháp đang trống.", "空置功法槽位。"),
                    slotTitle,
                  ),
                })}
              >
                <div style={{ display: "flex", alignItems: "center", justifyContent: hasManual ? "space-between" : "center", width: "100%", gap: 4, lineHeight: 1.1 }}>
                  <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
                    {slotTitle}
                  </span>
                  {hasManual && (
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
                      L{Math.max(1, slot.layer)}/6
                    </span>
                  )}
                </div>
                <span style={charCongPhapIconFrameStyle(hasManual)}>
                  <TechniqueSlotIcon slot={slot} size={64} />
                </span>
                <span
                  style={{
                    fontSize: "var(--ttd-text-compact)",
                    fontWeight: hasManual ? 700 : 500,
                    color: hasManual ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)",
                    lineHeight: 1.15,
                    minHeight: 16,
                    flexShrink: 0,
                    maxWidth: "100%",
                    overflow: "hidden",
                    textOverflow: "ellipsis",
                    whiteSpace: "nowrap",
                  }}
                >
                  {label}
                </span>
              </div>
              {data.is_player && (
                <button
                  type="button"
                  className={isChooserOpen ? "ttd-wood-btn" : "ttd-btn ttd-btn-compact"}
                  disabled={locked || busy}
                  data-testid={`btn-change-cong-phap-${slot.slot}`}
                  style={{ width: "100%", paddingTop: 0, paddingBottom: 0, lineHeight: 1.25 }}
                  onClick={() => setChooserSlot(isChooserOpen ? null : slot.slot)}
                >
                  {trChar(lang, "Change", "Đổi", "更换")}
                </button>
              )}
            </div>
          );
        })}
      </div>

      {data.is_player && activeChooserObj !== null && (
        <div
          style={{
            padding: "6px 8px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-bright)",
            backgroundColor: "var(--ttd-row-paper-sel)",
            display: "flex",
            flexDirection: "column",
            gap: 5,
          }}
          data-testid={`cong-phap-chooser-${activeChooserObj.slot}`}
        >
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontSize: "var(--ttd-text-compact)", fontWeight: 700 }}>
            <span>
              {trChar(lang, "Choose manual for", "Chọn công pháp cho", "选择功法：")}{" "}
              {formatCongPhapSlotLabel(activeChooserObj.slot, lang)}
            </span>
            <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => setChooserSlot(null)}>
              {trChar(lang, "Close", "Đóng", "关闭")}
            </button>
          </div>
          <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
            {isCongPhapSlotFilled(activeChooserObj) && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy || locked}
                onClick={() => void applySlot(activeChooserObj.slot, null)}
              >
                {trChar(lang, "Clear slot", "Tháo ô", "卸下")}
              </button>
            )}
            {chooserOptions.map((opt) => (
              <button
                key={opt.id}
                type="button"
                className="ttd-wood-btn"
                disabled={busy || locked}
                onClick={() => void applySlot(activeChooserObj.slot, opt.id)}
              >
                {opt.label}
              </button>
            ))}
            {chooserOptions.length === 0 && (
              <span style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
                {trChar(lang, "No other eligible manuals learned.", "Không có công pháp phù hợp khác.", "暂无其他适配功法。")}
              </span>
            )}
          </div>
        </div>
      )}

      {/* Not slotted spare manuals row */}
      <div style={{ display: "flex", flexDirection: "column", gap: 3, paddingTop: 2, borderTop: "1px solid var(--ttd-parchment-border)", fontSize: "var(--ttd-text-compact)", lineHeight: 1.15 }}>
        {spareManuals.length === 0 ? (
          <div style={{ display: "flex", gap: 8, color: "var(--ttd-ink-muted)" }}>
            <strong style={{ color: "var(--ttd-ink-dark)" }}>{trChar(lang, "Not slotted", "Chưa khảm", "未装备")}</strong>
            <span>{trChar(lang, "None", "Không", "无")}</span>
          </div>
        ) : (
          spareManuals.map((m) => (
            <div key={m.tech_id ?? m.name} style={{ display: "flex", alignItems: "center", gap: 6 }}>
              <span style={{ width: 24, height: 24, flexShrink: 0, borderRadius: 2, border: "1px solid var(--ttd-brass-dim)", backgroundColor: "var(--ttd-meter-trough)", overflow: "hidden" }}>
                <TechniqueSlotIcon slot={m} size={24} />
              </span>
              <span style={{ color: "var(--ttd-ink-dark)", fontWeight: 600 }}>
                {m.name.trim() || humanizeSlug(m.tech_id ?? "")}
              </span>
              {m.layer > 0 && <span style={{ color: "var(--ttd-ink-muted)" }}>L{m.layer}</span>}
            </div>
          ))
        )}
      </div>
    </section>
  );
}
