/**
 * Interactive Formation Board mirroring `src/ui/formations/formation_board.gd`.
 *
 * Displays all 50 combat formation diagrams, unlocked nodes, `+/-`/condition slots,
 * curved SVG feed links, dual presets (`foreseen` / `ambush` / `default`), lay mode,
 * stone fuel & qi reservation preview, and live `SimHost` roundtrip commands.
 */

import { useCallback, useEffect, useRef, useState } from "react";
import type { FormationBoardView, ItemCardDto, TalismanItemDto } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { PortGameClient } from "../../../client/port_protocol.js";
import { useWindowLocale } from "../../components/window_runtime.js";
import { SYM_FORMATION_ICON, artIconUrl } from "./fight_dashboard_data.js";
import { trFight } from "./fight_l10n.js";
import {
  BOARD_LAYOUT,
  COL_STYLE,
  CONDITIONS,
  GUARD_MODES,
  HEAD_STYLE,
  LAY_MODES,
  PRESETS,
  buildFeedArrowPath,
  filterPrepTalismans,
  loadTalismanUseMap,
  polarityColor,
  polarityGlyph,
  slotCoord,
} from "./formation_board_helpers.js";
import {
  FormationPrepPanel,
  buildSetFightPrepCommand,
  hydratePrepTalismanId,
} from "./FormationPrepPanel.js";
import {
  buildApplyAdvisorPrepPresetCommand,
  buildSetCombatBeltPillCommand,
  createFightWireError,
  filterCombatBeltPills,
  formatFightError,
} from "./formation_prep_helpers.js";
import { fetchFormationBoardLive, postFightWire } from "./game_data_loader.js";

export interface FormationBoardProps {
  readonly client: PortGameClient | null;
  readonly disabled?: boolean;
  readonly onRunPractice?: () => void;
  readonly onBoardUpdated?: (board: FormationBoardView) => void;
}

