/**
 * Interactive Formation Board mirroring `src/ui/formations/formation_board.gd`.
 *
 * Displays all 50 combat formation diagrams, unlocked nodes, `+/-`/condition slots,
 * curved SVG feed links, dual presets (`foreseen` / `ambush` / `default`), lay mode,
 * stone fuel & qi reservation preview, and live `SimHost` roundtrip commands.
 */

import { useCallback, useEffect, useState, type CSSProperties } from "react";
import type { FormationBoardView, TalismanItemDto } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { PortGameClient } from "../../../client/port_protocol.js";
import { SYM_FORMATION_ICON, artIconUrl } from "./fight_dashboard_data.js";
import { fetchFormationBoardLive, postFightWire } from "./game_data_loader.js";

const PRESETS = ["default", "foreseen", "ambush"] as const;
const LAY_MODES = ["auto", "always", "save"] as const;
const CONDITIONS = ["", "hp_le_50", "hp_le_30", "qi_ge_25", "qi_ge_40", "foe_hp_le_35", "cleanse_any", "after_6s"] as const;
const GUARD_MODES = ["auto", "always", "hp_le_50", "qi_ge_40", "foe_hp_le_35"] as const;

export interface FormationBoardProps {
  readonly client: PortGameClient | null;
  readonly onRunPractice?: () => void;
}

const BOARD_LAYOUT: CSSProperties = {
  position: "absolute",
  inset: 0,
  display: "grid",
  gridTemplateColumns: "280px 1fr 300px",
  gap: 10,
  padding: 12,
  backgroundColor: "var(--ttd-rosewood)",
  overflow: "hidden",
  pointerEvents: "auto",
};

const COL_STYLE: CSSProperties = {
  backgroundColor: "var(--ttd-recess)",
  border: "1px solid var(--ttd-brass)",
  borderRadius: 4,
  display: "flex",
  flexDirection: "column",
  overflow: "hidden",
};

const HEAD_STYLE: CSSProperties = {
  padding: "6px 10px",
  borderBottom: "1px solid var(--ttd-gilt)",
  backgroundColor: "var(--ttd-rosewood-elevated)",
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 6,
};

function polarityGlyph(pol: string): string {
  if (pol === "plus") return "+";
  if (pol === "minus") return "−";
  return "?";
}

function polarityColor(pol: string): string {
  if (pol === "plus") return "var(--ttd-jade)";
  if (pol === "minus") return "var(--ttd-cinnabar-light)";
  return "var(--ttd-player-wood)";
}

function slotCoord(index: number, total: number): { readonly x: number; readonly y: number } {
  const n = Math.max(total, 1);
  if (n === 1) return { x: 260, y: 185 };
  const ang = -Math.PI * 0.5 + (index / n) * Math.PI * 2;
  const rx = Math.min(185, 110 + n * 12);
  const ry = Math.min(130, 82 + n * 8);
  return { x: 260 + Math.cos(ang) * rx, y: 185 + Math.sin(ang) * ry };
}

