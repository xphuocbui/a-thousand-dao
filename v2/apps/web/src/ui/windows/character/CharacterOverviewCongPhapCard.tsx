/**
 * Tall vertical `CÔNG PHÁP` slot card deck for `CharacterOverviewTab` matching v1
 * `character_window.gd:7535-7725` (`V07 CHAR-P0-04`):
 * - Dynamic `t.layers` denominator (`L{layer}/{maxLayers}`, never hardcoded `/6`).
 * - Mastery progress (`mastery / next_cost`), `gated (higher realm)`, `Great Completion`,
 *   `unusable` root warning, and lore tooltips.
 * - Inline chooser lists ALL slot-kind-fitting learned manuals, showing unusable,
 *   already-slotted, and currently-slotted manuals as disabled rows with explicit reasons
 *   (wrapped in non-disabled tooltip `<span>`s per `W22-WEB-P1-06`).
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl` literals — uses CSS custom properties via `character_styles.ts`.
 */

import { useEffect, useRef, useState } from "react";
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
import { canMutatePlayerCharacter } from "./character_display_helpers.js";
import {
  buildCongPhapProgressSummary,
  buildUnlockedCongPhapSlots,
  collectCongPhapChooserRows,
  formatCongPhapDisableReason,
  formatCongPhapHarmonyBadge,
  getCachedCongPhapMetaCatalog,
  isManualUsableForCharacter,
  loadCongPhapMetaCatalog,
  resolveCongPhapMaxLayers,
  resolveCongPhapSlotWireMetrics,
  type CongPhapExtendedDto,
  type CongPhapTemplateMeta,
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
  readonly containerWidth?: number;
  readonly locked?: boolean;
  readonly observerMode?: boolean;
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

/** v1-parity `CÔNG PHÁP` section with dynamic layer denominators, server speed/harmony/beyond-realm & chooser. */
export function CharacterOverviewCongPhapCard({
  data,
  lang,
  containerWidth = 0,
  locked = false,
  observerMode = false,
}: CharacterOverviewCongPhapCardProps) {
  const canMutate = canMutatePlayerCharacter(data, observerMode);
  const [chooserSlot, setChooserSlot] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);
  const [catalog, setCatalog] = useState<ReadonlyMap<string, CongPhapTemplateMeta> | null>(() =>
    getCachedCongPhapMetaCatalog(),
  );
  const [pendingConfirm, setPendingConfirm] = useState<{
    readonly slotKey: string;
    readonly techId: string | null;
    readonly message: string;
  } | null>(null);
  const activePersonRef = useRef(data.person_id);
  activePersonRef.current = data.person_id;
  const reqSeqRef = useRef(0);

  useEffect(() => {
    reqSeqRef.current += 1;
    setChooserSlot(null);
    setBusy(false);
    setStatus(null);
    setPendingConfirm(null);
  }, [data.person_id]);

  useEffect(() => {
    if (catalog !== null) return undefined;
    let cancelled = false;
    void loadCongPhapMetaCatalog().then((loaded) => {
      if (!cancelled) setCatalog(loaded);
    });
    return () => {
      cancelled = true;
    };
  }, [catalog]);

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

  const mainSlot = (slots.find((s) => s.slot === "main" && isCongPhapSlotFilled(s)) ?? filled[0] ?? null) as CongPhapExtendedDto | null;
  const mainMaxLayers = mainSlot !== null ? resolveCongPhapMaxLayers(mainSlot, catalog) : 6;
  const mainWire = mainSlot !== null ? resolveCongPhapSlotWireMetrics(mainSlot) : null;
  const speedPct = findStatTotal(data, "cultivation_speed_pct") ?? 0;
  const speedFactor = mainWire?.manualSpeedFactor ?? Math.max(0.01, 1 + speedPct / 100);
  const mainName =
    mainSlot !== null ? mainSlot.name.trim() || humanizeSlug(mainSlot.tech_id ?? "") : null;
  const slotCols = containerWidth > 0 && containerWidth < 520 ? 2 : Math.min(4, Math.max(3, slots.length));

  const slottedIds = new Set(filled.map((s) => (s.tech_id ?? "").trim()).filter((id) => id.length > 0));
  const spareManuals = data.known_manuals.filter((m) => {
    const id = (m.tech_id ?? "").trim();
    return id.length > 0 && !slottedIds.has(id);
  }) as readonly CongPhapExtendedDto[];

  const applySlot = async (slotKey: string, techId: string | null, confirmed = false): Promise<void> => {
    if (!canMutate || locked || busy) return;
    const targetPersonId = data.person_id;
    const reqSeq = ++reqSeqRef.current;
    setBusy(true);
    setStatus(null);
    const cmd = confirmed
      ? buildConfirmCongPhapSlotCommand(slotKey, techId)
      : ({ kind: "set_cong_phap_slot", slot: slotKey, tech_id: techId } as const);
    const res = await dispatchWindowCommand(cmd);
    if (activePersonRef.current !== targetPersonId || reqSeq !== reqSeqRef.current) return;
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
    }
  };

  const activeChooserObj = chooserSlot !== null ? slots.find((s) => s.slot === chooserSlot) ?? null : null;
  const chooserRows =
    activeChooserObj !== null
      ? collectCongPhapChooserRows(
          data,
          activeChooserObj.slot,
          isCongPhapSlotFilled(activeChooserObj) ? activeChooserObj.tech_id : null,
          catalog,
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

      <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums", lineHeight: 1.15 }}>
        <img src="/assets/icons/hud/res_cultivation.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
        {mainName !== null && mainSlot !== null ? (
          <span data-testid="cong-phap-main-speed-line">
            {trChar(lang, "Speed factor:", "Hệ số tốc độ:", "修炼倍率：")}{" "}
            <strong>{mainName}</strong>{" "}
            <span style={{ color: "var(--ttd-ink-muted)" }}>
              ({trChar(lang, "layer", "tầng", "层")} {Math.max(1, mainSlot.layer)}/{mainMaxLayers})
            </span>{" "}
            = <strong>×{speedFactor.toFixed(2)}</strong>
            {mainWire?.beyondRealm && (
              <span
                data-testid="cong-phap-main-beyond-realm"
                style={{ marginLeft: 6, color: "var(--ttd-delta-neg)", fontSize: "var(--ttd-text-xs)", fontWeight: 700 }}
              >
                · {trChar(lang, "Beyond manual tier (penalized)", "Vượt tầng công pháp (bị phạt)", "超出功法品阶（效率衰减）")}
              </span>
            )}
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

      <div style={{ display: "grid", gridTemplateColumns: `repeat(${slotCols}, minmax(0, 1fr))`, gap: 5 }}>
        {slots.map((rawSlot) => {
          const slot = rawSlot as CongPhapExtendedDto;
          const hasManual = isCongPhapSlotFilled(slot);
          const isChooserOpen = chooserSlot === slot.slot;
          const maxLayers = hasManual ? resolveCongPhapMaxLayers(slot, catalog) : 6;
          const progress = hasManual ? buildCongPhapProgressSummary(slot, maxLayers, data.realm_index, catalog, lang) : null;
          const wire = hasManual ? resolveCongPhapSlotWireMetrics(slot) : null;
          const usable = !hasManual || (typeof slot.usable === "boolean" ? slot.usable : isManualUsableForCharacter(slot.elements, data));
          const label = hasManual
            ? slot.name.trim() || humanizeSlug(slot.tech_id ?? "")
            : trChar(lang, "Empty", "Trống", "空槽");
          const slotTitle = formatCongPhapSlotLabel(slot.slot, lang);
          const tipKey = hasManual ? `manual:${slot.tech_id ?? slot.slot}` : `ui:char:cp:${slot.slot}`;
          const lore = slot.lore ?? (slot.tech_id ? catalog?.get(slot.tech_id)?.lore : null) ?? null;
          const tipBody = hasManual
            ? [
                progress?.fullLine ?? `L${Math.max(1, slot.layer)}/${maxLayers}`,
                wire?.manualSpeedFactor !== null && wire !== null
                  ? `${trChar(lang, "Speed", "Tốc độ", "倍率")} ×${formatNum(wire.manualSpeedFactor, 2)}`
                  : "",
                wire?.harmonyMult !== null && wire !== null
                  ? `${trChar(lang, "Harmony", "Tương sinh", "五行和合")} ×${formatNum(wire.harmonyMult, 2)}`
                  : "",
                wire?.beyondRealm
                  ? trChar(lang, "Beyond manual tier — realm exceeds manual cap.", "Vượt tầng công pháp — cảnh giới cao hơn giới hạn.", "超出功法品阶上限，修炼速率衰减。")
                  : "",
                slot.elements.length > 0 ? slot.elements.join(", ") : "",
                !usable ? formatCongPhapDisableReason("unusable", lang) : "",
                lore ?? "",
              ].filter((s) => s.length > 0).join(" · ")
            : trChar(lang, "Empty cultivation manual slot.", "Ô công pháp đang trống.", "空置功法槽位。");
          const harmonyBadgeText = formatCongPhapHarmonyBadge(wire, lang);
          return (
            <div key={slot.slot} style={{ display: "flex", flexDirection: "column", gap: 2, minWidth: 0 }}>
              <div
                tabIndex={0}
                data-testid={`overview-cong-phap-slot-${slot.slot}`}
                style={charCongPhapCardStyle(isChooserOpen)}
                {...createTooltipTriggerProps({
                  entityKey: tipKey,
                  inlineFallback: buildInlineTooltip(tipKey, label, tipBody, slotTitle),
                })}
              >
                <div style={{ display: "flex", alignItems: "center", justifyContent: hasManual ? "space-between" : "center", width: "100%", gap: 4, lineHeight: 1.1 }}>
                  <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
                    {slotTitle}
                  </span>
                  {hasManual && (
                    <span
                      data-testid={`overview-cong-phap-layer-${slot.slot}`}
                      style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}
                    >
                      L{Math.max(1, slot.layer)}/{maxLayers}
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
                    color: !usable ? "var(--ttd-delta-neg)" : hasManual ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)",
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
                {hasManual && (wire?.beyondRealm || harmonyBadgeText !== null || !usable || progress?.shortBadge) && (
                  <div style={{ display: "flex", flexWrap: "wrap", justifyContent: "center", gap: "1px 4px", maxWidth: "100%" }}>
                    {!usable && (
                      <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)", fontWeight: 700 }}>
                        {trChar(lang, "Unusable root", "Linh căn kỵ", "灵根不符")}
                      </span>
                    )}
                    {wire?.beyondRealm && (
                      <span
                        data-testid={`cong-phap-beyond-realm-${slot.slot}`}
                        style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)", fontWeight: 700 }}
                      >
                        {trChar(lang, "Beyond realm", "Vượt cảnh", "超境")}
                      </span>
                    )}
                    {harmonyBadgeText !== null && (
                      <span
                        data-testid={`cong-phap-harmony-${slot.slot}`}
                        style={{
                          fontSize: "var(--ttd-text-xs)",
                          fontWeight: 700,
                          color:
                            wire?.harmonyTone === "pos"
                              ? "var(--ttd-delta-pos)"
                              : wire?.harmonyTone === "neg"
                                ? "var(--ttd-delta-neg)"
                                : "var(--ttd-ink-muted)",
                        }}
                      >
                        {harmonyBadgeText}
                      </span>
                    )}
                    {usable && !wire?.beyondRealm && harmonyBadgeText === null && progress?.shortBadge && (
                      <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
                        {progress.shortBadge}
                      </span>
                    )}
                  </div>
                )}
              </div>
              {canMutate && (
                <button
                  type="button"
                  className={isChooserOpen ? "ttd-wood-btn" : "ttd-btn ttd-btn-compact"}
                  disabled={locked || busy}
                  data-testid={`btn-change-cong-phap-${slot.slot}`}
                  style={{ width: "100%", minHeight: 32, paddingTop: 2, paddingBottom: 2, lineHeight: 1.25 }}
                  onClick={() => setChooserSlot(isChooserOpen ? null : slot.slot)}
                >
                  {trChar(lang, "Change", "Đổi", "更换")}
                </button>
              )}
            </div>
          );
        })}
      </div>

      {canMutate && activeChooserObj !== null && (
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
          <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            {isCongPhapSlotFilled(activeChooserObj) && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy || locked}
                style={{ alignSelf: "flex-start" }}
                onClick={() => void applySlot(activeChooserObj.slot, null)}
              >
                {trChar(lang, "Clear slot", "Tháo ô", "卸下")}
              </button>
            )}
            {chooserRows.map((opt) => {
              const reasonText = formatCongPhapDisableReason(opt.disableReason, lang);
              const isRowDisabled = busy || locked || opt.disableReason !== null;
              const tipBody = [
                `L${Math.max(1, opt.layer)}/${opt.maxLayers}`,
                reasonText,
                opt.lore ?? "",
              ].filter((s) => s.length > 0).join(" · ");
              return (
                <span
                  key={opt.id}
                  style={{ display: "flex", width: "100%" }}
                  {...createTooltipTriggerProps<HTMLSpanElement>({
                    entityKey: `manual:${opt.id}`,
                    inlineFallback: buildInlineTooltip(`manual:${opt.id}`, opt.name, tipBody),
                  })}
                >
                  <button
                    type="button"
                    className={opt.disableReason === null ? "ttd-wood-btn" : "ttd-btn ttd-btn-compact"}
                    disabled={isRowDisabled}
                    data-testid={`cong-phap-chooser-opt-${opt.id}`}
                    data-disable-reason={opt.disableReason ?? "eligible"}
                    style={{ width: "100%", justifyContent: "space-between", textAlign: "left" }}
                    onClick={() => void applySlot(activeChooserObj.slot, opt.id)}
                  >
                    <span>{opt.label}</span>
                    {reasonText.length > 0 && (
                      <span style={{ fontSize: "var(--ttd-text-xs)", color: opt.disableReason === "unusable" ? "var(--ttd-delta-neg)" : "var(--ttd-ink-muted)" }}>
                        — {reasonText}
                      </span>
                    )}
                  </button>
                </span>
              );
            })}
            {chooserRows.length === 0 && (
              <span style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
                {trChar(lang, "No manuals learned fit this slot.", "Chưa học công pháp nào phù hợp ô này.", "尚未习得适配此槽的功法。")}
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
          spareManuals.map((m) => {
            const maxL = resolveCongPhapMaxLayers(m, catalog);
            const usable = typeof m.usable === "boolean" ? m.usable : isManualUsableForCharacter(m.elements, data);
            const prog = buildCongPhapProgressSummary(m, maxL, data.realm_index, catalog, lang);
            const lore = m.lore ?? (m.tech_id ? catalog?.get(m.tech_id)?.lore : null) ?? null;
            return (
              <div
                key={m.tech_id ?? m.name}
                tabIndex={0}
                style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}
                {...createTooltipTriggerProps({
                  entityKey: `manual:${m.tech_id ?? m.name}`,
                  inlineFallback: buildInlineTooltip(
                    `manual:${m.tech_id ?? m.name}`,
                    m.name.trim() || humanizeSlug(m.tech_id ?? ""),
                    [prog.fullLine, !usable ? formatCongPhapDisableReason("unusable", lang) : "", lore ?? ""].filter((s) => s.length > 0).join(" · "),
                  ),
                })}
              >
                <span style={{ width: 24, height: 24, flexShrink: 0, borderRadius: 2, border: "1px solid var(--ttd-brass-dim)", backgroundColor: "var(--ttd-meter-trough)", overflow: "hidden" }}>
                  <TechniqueSlotIcon slot={m} size={24} />
                </span>
                <span style={{ color: usable ? "var(--ttd-ink-dark)" : "var(--ttd-delta-neg)", fontWeight: 600 }}>
                  {m.name.trim() || humanizeSlug(m.tech_id ?? "")}
                </span>
                <span style={{ color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>{prog.fullLine}</span>
                {!usable && (
                  <span style={{ color: "var(--ttd-delta-neg)", fontSize: "var(--ttd-text-xs)", fontWeight: 600 }}>
                    — {formatCongPhapDisableReason("unusable", lang)}
                  </span>
                )}
              </div>
            );
          })
        )}
      </div>
    </section>
  );
}
