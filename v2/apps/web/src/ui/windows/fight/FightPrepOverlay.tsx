/**
 * Two-column Pre-Fight Prep Overlay inside `FightScreen` (`src/ui/fight/fight_screen.gd:1959-2199`).
 *
 * Left column: Enemy Intel, Odds Preview, Formation Presets, Companion Selection.
 * Right column: Pure-Arena Rule Banner (when active) OR Offense/Defense Prep Talismans,
 * Phù Bảo Safety Latch (`SAFE` ↔ `ARMED`), Combat Belt Pills, and Dao Prep Choices.
 * Footer: `Cancel` + `Begin Fight`.
 */

import { useEffect, useRef, useState } from "react";
import type {
  BeastsDetailView,
  FightPlaybackView,
  FormationBoardView,
  ItemCardDto,
  TalismanDetailView,
  TalismanItemDto,
} from "@ttd/bridge-types";
import type { PortGameClient } from "../../../client/port_protocol.js";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { FormationPrepChoicesSection } from "./FormationPrepChoicesSection.js";
import {
  COMBAT_JIAN_ICON,
  elementIconUrl,
  prettySlug,
  realmIconUrl,
  realmLabel,
} from "./fight_dashboard_data.js";
import { trFight } from "./fight_l10n.js";
import {
  PRESETS,
  filterPrepTalismans,
  formatPresetLabel,
  loadTalismanUseMap,
} from "./formation_board_helpers.js";
import {
  buildSetCombatBeltPillCommand,
  filterCombatBeltPills,
} from "./formation_prep_helpers.js";
import { buildSetFightPrepCommand, hydratePrepTalismanId } from "./formation_prep_logic.js";
import { fetchFormationBoardLive, postFightWire } from "./game_data_loader.js";

export interface FightPrepOverlayProps {
  readonly client: PortGameClient | null;
  readonly playback: FightPlaybackView | null;
  readonly formationView: FormationBoardView | null;
  readonly pureArena?: boolean;
  readonly situation?: "foreseen" | "ambush" | "practice";
  readonly disabled?: boolean;
  readonly lang: SupportedUiLocale;
  readonly onClose: () => void;
  readonly onOpenFormationEditor: () => void;
  readonly onBeginFight: () => void;
  readonly onBoardUpdated?: (board: FormationBoardView) => void;
}

/** Pure odds estimate (`10%..92%`) from side A vs side B realm & HP caps for pre-fight preview. */
export function estimatePreFightOddsPct(playback: FightPlaybackView | null): number {
  if (playback === null) return 50;
  const aScore = playback.side_a.hp_max * (1 + playback.side_a.realm_index * 0.45) + playback.side_a.qi_max * 1.4;
  const bScore = playback.side_b.hp_max * (1 + playback.side_b.realm_index * 0.45) + playback.side_b.qi_max * 1.4;
  const ratio = aScore / Math.max(1, aScore + bScore);
  return Math.max(10, Math.min(92, Math.round(ratio * 100)));
}