/** Live Formation Board editor wired directly to `SimHost` `FormationBoard` & mutation commands. */
export function FormationBoard({ client, onRunPractice }: FormationBoardProps) {
  const [preset, setPreset] = useState<(typeof PRESETS)[number]>("default");
  const [view, setView] = useState<FormationBoardView | null>(null);
  const [selectedSlot, setSelectedSlot] = useState(0);
  const [chosenArt, setChosenArt] = useState("");
  const [chosenCond, setChosenCond] = useState("");
  const [guardMode, setGuardMode] = useState("auto");
  const [ownedTalismans, setOwnedTalismans] = useState<readonly TalismanItemDto[]>([]);
  const [offensePrep, setOffensePrep] = useState("");
  const [defensePrep, setDefensePrep] = useState("");
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState("Loading Formation Board...");
  const [error, setError] = useState<string | null>(null);

  const refresh = useCallback(async (targetPreset: string): Promise<void> => {
    if (client === null) return;
    setBusy(true);
    setError(null);
    try {
      const [next, talReply] = await Promise.all([
        fetchFormationBoardLive(client, targetPreset),
        postFightWire(client, { kind: "view", view: { kind: "talisman_detail" }, locale: "en" }).catch(() => null),
      ]);
      setView(next);
      setChosenArt((prev) => prev || next.art_pool[0]?.art_id || "");
      if (talReply !== null && talReply.kind === "talisman_detail") {
        const list = talReply.talismans.filter((t) => t.charges > 0);
        setOwnedTalismans(list);
        setOffensePrep((prev) => (prev && list.some((t) => t.item_id === prev) ? prev : ""));
        setDefensePrep((prev) => (prev && list.some((t) => t.item_id === prev) ? prev : ""));
      }
      setStatus(`${next.diagrams.length} diagrams loaded (${next.preset_slot})`);
    } catch (err: unknown) {
      playUiCue("alert_warn");
      setError(err instanceof Error ? err.message : String(err));
    } finally {
      setBusy(false);
    }
  }, [client]);

  useEffect(() => {
    void refresh(preset);
  }, [preset, refresh]);

  const sendCommand = async (
    label: string,
    command: Parameters<typeof postFightWire>[1] extends infer R ? (R extends { kind: "command"; command: infer C } ? C : never) : never,
  ): Promise<void> => {
    if (client === null) return;
    setBusy(true);
    setError(null);
    try {
      const reply = await postFightWire(client, { kind: "command", command, locale: "en" });
      if (reply.kind === "error") throw new Error(reply.error.message);
      setStatus(label);
      await refresh(preset);
    } catch (err: unknown) {
      playUiCue("alert_warn");
      setError(err instanceof Error ? err.message : String(err));
      setBusy(false);
    }
  };

  const activeSlot = view?.slots.find((s) => s.slot_index === selectedSlot) ?? view?.slots[0] ?? null;

  return (
    <div style={BOARD_LAYOUT} data-testid="formation-board">
      {/* Left: 50 Diagrams List */}
      <section style={COL_STYLE}>
        <div style={HEAD_STYLE}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", color: "var(--ttd-brass)" }}>
            Diagrams ({view?.diagrams.length ?? 0})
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
                disabled={busy}
                style={{
                  textAlign: "left",
                  display: "flex",
                  justifyContent: "space-between",
                  alignItems: "center",
                  padding: "5px 8px",
                  whiteSpace: "normal",
                }}
                onClick={() => void sendCommand(`Set diagram: ${diag.name}`, { kind: "set_diagram", preset_slot: preset, diagram_id: diag.id })}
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
                onClick={() => setPreset(slot)}
                data-testid={`btn-preset-${slot}`}
              >
                {slot}
              </button>
            ))}
          </div>
          <div style={{ display: "flex", gap: 4, alignItems: "center" }}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>Lay:</span>
            {LAY_MODES.map((m) => (
              <button
                key={m}
                type="button"
                className={`ttd-btn ttd-btn-compact ${view?.lay_mode === m ? "ttd-btn-active" : ""}`}
                disabled={busy}
                onClick={() => void sendCommand(`Lay mode: ${m}`, { kind: "set_diagram_lay", preset_slot: preset, lay_mode: m })}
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

            {/* Curved Feed Links */}
            {(view?.slots ?? []).map((slot) => {
              const p0 = slotCoord(slot.slot_index, view?.slots.length ?? 1);
              return slot.feeds_to.map((targetIdx) => {
                const p1 = slotCoord(targetIdx, view?.slots.length ?? 1);
                const mx = (p0.x + p1.x) * 0.5 + (260 - (p0.x + p1.x) * 0.5) * 0.25;
                const my = (p0.y + p1.y) * 0.5 + (185 - (p0.y + p1.y) * 0.5) * 0.25;
                return (
                  <path
                    key={`${slot.slot_index}-${targetIdx}`}
                    d={`M ${p0.x} ${p0.y} Q ${mx} ${my} ${p1.x} ${p1.y}`}
                    fill="none"
                    stroke="var(--ttd-player-wood)"
                    strokeWidth={2}
                    strokeOpacity={0.75}
                    markerEnd="url(#ttd-feed-arrow)"
                  />
                );
              });
            })}

            {/* Formation Nodes */}
            {(view?.slots ?? []).map((slot) => {
              const pos = slotCoord(slot.slot_index, view?.slots.length ?? 1);
              const isSel = slot.slot_index === selectedSlot;
              return (
                <g
                  key={slot.slot_index}
                  style={{ cursor: "pointer" }}
                  onClick={() => setSelectedSlot(slot.slot_index)}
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
                      href={artIconUrl(slot.art_id)}
                      x={pos.x - 34}
                      y={pos.y - 34}
                      width={68}
                      height={68}
                      opacity={0.78}
                      clipPath={`url(#ttd-board-clip-${slot.slot_index})`}
                      preserveAspectRatio="xMidYMid slice"
                      onError={(ev) => {
                        ev.currentTarget.setAttribute("href", SYM_FORMATION_ICON);
                      }}
                    />
                  )}
                  <rect
                    x={pos.x - 60}
                    y={pos.y + 8}
                    width={120}
                    height={30}
                    rx={3}
                    fill="var(--ttd-recess-translucent)"
                    stroke="var(--ttd-brass-dim)"
                    strokeWidth={0.8}
                  />
                  <text
                    x={pos.x}
                    y={pos.y + 20}
                    textAnchor="middle"
                    fill="var(--ttd-parchment)"
                    fontSize={10}
                    fontFamily="var(--ttd-font-body)"
                  >
                    {slot.art_name ? slot.art_name.split(" (")[0]?.slice(0, 16) : `Slot ${slot.slot_index + 1}`}
                  </text>
                  <text
                    x={pos.x}
                    y={pos.y + 33}
                    textAnchor="middle"
                    fill="var(--ttd-amber-wood)"
                    fontSize={10}
                  >
                    {slot.condition ?? "open"}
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
              Stone Fuel: <strong style={{ color: "var(--ttd-amber-wood)" }}>{(view?.stone_fuel_cost ?? 0).toFixed(0)} LT</strong>
            </span>
            <span data-testid="formation-reserve-preview">
              Qi Reserve: <strong style={{ color: "var(--ttd-jade)" }}>{Math.round((view?.qi_reserve_share ?? 0) * 100)}%</strong>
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
            Slot {selectedSlot + 1} Editor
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
            <div style={{ color: "var(--ttd-brass)", marginBottom: 4 }}>Current Assignment</div>
            <div style={{ padding: 6, border: "1px solid var(--ttd-gilt)", borderRadius: 3, backgroundColor: "var(--ttd-rosewood)" }} data-testid="formation-slot-assignment">
              {activeSlot?.art_name ?? activeSlot?.art_id ?? "(empty slot)"}
              {activeSlot?.condition ? ` · ${activeSlot.condition}` : ""}
            </div>
          </div>

          <label style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            <span style={{ color: "var(--ttd-brass)" }}>Assign Combat Art</span>
            <select
              className="ttd-input"
              value={chosenArt}
              onChange={(ev) => setChosenArt(ev.currentTarget.value)}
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
            <span style={{ color: "var(--ttd-brass)" }}>Condition Trigger</span>
            <select
              className="ttd-input"
              value={chosenCond}
              onChange={(ev) => setChosenCond(ev.currentTarget.value)}
              data-testid="select-formation-cond"
            >
              {CONDITIONS.map((c) => (
                <option key={c || "none"} value={c}>
                  {c || "Always (no condition)"}
                </option>
              ))}
            </select>
          </label>

          <div style={{ display: "flex", gap: 6 }}>
            <button
              type="button"
              className="ttd-btn ttd-btn-commit"
              disabled={busy || chosenArt.length === 0}
              onClick={() =>
                void sendCommand(`Placed ${chosenArt} in slot ${selectedSlot + 1}`, {
                  kind: "place_diagram_art",
                  preset_slot: preset,
                  slot_index: selectedSlot,
                  art_id: chosenArt,
                  condition: chosenCond || null,
                })
              }
              data-testid="btn-formation-place-art"
            >
              Place Art
            </button>
            <button
              type="button"
              className="ttd-btn"
              disabled={busy}
              onClick={() =>
                void sendCommand(`Cleared slot ${selectedSlot + 1}`, {
                  kind: "place_diagram_art",
                  preset_slot: preset,
                  slot_index: selectedSlot,
                  art_id: null,
                  condition: null,
                })
              }
              data-testid="btn-formation-clear-slot"
            >
              Clear
            </button>
          </div>

          <label style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            <span style={{ color: "var(--ttd-brass)" }}>Art Guard Mode</span>
            <div style={{ display: "flex", gap: 6 }}>
              <select
                className="ttd-input"
                value={guardMode}
                onChange={(ev) => setGuardMode(ev.currentTarget.value)}
                data-testid="select-art-guard"
              >
                {GUARD_MODES.map((g) => (
                  <option key={g} value={g}>{g}</option>
                ))}
              </select>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy || chosenArt.length === 0}
                onClick={() =>
                  void sendCommand(`Guard set: ${guardMode}`, {
                    kind: "set_art_guard",
                    art_id: chosenArt,
                    guard_mode: guardMode,
                  })
                }
                data-testid="btn-set-art-guard"
              >
                Set
              </button>
            </div>
          </label>

          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={busy || view?.active_diagram_id === null || view === null}
            onClick={() => {
              if (view?.active_diagram_id) {
                void sendCommand(`Raised ${view.active_diagram_id}`, {
                  kind: "raise_diagram",
                  diagram_id: view.active_diagram_id,
                });
              }
            }}
            data-testid="btn-raise-diagram"
          >
            Raise Diagram Grade
          </button>

          <label style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            <span style={{ color: "var(--ttd-brass)" }}>Offense Prep Talisman</span>
            <select
              className="ttd-input"
              value={offensePrep}
              onChange={(ev) => setOffensePrep(ev.currentTarget.value)}
              data-testid="select-prep-offense"
            >
              <option value="">{ownedTalismans.length === 0 ? "No talismans owned" : "(none)"}</option>
              {ownedTalismans.map((t) => (
                <option key={`off-${t.item_id}`} value={t.item_id}>
                  {t.name} ({Math.round(t.charges)}/{Math.round(t.max_charges)})
                </option>
              ))}
            </select>
          </label>

          <label style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            <span style={{ color: "var(--ttd-brass)" }}>Defense Prep Talisman</span>
            <select
              className="ttd-input"
              value={defensePrep}
              onChange={(ev) => setDefensePrep(ev.currentTarget.value)}
              data-testid="select-prep-defense"
            >
              <option value="">{ownedTalismans.length === 0 ? "No talismans owned" : "(none)"}</option>
              {ownedTalismans.map((t) => (
                <option key={`def-${t.item_id}`} value={t.item_id}>
                  {t.name} ({Math.round(t.charges)}/{Math.round(t.max_charges)})
                </option>
              ))}
            </select>
          </label>

          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={busy || (offensePrep.length === 0 && defensePrep.length === 0)}
            onClick={() =>
              void sendCommand("Updated fight talisman prep", {
                kind: "set_fight_prep",
                preset_slot: preset,
                offense_talisman: offensePrep.length > 0 ? offensePrep : null,
                defense_talisman: defensePrep.length > 0 ? defensePrep : null,
              })
            }
            data-testid="btn-set-fight-prep"
          >
            Apply Prep Talismans
          </button>

          {onRunPractice !== undefined && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              style={{ marginTop: "auto" }}
              onClick={onRunPractice}
              data-testid="btn-formation-test-duel"
            >
              Test in Practice Duel
            </button>
          )}
        </div>
      </section>
    </div>
  );
}