/** Live Formation Board editor wired directly to `SimHost` `FormationBoard` & mutation commands. */
export function FormationBoard({ client, disabled = false, onRunPractice, onBoardUpdated }: FormationBoardProps) {
  const locale = useWindowLocale();
  const [preset, setPreset] = useState<(typeof PRESETS)[number]>("default");
  const [view, setView] = useState<FormationBoardView | null>(null);
  const [selectedSlot, setSelectedSlot] = useState(0);
  const selectedSlotRef = useRef(0);
  selectedSlotRef.current = selectedSlot;
  const [chosenArt, setChosenArt] = useState("");
  const chosenArtRef = useRef("");
  chosenArtRef.current = chosenArt;
  const [chosenCond, setChosenCond] = useState("");
  const [guardMode, setGuardMode] = useState("auto");
  const [ownedTalismans, setOwnedTalismans] = useState<readonly TalismanItemDto[]>([]);
  const [beltPills, setBeltPills] = useState<readonly ItemCardDto[]>([]);
  const [selectedBeltPill, setSelectedBeltPill] = useState("");
  const [talismanUseMap, setTalismanUseMap] = useState<ReadonlyMap<string, string>>(() => new Map());
  const [offensePrep, setOffensePrep] = useState("");
  const [defensePrep, setDefensePrep] = useState("");
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState(() =>
    trFight(locale, "Loading Formation Board...", "Đang tải Trận Đồ...", "正在加载阵盘..."),
  );
  const [error, setError] = useState<string | null>(null);

  const onBoardUpdatedRef = useRef(onBoardUpdated);
  onBoardUpdatedRef.current = onBoardUpdated;
  const activePresetRef = useRef<(typeof PRESETS)[number]>(preset);
  activePresetRef.current = preset;
  const refreshSeqRef = useRef(0);
  const mountedRef = useRef(true);

  useEffect(() => {
    mountedRef.current = true;
    return () => {
      mountedRef.current = false;
      refreshSeqRef.current += 1;
    };
  }, []);

  const refresh = useCallback(async (targetPreset: string): Promise<void> => {
    if (client === null) return;
    const seq = ++refreshSeqRef.current;
    setBusy(true);
    setError(null);
    try {
      const [next, talReply, pillReply, useMap] = await Promise.all([
        fetchFormationBoardLive(client, targetPreset),
        postFightWire(client, { kind: "view", view: { kind: "talisman_detail" }, locale }).catch(() => null),
        postFightWire(client, { kind: "view", view: { kind: "inventory", filter: null, category: "pill", offset: 0, limit: 200 }, locale }).catch(() => null),
        loadTalismanUseMap(),
      ]);
      if (!mountedRef.current || seq !== refreshSeqRef.current || targetPreset !== activePresetRef.current) return;
      setTalismanUseMap(useMap);
      setView(next);
      if (targetPreset === "default") onBoardUpdatedRef.current?.(next);
      const maxSlotIdx = Math.max(0, next.slots.length - 1);
      const clamped = Math.min(maxSlotIdx, Math.max(0, selectedSlotRef.current));
      const slotObj = next.slots.find((s) => s.slot_index === clamped) ?? next.slots[0];
      setSelectedSlot(clamped);
      setChosenCond(slotObj?.condition ?? "");
      const prevArt = chosenArtRef.current;
      const validPrev = prevArt && next.art_pool.some((a) => a.art_id === prevArt) ? prevArt : "";
      const picked = validPrev || next.art_pool[0]?.art_id || "";
      const artObj = next.art_pool.find((a) => a.art_id === picked);
      setChosenArt(picked);
      if (artObj !== undefined) setGuardMode(artObj.guard_mode || "auto");
      if (talReply !== null && talReply.kind === "talisman_detail") {
        const list = talReply.talismans.filter((t) => t.charges > 0 && !t.is_phu_bao && !t.reserved && !t.consigned);
        setOwnedTalismans(list);
        setOffensePrep(hydratePrepTalismanId(next.offense_talisman, filterPrepTalismans(list, useMap, "prep_offense")));
        setDefensePrep(hydratePrepTalismanId(next.defense_talisman, filterPrepTalismans(list, useMap, "prep_defense")));
      }
      if (pillReply !== null && pillReply.kind === "inventory") {
        setBeltPills(filterCombatBeltPills(pillReply.items));
      }
      setStatus(trFight(locale, `${next.diagrams.length} diagrams loaded (${next.preset_slot})`, `Đã tải ${next.diagrams.length} trận đồ (${next.preset_slot})`, `已加载 ${next.diagrams.length} 张阵图（${next.preset_slot}）`));
    } catch (err: unknown) {
      if (!mountedRef.current || seq !== refreshSeqRef.current || targetPreset !== activePresetRef.current) return;
      playUiCue("alert_warn");
      setError(formatFightError(err, locale));
    } finally {
      if (mountedRef.current && seq === refreshSeqRef.current) setBusy(false);
    }
  }, [client, locale]);

  useEffect(() => {
    void refresh(preset);
  }, [preset, refresh]);

  const sendCommand = async (
    label: string,
    command: Parameters<typeof postFightWire>[1] extends infer R ? (R extends { kind: "command"; command: infer C } ? C : never) : never,
  ): Promise<void> => {
    if (client === null) return;
    const cmdPreset = preset;
    setBusy(true);
    setError(null);
    try {
      const reply = await postFightWire(client, { kind: "command", command, locale });
      if (reply.kind === "error") throw createFightWireError(reply.error.message, reply.error.code);
      if (reply.kind === "sim_fault") throw createFightWireError(reply.reason, "sim_fault");
      if (!mountedRef.current) return;
      if (activePresetRef.current !== cmdPreset) { setBusy(false); return; }
      setStatus(label);
      await refresh(cmdPreset);
    } catch (err: unknown) {
      if (!mountedRef.current) return;
      if (activePresetRef.current === cmdPreset) {
        playUiCue("alert_warn");
        setError(formatFightError(err, locale));
      }
      setBusy(false);
    }
  };

  const safeSlotIndex = view !== null && view.slots.length > 0
    ? Math.min(view.slots.length - 1, Math.max(0, selectedSlot))
    : 0;
  const activeSlot = view?.slots.find((s) => s.slot_index === safeSlotIndex) ?? view?.slots[0] ?? null;
  const isDisabled = busy || disabled;
  const offenseTalismans = filterPrepTalismans(ownedTalismans, talismanUseMap, "prep_offense");
  const defenseTalismans = filterPrepTalismans(ownedTalismans, talismanUseMap, "prep_defense");

  const activeDiag = view?.diagrams.find((d) => d.id === view.active_diagram_id) ?? null;
  const applyPrepTalismans = async (): Promise<void> => {
    const clearing = offensePrep.length === 0 && defensePrep.length === 0;
    await sendCommand(
      clearing
        ? trFight(locale, "Cleared fight talisman prep", "Đã xóa phù chuẩn bị", "已清空备战符")
        : trFight(locale, "Updated fight talisman prep", "Đã cập nhật phù chuẩn bị", "已更新备战符"),
      buildSetFightPrepCommand(preset, offensePrep, defensePrep),
    );
  };

  return (
    <div style={BOARD_LAYOUT} data-testid="formation-board">
      {/* Left: 50 Diagrams List */}
      <section style={COL_STYLE}>
        <div style={HEAD_STYLE}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", color: "var(--ttd-brass)" }}>
            {trFight(locale, "Diagrams", "Trận Đồ", "阵图")} ({view?.diagrams.length ?? 0})
          </strong>
        </div>
        <div style={{ flex: 1, overflowY: "auto", padding: 6, display: "flex", flexDirection: "column", gap: 4 }} data-testid="formation-diagram-list">
          {(view?.diagrams ?? []).map((diag) => {
            const isActive = view?.active_diagram_id === diag.id;
            return (
              <button
                key={diag.id}
                type="button"
                className={`ttd-btn ttd-btn-compact ${isActive ? "ttd-btn-active" : ""}`}
                disabled={isDisabled || !diag.unlocked}
                title={!diag.unlocked ? trFight(locale, "Diagram not unlocked yet", "Chưa mở khóa trận đồ", "尚未解锁此阵图") : undefined}
                style={{
                  textAlign: "left",
                  display: "flex",
                  justifyContent: "space-between",
                  alignItems: "center",
                  padding: "5px 8px",
                  whiteSpace: "normal",
                }}
                onClick={() => void sendCommand(trFight(locale, `Set diagram: ${diag.name}`, `Đã chọn trận đồ: ${diag.name}`, `已切换阵图：${diag.name}`), { kind: "set_diagram", preset_slot: preset, diagram_id: diag.id })}
                data-testid={`btn-diagram-${diag.id}`}
              >
                <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {diag.unlocked ? "◈ " : "◇ "}{diag.name}
                </span>
                <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", marginLeft: 6, whiteSpace: "nowrap", flexShrink: 0 }}>
                  G{diag.grade} · {diag.slot_count}s
                </span>
              </button>
            );
          })}
        </div>
      </section>

      {/* Center: Interactive Lacquered Array Canvas */}
      <section style={COL_STYLE}>
        <div style={HEAD_STYLE}>
          <div style={{ display: "flex", gap: 4 }}>
            {PRESETS.map((slot) => (
              <button
                key={slot}
                type="button"
                className={`ttd-btn ttd-btn-compact ${preset === slot ? "ttd-btn-active" : ""}`}
                disabled={isDisabled}
                onClick={() => {
                  setPreset(slot);
                  setOffensePrep("");
                  setDefensePrep("");
                }}
                data-testid={`btn-preset-${slot}`}
              >
                {slot}
              </button>
            ))}
          </div>
          <div style={{ display: "flex", gap: 4, alignItems: "center", flexWrap: "wrap" }}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
              {trFight(locale, "Lay:", "Bố trận:", "布阵：")}
            </span>
            {LAY_MODES.map((m) => (
              <button
                key={m}
                type="button"
                className={`ttd-btn ttd-btn-compact ${view?.lay_mode === m ? "ttd-btn-active" : ""}`}
                disabled={isDisabled}
                onClick={() => void sendCommand(trFight(locale, `Lay mode: ${m}`, `Chế độ bố trận: ${m}`, `布阵方式：${m}`), { kind: "set_diagram_lay", preset_slot: preset, lay_mode: m })}
                data-testid={`btn-lay-${m}`}
              >
                {m}
              </button>
            ))}
          </div>
        </div>

        <div style={{ flex: 1, position: "relative", display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", padding: 8 }}>
          <svg viewBox="0 0 520 370" style={{ width: "100%", height: "100%", maxHeight: 410 }} aria-label="Formation array diagram">
            <defs>
              <marker id="ttd-feed-arrow" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
                <path d="M 0 1 L 10 5 L 0 9 z" fill="var(--ttd-player-wood)" />
              </marker>
              {(view?.slots ?? []).map((slot) => {
                const p = slotCoord(slot.slot_index, view?.slots.length ?? 1);
                return (
                  <clipPath key={`clip-${slot.slot_index}`} id={`ttd-board-clip-${slot.slot_index}`}>
                    <circle cx={p.x} cy={p.y} r={34} />
                  </clipPath>
                );
              })}
            </defs>
            <circle cx={260} cy={185} r={155} fill="none" stroke="var(--ttd-gilt)" strokeWidth={1.5} strokeDasharray="6 4" />
            <circle cx={260} cy={185} r={118} fill="none" stroke="var(--ttd-brass-dim)" strokeWidth={1} />
            <circle cx={260} cy={185} r={24} fill="var(--ttd-rosewood-elevated)" stroke="var(--ttd-brass)" strokeWidth={1.5} />

            {/* Directional Feed Links (`views/fight.rs:360` emits only `kind == "feed"`; draw mutual pairs as dual offset arrows) */}
            {(view?.slots ?? []).map((slot) => {
              const p0 = slotCoord(slot.slot_index, view?.slots.length ?? 1);
              return slot.feeds_to.map((targetIdx) => {
                const targetSlot = view?.slots.find((s) => s.slot_index === targetIdx);
                if (targetSlot === undefined) return null;
                const isMutual = targetSlot.feeds_to.includes(slot.slot_index) === true;
                const p1 = slotCoord(targetIdx, view?.slots.length ?? 1);
                return (
                  <path
                    key={`${slot.slot_index}-${targetIdx}`}
                    d={buildFeedArrowPath(p0, p1, isMutual)}
                    fill="none"
                    stroke="var(--ttd-player-wood)"
                    strokeWidth={2}
                    strokeOpacity={0.78}
                    markerEnd="url(#ttd-feed-arrow)"
                  />
                );
              });
            })}

            {/* Formation Nodes */}
            {(view?.slots ?? []).map((slot) => {
              const pos = slotCoord(slot.slot_index, view?.slots.length ?? 1);
              const isSel = slot.slot_index === safeSlotIndex;
              const selectNode = () => {
                setSelectedSlot(slot.slot_index);
                setChosenCond(slot.condition ?? "");
                if (slot.art_id !== null && slot.art_id.length > 0) {
                  setChosenArt(slot.art_id);
                  const artObj = view?.art_pool.find((a) => a.art_id === slot.art_id);
                  if (artObj !== undefined) setGuardMode(artObj.guard_mode || "auto");
                }
              };
              return (
                <g
                  key={slot.slot_index}
                  role="button"
                  tabIndex={0}
                  style={{ cursor: "pointer" }}
                  onClick={selectNode}
                  onKeyDown={(ev) => {
                    if (ev.key === "Enter" || ev.key === " ") { ev.preventDefault(); selectNode(); }
                  }}
                  data-testid={`formation-node-${slot.slot_index}`}
                >
                  <circle
                    cx={pos.x}
                    cy={pos.y}
                    r={isSel ? 44 : 38}
                    fill="var(--ttd-rosewood-elevated)"
                    stroke={isSel ? "var(--ttd-parchment)" : "var(--ttd-brass)"}
                    strokeWidth={isSel ? 3 : 2}
                  />
                  {slot.art_id && (
                    <image
                      href={artIconUrl(slot.art_id)} x={pos.x - 34} y={pos.y - 34} width={68} height={68}
                      opacity={0.78} clipPath={`url(#ttd-board-clip-${slot.slot_index})`} preserveAspectRatio="xMidYMid slice"
                      onError={(ev) => { ev.currentTarget.setAttribute("href", SYM_FORMATION_ICON); }}
                    />
                  )}
                  <rect
                    x={pos.x - 60} y={pos.y + 8} width={120} height={30} rx={3}
                    fill="var(--ttd-recess-translucent)" stroke="var(--ttd-brass-dim)" strokeWidth={0.8}
                  />
                  <text x={pos.x} y={pos.y + 20} textAnchor="middle" fill="var(--ttd-parchment)" fontSize={10} fontFamily="var(--ttd-font-body)">
                    {slot.art_name ? slot.art_name.split(" (")[0]?.slice(0, 16) : trFight(locale, `Slot ${slot.slot_index + 1}`, `Ô ${slot.slot_index + 1}`, `阵眼 ${slot.slot_index + 1}`)}
                  </text>
                  <text x={pos.x} y={pos.y + 33} textAnchor="middle" fill="var(--ttd-amber-wood)" fontSize={10}>
                    {slot.condition ?? trFight(locale, "open", "mở", "常开")}
                  </text>
                  {/* Polarity badge */}
                  <circle cx={pos.x + 30} cy={pos.y - 30} r={11} fill="var(--ttd-recess)" stroke={polarityColor(slot.polarity)} strokeWidth={1.8} />
                  <text x={pos.x + 30} y={pos.y - 26} textAnchor="middle" fill={polarityColor(slot.polarity)} fontSize={12} fontWeight={700}>
                    {polarityGlyph(slot.polarity)}
                  </text>
                </g>
              );
            })}
          </svg>

          <div style={{ display: "flex", gap: 16, padding: "6px 12px", borderTop: "1px solid var(--ttd-tile-edge)", width: "100%", justifyContent: "space-between", fontSize: "var(--ttd-text-compact)" }}>
            <span data-testid="formation-fuel-preview">
              {trFight(locale, "Stone Fuel:", "Linh Thạch:", "阵石消耗：")} <strong style={{ color: "var(--ttd-amber-wood)" }}>{(view?.stone_fuel_cost ?? 0).toFixed(0)} LT</strong>
            </span>
            <span data-testid="formation-reserve-preview">
              {trFight(locale, "Qi Reserve:", "Dự Trữ Linh Lực:", "灵力预留：")} <strong style={{ color: "var(--ttd-jade)" }}>{Math.round((view?.qi_reserve_share ?? 0) * 100)}%</strong>
            </span>
            <span style={{ color: "var(--ttd-bone-muted)" }} data-testid="formation-active-diagram">
              {view?.active_diagram_id ?? "—"}
            </span>
          </div>
        </div>
      </section>

      {/* Right: Slot Inspector & Prep Controls */}
      <section style={COL_STYLE}>
        <div style={HEAD_STYLE}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", color: "var(--ttd-brass)" }}>
            {trFight(locale, `Slot ${safeSlotIndex + 1} Editor`, `Chỉnh Ô ${safeSlotIndex + 1}`, `阵眼 ${safeSlotIndex + 1} 编辑`)}
          </strong>
        </div>
        <div style={{ flex: 1, overflowY: "auto", padding: 10, display: "flex", flexDirection: "column", gap: 10, fontSize: "var(--ttd-text-compact)" }}>
          {error !== null && (
            <div style={{ padding: 6, backgroundColor: "var(--ttd-cinnabar)", border: "1px solid var(--ttd-cinnabar-light)", borderRadius: 3 }}>
              {error}
            </div>
          )}
          <div style={{ color: "var(--ttd-bone-muted)" }} data-testid="formation-status">{status}</div>

          <div>
            <div style={{ color: "var(--ttd-brass)", marginBottom: 4 }}>
              {trFight(locale, "Current Assignment", "Pháp Thuật Đang Gắn", "当前装配")}
            </div>
            <div style={{ padding: 6, border: "1px solid var(--ttd-gilt)", borderRadius: 3, backgroundColor: "var(--ttd-rosewood)" }} data-testid="formation-slot-assignment">
              {activeSlot?.art_name ?? activeSlot?.art_id ?? trFight(locale, "(empty slot)", "(ô trống)", "（空位）")}
              {activeSlot?.condition ? ` · ${activeSlot.condition}` : ""}
            </div>
          </div>

          <label style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            <span style={{ color: "var(--ttd-brass)" }}>
              {trFight(locale, "Assign Combat Art", "Chọn Pháp Thuật", "装配斗法术")}
            </span>
            <select
              className="ttd-input"
              value={chosenArt}
              onChange={(ev) => {
                const nextArt = ev.currentTarget.value;
                setChosenArt(nextArt);
                const artObj = view?.art_pool.find((a) => a.art_id === nextArt);
                if (artObj !== undefined) setGuardMode(artObj.guard_mode || "auto");
              }}
              data-testid="select-formation-art"
            >
              {(view?.art_pool ?? []).map((a) => (
                <option key={a.art_id} value={a.art_id}>
                  {a.name} ({a.element}, {a.cooldown_s.toFixed(1)}s)
                </option>
              ))}
            </select>
          </label>

          <label style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            <span style={{ color: "var(--ttd-brass)" }}>
              {trFight(locale, "Condition Trigger", "Điều Kiện Kích Hoạt", "触发条件")}
            </span>
            <select
              className="ttd-input"
              value={chosenCond}
              onChange={(ev) => setChosenCond(ev.currentTarget.value)}
              data-testid="select-formation-cond"
            >
              {CONDITIONS.map((c) => (
                <option key={c || "none"} value={c}>
                  {c || trFight(locale, "Always (no condition)", "Luôn thi triển", "总是（无条件）")}
                </option>
              ))}
            </select>
          </label>

          <div style={{ display: "flex", gap: 6 }}>
            <button type="button" className="ttd-btn ttd-btn-commit" disabled={isDisabled || chosenArt.length === 0} data-testid="btn-formation-place-art" onClick={() => void sendCommand(trFight(locale, `Placed ${chosenArt} in slot ${safeSlotIndex + 1}`, `Đã gắn ${chosenArt} vào ô ${safeSlotIndex + 1}`, `已将 ${chosenArt} 装配至阵眼 ${safeSlotIndex + 1}`), { kind: "place_diagram_art", preset_slot: preset, slot_index: safeSlotIndex, art_id: chosenArt, condition: chosenCond || null })}>
              {trFight(locale, "Place Art", "Gắn Pháp Thuật", "装配法术")}
            </button>
            <button type="button" className="ttd-btn" disabled={isDisabled} data-testid="btn-formation-clear-slot" onClick={() => void sendCommand(trFight(locale, `Cleared slot ${safeSlotIndex + 1}`, `Đã xóa ô ${safeSlotIndex + 1}`, `已清空阵眼 ${safeSlotIndex + 1}`), { kind: "place_diagram_art", preset_slot: preset, slot_index: safeSlotIndex, art_id: null, condition: null })}>
              {trFight(locale, "Clear", "Xóa", "清空")}
            </button>
          </div>

          <label style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            <span style={{ color: "var(--ttd-brass)" }}>{trFight(locale, "Art Guard Mode", "Quy Tắc Hộ Thân", "施法守御条件")}</span>
            <div style={{ display: "flex", gap: 6 }}>
              <select className="ttd-input" value={guardMode} onChange={(ev) => setGuardMode(ev.currentTarget.value)} data-testid="select-art-guard">
                {GUARD_MODES.map((g) => (<option key={g} value={g}>{g}</option>))}
              </select>
              <button type="button" className="ttd-btn ttd-btn-compact" disabled={isDisabled || chosenArt.length === 0} data-testid="btn-set-art-guard" onClick={() => void sendCommand(trFight(locale, `Guard set: ${guardMode}`, `Đã đặt hộ thân: ${guardMode}`, `已设守御：${guardMode}`), { kind: "set_art_guard", art_id: chosenArt, guard_mode: guardMode })}>
                {trFight(locale, "Set", "Đặt", "设定")}
              </button>
            </div>
          </label>

          <button type="button" className="ttd-btn ttd-btn-compact" disabled={isDisabled || view?.active_diagram_id === null || view === null || !(activeDiag?.unlocked ?? false)} data-testid="btn-raise-diagram" onClick={() => { if (view?.active_diagram_id) void sendCommand(trFight(locale, `Raised ${view.active_diagram_id}`, `Đã nâng cấp ${view.active_diagram_id}`, `已提升 ${view.active_diagram_id}`), { kind: "raise_diagram", diagram_id: view.active_diagram_id }); }}>
            {trFight(locale, "Raise Diagram Level", "Nâng Cấp Trận Đồ", "提升阵图等级")}
          </button>

          <div style={{ display: "flex", flexDirection: "column", gap: 5, paddingTop: 6, borderTop: "1px solid var(--ttd-tile-edge)" }}>
            <span style={{ color: "var(--ttd-brass)" }}>{trFight(locale, "Combat Belt Pill", "Đan Dược Hộ Thân", "战斗腰带丹药")}</span>
            <div style={{ display: "flex", gap: 6 }}>
              <select className="ttd-input" value={selectedBeltPill} disabled={isDisabled} data-testid="select-combat-belt-pill" onChange={(ev) => setSelectedBeltPill(ev.currentTarget.value)}>
                <option value="">{trFight(locale, "(none — clear belt)", "(trống — gỡ đan)", "（空 — 清空）")}</option>
                {beltPills.map((p) => (<option key={p.id} value={p.id}>{p.name} ×{Math.max(1, Math.round(p.qty))}</option>))}
              </select>
              <button type="button" className="ttd-btn ttd-btn-compact" disabled={isDisabled} data-testid="btn-set-combat-belt-pill" onClick={() => void sendCommand(trFight(locale, "Updated combat belt pill", "Đã cập nhật đan hộ thân", "已更新腰带丹药"), buildSetCombatBeltPillCommand(selectedBeltPill))}>
                {trFight(locale, "Belt", "Đeo", "佩戴")}
              </button>
            </div>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={isDisabled} data-testid="btn-apply-advisor-prep-preset" onClick={() => void sendCommand(trFight(locale, `Applied advisor preset: ${preset}`, `Đã áp dụng trận mẫu: ${preset}`, `已应用军师预设：${preset}`), buildApplyAdvisorPrepPresetCommand(preset))}>
              {trFight(locale, `Apply Advisor Preset (${preset})`, `Áp Dụng Mẫu Khuyến Nghị (${preset})`, `应用军师预设（${preset}）`)}
            </button>
          </div>

          <FormationPrepPanel
            locale={locale}
            isDisabled={isDisabled}
            offenseTalismans={offenseTalismans}
            defenseTalismans={defenseTalismans}
            offensePrep={offensePrep}
            defensePrep={defensePrep}
            onChangeOffense={setOffensePrep}
            onChangeDefense={setDefensePrep}
            onApplyPrep={() => void applyPrepTalismans()}
            {...(onRunPractice !== undefined ? { onRunPractice } : {})}
          />
        </div>
      </section>
    </div>
  );
}