/** Two-column Pre-Fight Prep Overlay mirroring v1 `open_fight_prep`. */
export function FightPrepOverlay({
  client,
  playback,
  formationView,
  pureArena: initialPureArena = false,
  situation = "foreseen",
  disabled = false,
  lang,
  onClose,
  onOpenFormationEditor,
  onBeginFight,
  onBoardUpdated,
}: FightPrepOverlayProps) {
  const [preset, setPreset] = useState<(typeof PRESETS)[number]>(
    situation === "ambush" ? "ambush" : situation === "foreseen" ? "foreseen" : "default",
  );
  const [board, setBoard] = useState<FormationBoardView | null>(formationView);
  const [talDetail, setTalDetail] = useState<TalismanDetailView | null>(null);
  const [beasts, setBeasts] = useState<BeastsDetailView | null>(null);
  const [beltPills, setBeltPills] = useState<readonly ItemCardDto[]>([]);
  const [useMap, setUseMap] = useState<ReadonlyMap<string, string>>(() => new Map());
  const [offensePrep, setOffensePrep] = useState("");
  const [defensePrep, setDefensePrep] = useState("");
  const [selectedBeltPill, setSelectedBeltPill] = useState("");
  const [pbArmed, setPbArmed] = useState(false);
  const [selectedCompIds, setSelectedCompIds] = useState<readonly string[]>([]);
  const [pureArena, setPureArena] = useState(initialPureArena);
  const [busy, setBusy] = useState(false);
  const [statusMsg, setStatusMsg] = useState<string | null>(null);

  const formationViewRef = useRef(formationView);
  formationViewRef.current = formationView;
  const onBoardUpdatedRef = useRef(onBoardUpdated);
  onBoardUpdatedRef.current = onBoardUpdated;

  useEffect(() => {
    let cancelled = false;
    if (client === null) return undefined;
    setBusy(true);
    void Promise.all([
      fetchFormationBoardLive(client, preset).catch(() => formationViewRef.current),
      postFightWire(client, { kind: "view", view: { kind: "talisman_detail" }, locale: lang }).catch(() => null),
      postFightWire(client, { kind: "view", view: { kind: "beasts_detail" }, locale: lang }).catch(() => null),
      postFightWire(client, { kind: "view", view: { kind: "inventory", filter: null, category: "pill", offset: 0, limit: 200 }, locale: lang }).catch(() => null),
      loadTalismanUseMap(),
    ]).then(([nextBoard, talRep, beastRep, pillRep, map]) => {
      if (cancelled) return;
      setUseMap(map);
      if (nextBoard) {
        setBoard(nextBoard);
        onBoardUpdatedRef.current?.(nextBoard);
      }
      if (talRep && talRep.kind === "talisman_detail") {
        setTalDetail(talRep);
        setPbArmed(!talRep.phu_bao_safety_latch);
        const held = talRep.talismans.filter((t) => t.charges > 0 && !t.is_phu_bao && !t.reserved && !t.consigned);
        setOffensePrep(hydratePrepTalismanId(nextBoard?.offense_talisman, filterPrepTalismans(held, map, "prep_offense", talRep.player_realm_index)));
        setDefensePrep(hydratePrepTalismanId(nextBoard?.defense_talisman, filterPrepTalismans(held, map, "prep_defense", talRep.player_realm_index)));
      }
      if (beastRep && beastRep.kind === "beasts_detail") {
        setBeasts(beastRep);
        setSelectedCompIds(beastRep.beasts.filter((b) => b.active_in_combat).map((b) => b.entity_id));
      }
      if (pillRep && pillRep.kind === "inventory") {
        setBeltPills(filterCombatBeltPills(pillRep.items));
        setSelectedBeltPill((nextBoard?.armed_belt_pills ?? [])[0] ?? "");
      }
      setBusy(false);
    });
    return () => { cancelled = true; };
  }, [client, lang, preset]);

  const runCmd = async (
    label: string,
    command: Parameters<typeof postFightWire>[1] extends infer R ? (R extends { kind: "command"; command: infer C } ? C : never) : never,
  ): Promise<void> => {
    if (client === null) {
      setStatusMsg(label);
      return;
    }
    setBusy(true);
    try {
      await postFightWire(client, { kind: "command", command, locale: lang });
      setStatusMsg(label);
    } finally {
      setBusy(false);
    }
  };

  const foe = playback?.side_b ?? null;
  const oddsPct = estimatePreFightOddsPct(playback);
  const heldRegular: readonly TalismanItemDto[] = (talDetail?.talismans ?? []).filter(
    (t) => t.charges > 0 && !t.is_phu_bao && !t.reserved && !t.consigned,
  );
  const offTals = filterPrepTalismans(heldRegular, useMap, "prep_offense", talDetail?.player_realm_index ?? null);
  const defTals = filterPrepTalismans(heldRegular, useMap, "prep_defense", talDetail?.player_realm_index ?? null);
  const slottedPb = (talDetail?.talismans ?? []).find((t) => t.is_phu_bao && !t.reserved && !t.consigned) ?? null;
  const pbOk = slottedPb !== null && slottedPb.charges > 0;
  const pbGap = pbOk && talDetail !== null ? Math.max(0, slottedPb.tier - talDetail.player_realm_index) : 0;

  const latchTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: "ui:fight:prep:pb-latch",
    inlineFallback: buildInlineTooltip(
      "ui:fight:prep:pb-latch",
      pbOk ? `${slottedPb.name} (${slottedPb.charges}/${Math.max(1, slottedPb.max_charges)})` : trFight(lang, "Phù Bảo Safety Latch", "Khóa An Toàn Phù Bảo", "符宝安全锁"),
      pbGap >= 1
        ? trFight(lang, `Realm gap +${pbGap}: requires windup channel & extra Qi.`, `Chênh cảnh giới +${pbGap}: cần tụ lực & thêm linh lực.`, `跨境 +${pbGap}：需蓄力引导并消耗额外灵力。`)
        : trFight(lang, "SAFE prevents spending a Phù Bảo charge automatically in this bout.", "AN TOÀN ngăn tự động tiêu hao lượt Phù Bảo trong trận này.", "安全锁开启时本场不会自动消耗符宝次数。"),
    ),
  });

  const isDisabled = disabled || busy;

  return (
    <div
      role="dialog"
      aria-modal="true"
      data-testid="fight-prep-overlay"
      style={{
        position: "absolute",
        inset: 0,
        zIndex: 42,
        backgroundColor: "var(--ttd-backdrop)",
        display: "flex",
        alignItems: "center",
        justifyContent: "center",
        padding: 16,
      }}
      onClick={onClose}
    >
      <div
        className="ttd-kit-frame-window"
        style={{
          width: "min(980px, 95vw)",
          maxHeight: "90vh",
          backgroundColor: "var(--ttd-lacquer-header)",
          border: "2px solid var(--ttd-brass-bright)",
          borderRadius: 4,
          display: "flex",
          flexDirection: "column",
          overflow: "hidden",
        }}
        onClick={(ev) => ev.stopPropagation()}
      >
        {/* Header */}
        <header
          style={{
            padding: "10px 14px",
            borderBottom: "2px solid var(--ttd-brass-bright)",
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 10,
            color: "var(--ttd-gold-tab)",
          }}
        >
          <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
            <img src={COMBAT_JIAN_ICON} alt="" aria-hidden="true" width={20} height={20} />
            <div>
              <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)" }}>
                {trFight(lang, `Fight Preparation (${prettySlug(situation)})`, `Chuẩn Bị Chiến Đấu (${prettySlug(situation)})`, `战前筹备（${prettySlug(situation)}）`)}
              </strong>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-text)" }}>
                {pureArena
                  ? trFight(lang, "Pure-Duel Arena Rules: consumables, talismans, Phù Bảo, and Dao prep disabled.", "Quy tắc Tỷ Thí Thuần Túy: khóa đan dược, phù lục, Phù Bảo và chuẩn bị Đạo.", "纯斗法演武规则：禁用丹药、符箓、符宝与道途筹备。")
                  : trFight(lang, "Configure formation preset, companions, prep talismans, and Phù Bảo safety latch before engaging.", "Thiết lập trận đồ, linh thú, phù chuẩn bị và khóa Phù Bảo trước khi khai chiến.", "开战前配置阵图预设、灵宠、备战符与符宝安全锁。")}
              </div>
            </div>
          </div>
          <div style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <button
              type="button"
              className={`ttd-btn ttd-btn-compact ${pureArena ? "ttd-btn-active" : ""}`}
              data-testid="btn-prep-pure-arena-toggle"
              onClick={() => setPureArena((v) => !v)}
            >
              {pureArena ? trFight(lang, "Pure Arena: ON", "Tỷ Thí Thuần: BẬT", "纯演武：开") : trFight(lang, "Pure Arena: OFF", "Tỷ Thí Thuần: TẮT", "纯演武：关")}
            </button>
            <button type="button" className="ttd-chrome-btn" onClick={onClose} aria-label="Close">×</button>
          </div>
        </header>

        {/* Two-Column Scroll Body */}
        <div
          style={{
            flex: 1,
            overflowY: "auto",
            padding: 12,
            backgroundColor: "var(--ttd-rosewood)",
            color: "var(--ttd-gold-text)",
            display: "grid",
            gridTemplateColumns: "repeat(auto-fit, minmax(360px, 1fr))",
            gap: 12,
            fontSize: "var(--ttd-text-compact)",
          }}
        >
          {/* Left Column: Enemy Intel, Odds, Formation Presets, Companions */}
          <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
            <section data-testid="prep-enemy-intel" style={{ padding: 10, borderRadius: 3, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-recess)", display: "flex", flexDirection: "column", gap: 6 }}>
              <strong style={{ color: "var(--ttd-brass-bright)", textTransform: "uppercase", fontSize: "var(--ttd-text-xs)" }}>
                {trFight(lang, "Enemy Intel", "Tình Báo Đối Thủ", "敌方情报")}
              </strong>
              {foe !== null ? (
                <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
                  <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                    <img src={realmIconUrl(foe.realm_index)} alt="" width={24} height={24} />
                    <div>
                      <strong>{foe.name}</strong>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                        {realmLabel(foe.realm_index, lang)} · {prettySlug(foe.element)}
                      </div>
                    </div>
                  </div>
                  <div style={{ textAlign: "right", fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
                    <div>HP {Math.round(foe.hp_max).toLocaleString()}</div>
                    <div>Qi {Math.round(foe.qi_max).toLocaleString()}</div>
                  </div>
                </div>
              ) : (
                <span style={{ color: "var(--ttd-bone-muted)" }}>{trFight(lang, "Opponent scouted upon launch.", "Sẽ trinh sát đối thủ khi bắt đầu.", "开战时侦察对手。")}</span>
              )}
              {foe !== null && (
                <div style={{ display: "flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)" }}>
                  <img src={elementIconUrl(foe.element)} alt="" width={14} height={14} />
                  <span>{trFight(lang, `Primary Element: ${prettySlug(foe.element)}`, `Ngũ Hành Chính: ${prettySlug(foe.element)}`, `主属性：${prettySlug(foe.element)}`)}</span>
                </div>
              )}
            </section>

            <section data-testid="prep-odds-preview" style={{ padding: 10, borderRadius: 3, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-recess)", display: "flex", flexDirection: "column", gap: 5 }}>
              <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                <strong style={{ color: "var(--ttd-brass-bright)", textTransform: "uppercase", fontSize: "var(--ttd-text-xs)" }}>
                  {trFight(lang, "Odds Preview", "Dự Đoán Tỷ Lệ Thắng", "胜率预估")}
                </strong>
                <strong style={{ color: oddsPct >= 60 ? "var(--ttd-jade)" : oddsPct >= 40 ? "var(--ttd-amber-wood)" : "var(--ttd-cinnabar-light)" }}>
                  {oddsPct}%
                </strong>
              </div>
              <div className="ttd-kit-bar-trough" style={{ height: 10 }}>
                <div style={{ height: "100%", width: `${oddsPct}%`, backgroundColor: oddsPct >= 60 ? "var(--ttd-jade)" : oddsPct >= 40 ? "var(--ttd-brass-bright)" : "var(--ttd-cinnabar)" }} />
              </div>
            </section>

            <section data-testid="prep-formation-presets" style={{ padding: 10, borderRadius: 3, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-recess)", display: "flex", flexDirection: "column", gap: 6 }}>
              <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                <strong style={{ color: "var(--ttd-brass-bright)", textTransform: "uppercase", fontSize: "var(--ttd-text-xs)" }}>
                  {trFight(lang, "Formation Presets", "Trận Đồ Chuẩn Bị", "阵法预设")}
                </strong>
                <button type="button" className="ttd-wood-btn" style={{ padding: "1px 7px", fontSize: "var(--ttd-text-xs)" }} onClick={() => { onClose(); onOpenFormationEditor(); }}>
                  {trFight(lang, "Edit Board ›", "Sửa Trận ›", "编辑阵盘 ›")}
                </button>
              </div>
              <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
                {PRESETS.map((p) => (
                  <button
                    key={p}
                    type="button"
                    disabled={isDisabled}
                    data-testid={`btn-prep-preset-${p}`}
                    className={`ttd-btn ttd-btn-compact ${preset === p ? "ttd-btn-active" : ""}`}
                    onClick={() => setPreset(p)}
                  >
                    {formatPresetLabel(p, lang)}
                  </button>
                ))}
              </div>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                {trFight(lang, "Active Diagram:", "Trận Đang Dùng:", "当前阵图：")} <strong>{board?.active_diagram_id ?? trFight(lang, "Plain Row", "Hàng Ngang", "平排阵")}</strong> · {trFight(lang, "Fuel", "Linh thạch", "耗石")}: {Math.round(board?.stone_fuel_cost ?? 0)} LT
              </div>
            </section>

            <section data-testid="prep-companions" style={{ padding: 10, borderRadius: 3, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-recess)", display: "flex", flexDirection: "column", gap: 6 }}>
              <strong style={{ color: "var(--ttd-brass-bright)", textTransform: "uppercase", fontSize: "var(--ttd-text-xs)" }}>
                {trFight(lang, "Companion Selection", "Chọn Linh Thú Trợ Trận", "参战灵宠")}
              </strong>
              {(beasts?.beasts ?? []).length === 0 ? (
                <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                  {trFight(lang, "No spirit beasts currently owned.", "Chưa có linh thú sở hữu.", "暂无已驯灵兽。")}
                </span>
              ) : (
                <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
                  {(beasts?.beasts ?? []).map((b) => {
                    const active = selectedCompIds.includes(b.entity_id);
                    return (
                      <button
                        key={b.entity_id}
                        type="button"
                        disabled={isDisabled}
                        data-testid={`btn-prep-companion-${b.entity_id}`}
                        className={`ttd-btn ttd-btn-compact ${active ? "ttd-btn-active" : ""}`}
                        onClick={() => {
                          setSelectedCompIds((prev) =>
                            prev.includes(b.entity_id) ? prev.filter((id) => id !== b.entity_id) : [...prev, b.entity_id],
                          );
                          void runCmd(
                            trFight(lang, `Toggled ${b.name}`, `Đã đổi trạng thái ${b.name}`, `已切换 ${b.name}`),
                            { kind: "beast_colony_op", op: "toggle_beast_active", entity_id: b.entity_id, target_id: null, value_i32: null, value_bool: !active, material_ids: [] },
                          );
                        }}
                      >
                        {active ? "✓ " : ""}{b.name}
                      </button>
                    );
                  })}
                </div>
              )}
            </section>
          </div>

          {/* Right Column: Pure-Arena Banner OR Consumables / Phù Bảo Latch / Belt / Dao Prep */}
          <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
            {pureArena ? (
              <section
                data-testid="prep-pure-arena-banner"
                style={{
                  padding: 12,
                  borderRadius: 3,
                  border: "1.5px solid var(--ttd-brass-bright)",
                  backgroundColor: "var(--ttd-crimson-lacquer)",
                  color: "var(--ttd-gold-tab)",
                  display: "flex",
                  flexDirection: "column",
                  gap: 6,
                }}
              >
                <strong style={{ fontFamily: "var(--ttd-font-heading)" }}>
                  {trFight(lang, "PURE-DUEL ARENA RULE ACTIVE", "LUẬT TỶ THÍ THUẦN TÚY ĐANG BẬT", "纯斗法演武规则生效")}
                </strong>
                <p style={{ margin: 0, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-text)" }}>
                  {trFight(
                    lang,
                    "Preparation talismans, Phù Bảo seals, Combat Belt pills, Dao prep overrides, and paid formation laying are disabled for fair arena testing. Scouting, Formation Presets, Art Guards, and Companions remain live.",
                    "Phù chuẩn bị, Phù Bảo, đan hộ thân, chọn Đạo và bố trận tốn đá tạm khóa trong tỷ thí thuần. Trinh sát, trận mẫu, hộ thân và linh thú vẫn hoạt động.",
                    "演武试战禁用备战符箓、符宝、腰带丹药与道途筹备；情报侦察、阵图预设、守御条件与灵宠保持生效。",
                  )}
                </p>
              </section>
            ) : (
              <>
                <section data-testid="prep-talismans" style={{ padding: 10, borderRadius: 3, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-recess)", display: "flex", flexDirection: "column", gap: 6 }}>
                  <strong style={{ color: "var(--ttd-brass-bright)", textTransform: "uppercase", fontSize: "var(--ttd-text-xs)" }}>
                    {trFight(lang, "Offense & Defense Prep Talismans (Default Off)", "Phù Công & Phù Thủ Chuẩn Bị", "攻防备战符箓")}
                  </strong>
                  <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 6 }}>
                    <select className="ttd-input" value={offensePrep} disabled={isDisabled} data-testid="select-prep-overlay-offense" onChange={(ev) => setOffensePrep(ev.currentTarget.value)}>
                      <option value="">{trFight(lang, "Offense: None", "Phù Công: Không", "进攻符：无")}</option>
                      {offTals.map((t) => <option key={t.item_id} value={t.item_id}>{t.name} ({t.charges}/{t.max_charges})</option>)}
                    </select>
                    <select className="ttd-input" value={defensePrep} disabled={isDisabled} data-testid="select-prep-overlay-defense" onChange={(ev) => setDefensePrep(ev.currentTarget.value)}>
                      <option value="">{trFight(lang, "Defense: None", "Phù Thủ: Không", "防御符：无")}</option>
                      {defTals.map((t) => <option key={t.item_id} value={t.item_id}>{t.name} ({t.charges}/{t.max_charges})</option>)}
                    </select>
                  </div>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={isDisabled}
                    data-testid="btn-prep-apply-talismans"
                    onClick={() => void runCmd(trFight(lang, "Updated prep talismans", "Đã lưu phù chuẩn bị", "已更新备战符"), buildSetFightPrepCommand(preset, offensePrep, defensePrep))}
                  >
                    {trFight(lang, "Apply Prep Talismans", "Áp Dụng Phù Chuẩn Bị", "应用备战符")}
                  </button>
                </section>

                <section data-testid="prep-phu-bao-latch" style={{ padding: 10, borderRadius: 3, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-recess)", display: "flex", flexDirection: "column", gap: 6 }}>
                  <strong style={{ color: "var(--ttd-brass-bright)", textTransform: "uppercase", fontSize: "var(--ttd-text-xs)" }}>
                    {trFight(lang, "Phù Bảo Safety Latch (Default SAFE)", "Khóa An Toàn Phù Bảo", "符宝安全锁")}
                  </strong>
                  <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
                    <button
                      type="button"
                      disabled={isDisabled || !pbOk}
                      data-testid="btn-prep-phu-bao-latch"
                      className={`ttd-btn ttd-btn-compact ${pbOk && pbArmed ? "ttd-btn-commit" : ""}`}
                      onClick={() => {
                        const nextArmed = !pbArmed;
                        setPbArmed(nextArmed);
                        void runCmd(
                          nextArmed ? trFight(lang, "Phù Bảo ARMED", "Phù Bảo ĐÃ MỞ KHÓA", "符宝已解锁") : trFight(lang, "Phù Bảo SAFE", "Phù Bảo AN TOÀN", "符宝已上锁"),
                          { kind: "talisman_op", op: "set_phu_bao_safety_latch", pattern_id: null, item_id: null, slot_index: null, flag: !nextArmed },
                        );
                      }}
                      {...latchTip}
                    >
                      {!pbOk
                        ? trFight(lang, "SAFE (No Phù Bảo)", "AN TOÀN (Chưa có Phù Bảo)", "安全（无符宝）")
                        : pbArmed
                          ? trFight(lang, "ARMED", "SẴN SÀNG", "已解锁")
                          : trFight(lang, "SAFE", "AN TOÀN", "安全锁")}
                    </button>
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: pbGap >= 1 ? "var(--ttd-cinnabar-light)" : "var(--ttd-bone-muted)" }}>
                      {pbOk ? `${slottedPb.name} · ${slottedPb.charges}/${Math.max(1, slottedPb.max_charges)}` : trFight(lang, "No charged Phù Bảo slotted.", "Chưa gắn Phù Bảo còn lượt.", "未装配充能符宝。")}
                    </span>
                  </div>
                </section>

                <section data-testid="prep-combat-belt" style={{ padding: 10, borderRadius: 3, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-recess)", display: "flex", flexDirection: "column", gap: 6 }}>
                  <strong style={{ color: "var(--ttd-brass-bright)", textTransform: "uppercase", fontSize: "var(--ttd-text-xs)" }}>
                    {trFight(lang, "Combat Belt Pills", "Đan Dược Hộ Thân", "战斗腰带丹药")}
                  </strong>
                  <div style={{ display: "flex", gap: 6 }}>
                    <select className="ttd-input" value={selectedBeltPill} disabled={isDisabled} data-testid="select-prep-belt-pill" onChange={(ev) => setSelectedBeltPill(ev.currentTarget.value)}>
                      <option value="">{trFight(lang, "(none)", "(không)", "（无）")}</option>
                      {beltPills.map((p) => <option key={p.id} value={p.id}>{p.name} ×{Math.max(1, Math.round(p.qty))}</option>)}
                    </select>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={isDisabled}
                      data-testid="btn-prep-apply-belt"
                      onClick={() => void runCmd(trFight(lang, "Combat belt updated", "Đã cập nhật đan hộ thân", "已更新腰带丹药"), buildSetCombatBeltPillCommand(selectedBeltPill))}
                    >
                      {trFight(lang, "Equip", "Đeo", "佩戴")}
                    </button>
                  </div>
                </section>

                <div style={{ padding: 10, borderRadius: 3, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-recess)" }}>
                  <FormationPrepChoicesSection
                    view={board}
                    locale={lang}
                    disabled={isDisabled}
                    onSendCommand={(label, cmd) => void runCmd(label, cmd)}
                  />
                </div>
              </>
            )}
          </div>
        </div>

        {/* Footer */}
        <footer
          style={{
            padding: "8px 14px",
            borderTop: "1px solid var(--ttd-brass-dim)",
            backgroundColor: "var(--ttd-lacquer-bg)",
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 8,
          }}
        >
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>{statusMsg ?? ""}</span>
          <div style={{ display: "inline-flex", gap: 8 }}>
            <button type="button" className="ttd-wood-btn" onClick={onClose} data-testid="btn-prep-cancel">
              {trFight(lang, "Cancel", "Hủy", "取消")}
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={isDisabled}
              data-testid="btn-prep-begin-fight"
              onClick={() => {
                onClose();
                onBeginFight();
              }}
            >
              {trFight(lang, "Begin Fight", "Bắt Đầu Chiến Đấu", "开始斗法")}
            </button>
          </div>
        </footer>
      </div>
    </div>
  );
}
