/**
 * Inline Formation Preview/Editor, Dual Foreseen/Ambush Preset Switcher, 4 Price Tiles,
 * Talisman Pouch sub-row, and Collapsible Guard/Phù Bảo Inspector for `CharacterCombatTab`
 * mirroring v1 `character_window.gd:4981-6522`.
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`, zero raw `checkmarks`.
 */

import { useRef, useState } from "react";
import type { CharacterView, FormationBoardView, TalismanDetailView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  dispatchWindowCommand,
  formatNum,
  formatUserCommandError,
  useWindowQuery,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { canMutatePlayerCharacter, floorDisplayInt, useContainerWidth } from "./character_display_helpers.js";
import { iconSocketStyle, openFormationBoard, trChar } from "./character_helpers.js";
import { CHAR_INSET_STYLE, CHAR_SUBHEAD_STYLE, CHAR_TILE_STYLE, charGaugeTroughStyle } from "./character_styles.js";
import { isFormationLaid, nextLayMode, resolveCombatTalismanCap } from "./combat_loadout_wire.js";
import { BrassDivider } from "./CharacterPortraitFrame.js";
import { CharacterFormationPreviewSvg } from "./CharacterFormationPreviewSvg.js";
import { CharacterGuardInspector, PhuBaoChargePips } from "./CharacterGuardInspector.js";

export type CombatPresetSlot = "foreseen" | "ambush";

export interface CharacterCombatFormationSectionProps {
  readonly data: CharacterView;
  readonly lang: UiLang;
  readonly locked: boolean;
  readonly observerMode?: boolean;
}

/** Inline Formation editor, preset switcher, 4 price tiles, Talisman Pouch, and Guard Inspector. */
export function CharacterCombatFormationSection({
  data,
  lang,
  locked,
  observerMode = false,
}: CharacterCombatFormationSectionProps) {
  const canMutate = canMutatePlayerCharacter(data, observerMode);
  const sectionRef = useRef<HTMLElement | null>(null);
  const containerWidth = useContainerWidth(sectionRef);
  const [preset, setPreset] = useState<CombatPresetSlot>("foreseen");
  const [selectedSlot, setSelectedSlot] = useState(0);
  const [chosenArtId, setChosenArtId] = useState("");
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);
  const isStackedEditor = containerWidth > 0 && containerWidth < 560;
  const priceCols = containerWidth > 0 && containerWidth < 640 ? 2 : 4;

  const boardQuery = useWindowQuery<FormationBoardView & { readonly kind: "formation_board" }>(
    `char_combat_board:${data.person_id}:${preset}`,
    { kind: "formation_board", person_id: data.person_id, preset_slot: preset },
    true,
  );
  const talismanQuery = useWindowQuery<TalismanDetailView & { readonly kind: "talisman_detail" }>(
    `char_combat_talismans:${data.person_id}`,
    { kind: "talisman_detail" },
    canMutate,
  );

  const board = boardQuery.data;
  const isAmbush = preset === "ambush";
  const layOn = !isAmbush && isFormationLaid(board?.lay_mode);
  const activeFuel = isAmbush ? 0 : Math.max(0, Math.round(board?.stone_fuel_cost ?? 0));
  const stones = floorDisplayInt(data.balance_lt);
  const fuelShort = !isAmbush && activeFuel > stones;
  const fuelShare = isAmbush || activeFuel <= 0 ? 100 : Math.min(100, Math.round((stones / activeFuel) * 100));
  const qiReservePct = Math.round((board?.qi_reserve_share ?? 0) * 100);

  const allTalismans = talismanQuery.data?.talismans ?? [];
  const slottedCombat = allTalismans.filter((t) => t.slotted && !t.is_phu_bao && t.use_kind === "combat");
  const slottedPhuBao = allTalismans.find((t) => t.slotted && t.is_phu_bao) ?? null;
  const spareCombat = allTalismans.filter((t) => !t.slotted && !t.reserved && !t.consigned && (t.is_phu_bao || t.use_kind === "combat"));

  const talismanCap = resolveCombatTalismanCap(data);
  // Only a server cap can refuse up front; an estimated one leaves the refusal to the server.
  const pouchFull = talismanCap.authoritative && slottedCombat.length >= talismanCap.cap;
  const pouchCount = `${slottedCombat.length}/${talismanCap.cap}`;

  const runCmd = async (
    cmd: Parameters<typeof dispatchWindowCommand>[0],
  ): Promise<void> => {
    if (locked || busy || !canMutate) return;
    setBusy(true);
    setStatus(null);
    const res = await dispatchWindowCommand(cmd);
    setBusy(false);
    setStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
  };

  const activeSlots = board?.slots ?? [];
  const safeSlotIdx = activeSlots.length > 0 ? Math.min(activeSlots.length - 1, Math.max(0, selectedSlot)) : 0;
  const currentSlot = activeSlots.find((s) => s.slot_index === safeSlotIdx) ?? activeSlots[0] ?? null;
  const effectiveArtId = chosenArtId || board?.art_pool[0]?.art_id || "";

  return (
    <section ref={sectionRef} style={CHAR_INSET_STYLE} data-testid="char-combat-formation-section">
      <div style={CHAR_SUBHEAD_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
          <img src="/assets/icons/symbols/sym_formation.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
          {trChar(lang, "FORMATION & TALISMAN LOADOUT", "TRẬN ĐỒ & TÚI PHÙ CHIẾN ĐẤU", "阵盘与符箓配置")}
        </span>
        <span
          style={{ display: "inline-flex" }}
          {...(!canMutate
            ? createTooltipTriggerProps<HTMLSpanElement>({
                entityKey: "ui:char:formation:disabled",
                inlineFallback: buildInlineTooltip(
                  "ui:char:formation:disabled",
                  trChar(lang, "Formation Board", "Trận Đồ", "阵盘"),
                  trChar(lang, "Open your own character sheet to edit formation.", "Mở hồ sơ của bạn để chỉnh trận đồ.", "请打开本人档案编辑阵盘。"),
                ),
              })
            : {})}
        >
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={!canMutate}
            data-testid="btn-character-formation"
            onClick={() => openFormationBoard()}
          >
            {trChar(lang, "Formation Board", "Trận Đồ", "阵盘")} ({data.formation.slotted_arts})
          </button>
        </span>
      </div>
      <BrassDivider />

      {/* Dual Foreseen / Ambush (Blind) Preset Switcher + Preset Notices */}
      <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
        <div style={{ display: "flex", gap: 4 }} role="tablist" aria-label="Formation presets">
          <button
            type="button"
            role="tab"
            aria-selected={preset === "foreseen"}
            className={`ttd-btn ttd-btn-compact ${preset === "foreseen" ? "ttd-btn-active" : ""}`}
            style={{ minHeight: 32 }}
            data-testid="char-combat-preset-foreseen"
            onClick={() => setPreset("foreseen")}
          >
            {trChar(lang, "Foreseen Fight", "Trận Định Trước", "预知之战")}
          </button>
          <button
            type="button"
            role="tab"
            aria-selected={preset === "ambush"}
            className={`ttd-btn ttd-btn-compact ${preset === "ambush" ? "ttd-btn-active" : ""}`}
            style={{ minHeight: 32 }}
            data-testid="char-combat-preset-ambush"
            onClick={() => setPreset("ambush")}
          >
            {trChar(lang, "Ambush (Blind)", "Phục Kích (Bất Ngờ)", "遭遇 / 伏击")}
          </button>
        </div>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }} data-testid="char-preset-notice">
          {isAmbush
            ? trChar(
                lang,
                "Ambush / Blind fights are always carried (70% / 50% strength, 0 LT fuel).",
                "Trận bất ngờ luôn mang trận theo người (70% / 50% uy lực, 0 LT nhiên liệu).",
                "突发遭遇战仅随身携阵（70% / 50% 威力，消耗 0 灵石）。",
              )
            : trChar(
                lang,
                "Foreseen fights can lay the full array at 100% strength by burning Spirit Stone fuel.",
                "Trận định trước có thể bố trận 100% uy lực bằng Linh thạch.",
                "预知之战可消耗灵石布阵，发挥 100% 阵法威力。",
              )}
        </span>
      </div>

      {status !== null && (
        <div style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={status.ok ? "status" : "alert"}>
          {status.ok ? status.message : formatUserCommandError(status, lang)}
        </div>
      )}

      {/* Embedded Compact Formation Preview + Inline Quick Editor */}
      <div
        style={{ display: "grid", gridTemplateColumns: isStackedEditor ? "minmax(0, 1fr)" : "minmax(0, 1.05fr) minmax(0, 0.95fr)", gap: 8, alignItems: "stretch" }}
        data-testid="char-inline-formation-editor"
      >
        <CharacterFormationPreviewSvg
          diagramName={data.formation.diagram_name}
          slots={activeSlots}
          selectedSlotIndex={safeSlotIdx}
          lang={lang}
          onSelectSlot={setSelectedSlot}
        />

        {/* Inline Diagram + Slot Assignment controls */}
        <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 6, padding: "6px 8px" }}>
          <label style={{ display: "flex", flexDirection: "column", gap: 2, width: "100%", fontSize: "var(--ttd-text-xs)" }}>
            <span style={{ fontWeight: 700 }}>{trChar(lang, "Active Diagram", "Trận Đồ Áp Dụng", "当前阵图")}</span>
            <select
              className="ttd-input"
              disabled={!canMutate || locked || busy || board === null}
              value={board?.active_diagram_id ?? ""}
              data-testid="select-char-inline-diagram"
              onChange={(ev) => {
                const diagramId = ev.currentTarget.value;
                if (diagramId.length > 0) {
                  void runCmd({ kind: "set_diagram", preset_slot: preset, diagram_id: diagramId });
                }
              }}
              style={{ fontSize: "var(--ttd-text-xs)" }}
            >
              {(board?.diagrams ?? []).filter((d) => d.unlocked).map((d) => (
                <option key={d.id} value={d.id}>
                  {d.name} (G{d.grade} · {d.slot_count}s)
                </option>
              ))}
              {board === null && <option value="">{data.formation.diagram_name}</option>}
            </select>
          </label>

          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {trChar(lang, `Selected Slot ${safeSlotIdx + 1}:`, `Đang chọn Ô ${safeSlotIdx + 1}:`, `当前阵眼 ${safeSlotIdx + 1}：`)}
            {" "}
            <strong style={{ color: "var(--ttd-ink-dark)" }}>
              {currentSlot?.art_name ?? trChar(lang, "(empty)", "(trống)", "（空）")}
            </strong>
          </div>

          {canMutate && (
            <div style={{ display: "flex", flexDirection: "column", gap: 4, width: "100%" }}>
              <select
                className="ttd-input"
                disabled={locked || busy || (board?.art_pool.length ?? 0) === 0}
                value={effectiveArtId}
                data-testid="select-char-inline-art"
                onChange={(ev) => setChosenArtId(ev.currentTarget.value)}
                style={{ fontSize: "var(--ttd-text-xs)" }}
              >
                {(board?.art_pool ?? []).map((a) => (
                  <option key={a.art_id} value={a.art_id}>{a.name} ({a.cooldown_s.toFixed(1)}s)</option>
                ))}
                {(board?.art_pool.length ?? 0) === 0 && (
                  <option value="">{trChar(lang, "No slottable arts", "Chưa có pháp thuật", "暂无可嵌术法")}</option>
                )}
              </select>
              <div style={{ display: "flex", gap: 4 }}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={locked || busy || effectiveArtId.length === 0}
                  data-testid="btn-char-inline-place-art"
                  onClick={() =>
                    void runCmd({
                      kind: "place_diagram_art",
                      preset_slot: preset,
                      slot_index: safeSlotIdx,
                      art_id: effectiveArtId,
                      condition: currentSlot?.condition ?? null,
                    })
                  }
                >
                  {trChar(lang, "Assign Slot", "Gắn vào ô", "嵌入阵眼")}
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={locked || busy || currentSlot?.art_id == null}
                  onClick={() =>
                    void runCmd({
                      kind: "place_diagram_art",
                      preset_slot: preset,
                      slot_index: safeSlotIdx,
                      art_id: null,
                      condition: null,
                    })
                  }
                >
                  {trChar(lang, "Clear", "Tháo", "清空")}
                </button>
              </div>
            </div>
          )}
        </div>
      </div>

      {/* 4 Price Tiles: Lay Fuel, Linh Lực Reserved, Strength, Lay When Foreseen */}
      <div
        data-testid="char-formation-prices"
        style={{ display: "grid", gridTemplateColumns: `repeat(${priceCols}, minmax(0, 1fr))`, gap: 6 }}
      >
        {/* Tile 1: Lay Fuel */}
        <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 3, padding: "6px 7px" }} data-testid="price-tile-lay-fuel">
          <div style={{ display: "flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-muted)" }}>
            <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
            {trChar(lang, "Lay Fuel", "Nhiên Liệu Bố Trận", "布阵消耗")}
          </div>
          <strong style={{ fontSize: "var(--ttd-text-small)", fontVariantNumeric: "tabular-nums" }}>
            {isAmbush ? "0 LT" : `${formatNum(activeFuel, 0)} / ${formatNum(stones, 0)} LT`}
          </strong>
          <div style={charGaugeTroughStyle(7)}>
            <div
              style={{
                width: `${fuelShare}%`,
                height: "100%",
                backgroundColor: fuelShort ? "var(--ttd-delta-neg)" : "var(--ttd-delta-pos)",
              }}
            />
          </div>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: fuelShort ? "var(--ttd-delta-neg)" : "var(--ttd-ink-muted)" }}>
            {isAmbush
              ? trChar(lang, "Ambush never burns fuel", "Phục kích không tốn LT", "伏击不耗灵石")
              : fuelShort
                ? trChar(lang, "Short — carried at 70%", "Thiếu LT — mang ở 70%", "灵石不足——按70%随身")
                : trChar(lang, "Burnt on foreseen fight", "Tiêu hao khi bố trận", "预知战开场消耗")}
          </span>
        </div>

        {/* Tile 2: Linh Lực Reserved */}
        <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 3, padding: "6px 7px" }} data-testid="price-tile-qi-reserved">
          <div style={{ display: "flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-muted)" }}>
            <img src="/assets/icons/symbols/sym_qi.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
            {trChar(lang, "Linh Lực Reserved", "Linh Lực Dự Trữ", "灵力预留")}
          </div>
          <strong style={{ fontSize: "var(--ttd-text-small)", fontVariantNumeric: "tabular-nums" }}>
            {qiReservePct}%
          </strong>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {trChar(lang, "Cap 90% with wards", "Trần 90% cùng hộ thuẫn", "含护盾上限 90%")}
          </span>
        </div>

        {/* Tile 3: Strength */}
        <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 3, padding: "6px 7px" }} data-testid="price-tile-strength">
          <div style={{ display: "flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-muted)" }}>
            <img src="/assets/icons/hud/res_rating.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
            {trChar(lang, "Strength", "Uy Lực Trận", "阵法威力")}
          </div>
          <strong style={{ fontSize: "var(--ttd-text-small)" }}>
            {isAmbush
              ? trChar(lang, "70% Carried / 50% Blind", "70% Mang / 50% Mù", "70% 随身 / 50% 仓促")
              : layOn
                ? trChar(lang, "100% Laid", "100% Bố Trận", "100% 布阵")
                : trChar(lang, "70% Carried", "70% Mang Theo", "70% 随身")}
          </strong>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {isAmbush
              ? trChar(lang, "Always carried, never laid", "Luôn mang, không bố trận", "遭遇战永不布阵")
              : trChar(lang, "Carried 70% · Blind 50%", "Mang 70% · Mù 50%", "随身 70% · 仓促 50%")}
          </span>
        </div>

        {/* Tile 4: Lay When Foreseen Toggle */}
        <span
          style={{ display: "flex" }}
          {...createTooltipTriggerProps<HTMLSpanElement>({
            entityKey: "ui:char:formation:lay_toggle",
            inlineFallback: buildInlineTooltip(
              "ui:char:formation:lay_toggle",
              isAmbush
                ? trChar(lang, "Ambush (Blind) Mode", "Chế Độ Phục Kích", "遭遇伏击模式")
                : trChar(lang, "Lay When Foreseen", "Bố Trận Khi Biết Trước", "预知战布阵"),
              isAmbush
                ? trChar(lang, "Surprise encounters never allow laying a formation.", "Trận bất ngờ không thể bố trận trước.", "突发遭遇战无法提前布阵。")
                : trChar(lang, "Toggle between 100% laid array (burns fuel) and 70% carried array (0 LT).", "Chuyển đổi giữa bố trận 100% (tốn LT) và mang theo 70% (0 LT).", "在 100% 布阵（耗灵石）与 70% 随身（0 消耗）间切换。"),
            ),
          })}
        >
          <button
            type="button"
            disabled={!canMutate || locked || busy || isAmbush}
            data-testid="btn-lay-when-foreseen"
            aria-pressed={layOn}
            onClick={() =>
              void runCmd({
                kind: "set_diagram_lay",
                preset_slot: preset,
                lay_mode: nextLayMode(layOn),
              })
            }
            style={{
              ...CHAR_TILE_STYLE,
              width: "100%",
              fontFamily: "inherit",
              flexDirection: "column",
              gap: 3,
              padding: "6px 7px",
              cursor: !canMutate || isAmbush ? "not-allowed" : "pointer",
              borderColor: layOn ? "var(--ttd-brass-bright)" : "var(--ttd-sepia-line)",
              textAlign: "left",
            }}
          >
            <div style={{ display: "flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-muted)" }}>
              <img src="/assets/icons/symbols/sym_formation.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
              {isAmbush
                ? trChar(lang, "Ambush Mode", "Chế Độ Phục Kích", "伏击模式")
                : trChar(lang, "Lay When Foreseen", "Bố Trận Định Trước", "预知战布阵")}
            </div>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: layOn ? "var(--ttd-delta-pos)" : "var(--ttd-ink-dark)" }}>
              {isAmbush
                ? trChar(lang, "Carried · 0 LT", "Mang theo · 0 LT", "随身 · 0 灵石")
                : layOn
                  ? trChar(lang, "ON (100% Laid)", "BẬT (100% Bố trận)", "开（100% 布阵）")
                  : trChar(lang, "OFF (70% Carried)", "TẮT (70% Mang)", "关（70% 随身）")}
            </strong>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {isAmbush
                ? trChar(lang, "Locked in surprise fights", "Khóa khi bị tập kích", "遭遇战锁定")
                : trChar(lang, "Click to toggle", "Nhấn để chuyển", "点击切换")}
            </span>
          </button>
        </span>
      </div>

      {/* Dedicated Talisman Pouch Sub-Row */}
      {canMutate && (
        <div
          data-testid="char-talisman-pouch"
          style={{
            display: "flex",
            flexDirection: "column",
            gap: 5,
            padding: "7px 9px",
            borderRadius: 3,
            border: "1px solid var(--ttd-brass-line)",
            backgroundColor: "var(--ttd-lacquer-deep)",
            color: "var(--ttd-gold-text)",
          }}
        >
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontSize: "var(--ttd-text-xs)" }}>
            <strong style={{ color: "var(--ttd-brass-bright)" }}>
              {trChar(lang, "TALISMAN POUCH (OUTSIDE FORMATION)", "TÚI PHÙ (NGOÀI TRẬN ĐỒ)", "斗法符囊（阵外专槽）")}
            </strong>
            <span data-testid="char-talisman-cap">
              {trChar(lang, `Combat ${pouchCount} · Phù Bảo ${slottedPhuBao ? "1/1" : "0/1"}`, `Chiến phù ${pouchCount} · Phù Bảo ${slottedPhuBao ? "1/1" : "0/1"}`, `战斗符 ${pouchCount} · 符宝 ${slottedPhuBao ? "1/1" : "0/1"}`)}
            </span>
          </div>

          <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }}>
            {slottedCombat.map((t) => (
              <div
                key={t.item_id}
                style={{
                  display: "inline-flex",
                  alignItems: "center",
                  gap: 6,
                  padding: "3px 7px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-brass-line)",
                  backgroundColor: "var(--ttd-lacquer-elevated)",
                  fontSize: "var(--ttd-text-xs)",
                }}
              >
                <span style={iconSocketStyle(18)}>
                  <img src="/assets/icons/symbols/sym_talisman.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                </span>
                <span>{t.name} (×{Math.max(1, t.qty)})</span>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={locked || busy}
                  onClick={() => void runCmd({ kind: "talisman_op", op: "unslot_talisman", pattern_id: null, item_id: t.item_id, slot_index: t.slot_index ?? null, flag: false })}
                >
                  {trChar(lang, "Unslot", "Tháo", "卸下")}
                </button>
              </div>
            ))}
            {slottedPhuBao !== null && (
              <div
                style={{
                  display: "inline-flex",
                  alignItems: "center",
                  gap: 6,
                  padding: "3px 7px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-brass-bright)",
                  backgroundColor: "var(--ttd-lacquer-elevated)",
                  fontSize: "var(--ttd-text-xs)",
                }}
              >
                <span style={iconSocketStyle(18)}>
                  <img src="/assets/icons/items/talisman_phu_bao.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                </span>
                <strong>{slottedPhuBao.name}</strong>
                <PhuBaoChargePips charges={slottedPhuBao.charges} maxCharges={Math.max(1, slottedPhuBao.max_charges)} />
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={locked || busy}
                  onClick={() => void runCmd({ kind: "talisman_op", op: "unslot_talisman", pattern_id: null, item_id: slottedPhuBao.item_id, slot_index: null, flag: true })}
                >
                  {trChar(lang, "Unslot", "Tháo", "卸下")}
                </button>
              </div>
            )}
            {slottedCombat.length === 0 && slottedPhuBao === null && (
              <span style={{ fontSize: "var(--ttd-text-xs)", opacity: 0.78 }}>
                {trChar(lang, "No combat talismans or Phù Bảo slotted yet.", "Chưa khảm chiến phù hay Phù Bảo nào.", "尚未装配战斗符或符宝。")}
              </span>
            )}
          </div>

          {spareCombat.length > 0 && (
            <div style={{ display: "flex", flexWrap: "wrap", gap: 4, paddingTop: 3, borderTop: "1px solid var(--ttd-brass-dim)" }}>
              {spareCombat.slice(0, 6).map((t) => (
                <button
                  key={t.item_id}
                  type="button"
                  className="ttd-wood-btn"
                  disabled={locked || busy || (pouchFull && !t.is_phu_bao)}
                  data-testid={`btn-slot-talisman-${t.item_id}`}
                  onClick={() => void runCmd({
                    kind: "craft_action",
                    action: "slot_talisman",
                    recipe_id: t.is_phu_bao ? "phu_bao" : (t.template_id ?? t.item_id),
                    qty: 1,
                    target_item_id: t.item_id,
                  })}
                  style={{ fontSize: "var(--ttd-text-xs)", padding: "2px 6px" }}
                >
                  + {t.name} {t.is_phu_bao ? "(Phù Bảo)" : `(×${Math.max(1, t.qty)})`}
                </button>
              ))}
            </div>
          )}
        </div>
      )}

      {/* Collapsible Guard / Phù Bảo Inspector */}
      {canMutate && (
        <CharacterGuardInspector
          slottedCombat={slottedCombat}
          slottedPhuBao={slottedPhuBao}
          blindAutoArm={talismanQuery.data?.phu_bao_blind_auto_arm ?? true}
          realmIndex={data.realm_index}
          lang={lang}
          locked={locked}
        />
      )}
    </section>
  );
}
