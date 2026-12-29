/** Browser harness for T-064: every tie kind, a dead tie and a full lineage tree, without a live world. */
import { useEffect, useState } from "react";
import { createRoot } from "react-dom/client";
import "../../src/theme/rosewood.css";
import { WindowTooltipPortal, closeAllWindowTooltips, closeWindowTooltipTop, isWindowTooltipOpen } from "../../src/ui/components/WindowTooltipPortal.js";
import { isImeComposingEvent } from "../../src/ui/input/input_guards.js";
import { hasOpenModalEscLayer, unwindTopModalEscLayer } from "../../src/ui/overlays/modal_focus.js";
import { LineageTreeCanvas, type LineageEdge, type LineageNode } from "../../src/ui/widgets/LineageTreeCanvas.js";
import { MetCard } from "../../src/ui/windows/relationships/MetCard.js";
import { TieCard, type ExtendedTieRowDto } from "../../src/ui/windows/relationships/TieCard.js";

const log: string[] = [];
Object.assign(window, { __log: log, __hasEscLayer: hasOpenModalEscLayer, __closeTips: closeAllWindowTooltips });
const noop = (): void => {};

const BASE: ExtendedTieRowDto = {
  tie_id: "", target_id: "", target_name: "", target_realm_index: 1, category: "soft", pinned: false, label: "friend", affinity: 45,
  feud_score: 0, debt_lt: 0, alive: true, co_residing: false, target_age: 60, is_disciple: false, debt_strength: 0,
  target_sect_id: null, sex: null, portrait_path: null, colocated: true, has_conflicting_pin: false, place_id: "l12", place_name: "Thanh Vân Trấn",
};
const tie = (n: number, name: string, over: Partial<ExtendedTieRowDto>): ExtendedTieRowDto => ({ ...BASE, tie_id: `t${n}`, target_id: `n${n}`, target_name: name, ...over });
const TIES: readonly ExtendedTieRowDto[] = [
  tie(1, "Lục Thanh Dao", { category: "dao_lu", label: "dao_lu", pinned: true, affinity: 92, target_realm_index: 2 }),
  tie(2, "Hàn Vô Kỵ", { category: "master", label: "su_do", pinned: true, affinity: 71, target_realm_index: 3, alive: false, colocated: false }),
  tie(3, "Tô Tiểu Mai", { category: "master", label: "su_do", pinned: true, affinity: 64, target_realm_index: 0, is_disciple: true }),
  tie(4, "Đoàn Bách Lý", { category: "sworn", label: "ket_nghia", pinned: true, affinity: 80 }),
  tie(5, "Vương Lão Gia", { category: "family", label: "parent", pinned: true, affinity: 55, colocated: false }),
  tie(6, "Ma Thiên Sát", { category: "enmity", label: "feud", affinity: -88, feud_score: 74, target_realm_index: 2, colocated: false }),
];

const person = (id: string, name: string, over: Partial<LineageNode>): LineageNode => ({ id, name, roleLabel: "Kin", realmIndex: 1, realmLabel: "Trúc Cơ", alive: true, branch: "blood", generation: "self", ...over });
const FAMILY: readonly LineageNode[] = [
  person("me", "Vương Lâm", { branch: "subject", isSubject: true, roleLabel: "Self" }),
  person("gp", "Vương Thái Tổ", { generation: "grand", roleLabel: "Grandparent", alive: false }),
  person("dad", "Vương Lão Gia", { generation: "parent", roleLabel: "Parent" }),
  person("sp", "Hàn Vô Kỵ", { generation: "parent", branch: "su_mon", roleKey: "master", roleLabel: "Master", realmIndex: 3, realmLabel: "Nguyên Anh", alive: false }),
  person("wife", "Lục Thanh Dao", { roleKey: "dao_lu", roleLabel: "dao_lu", realmIndex: 2, realmLabel: "Kết Đan" }),
  person("bro", "Đoàn Bách Lý", { roleKey: "ket_nghia", roleLabel: "ket_nghia" }),
  person("kid", "Vương An", { generation: "child", roleLabel: "Child", realmIndex: 0, realmLabel: "Luyện Khí" }),
  ...Array.from({ length: 10 }, (_, i) => person(`dt${i}`, `Đệ Tử ${i + 1}`, { generation: "child", branch: "su_mon", roleKey: "disciple", roleLabel: "Disciple", realmIndex: 0, realmLabel: "Luyện Khí", alive: i !== 2 })),
];
const EDGES: readonly LineageEdge[] = [
  { fromId: "gp", toId: "dad", branch: "blood" }, { fromId: "dad", toId: "me", branch: "blood" }, { fromId: "sp", toId: "me", branch: "su_mon" },
  { fromId: "me", toId: "wife", branch: "blood" }, { fromId: "me", toId: "bro", branch: "blood" }, { fromId: "me", toId: "kid", branch: "blood" },
  ...Array.from({ length: 10 }, (_, i) => ({ fromId: "me", toId: `dt${i}`, branch: "su_mon" as const })),
];

/** The Escape order of `useShellHotkeys`: an open tooltip first, then the top sub-modal, else the window itself. */
function onShellEscape(ev: KeyboardEvent): void {
  if (ev.defaultPrevented || ev.key !== "Escape" || isImeComposingEvent(ev)) return;
  ev.preventDefault();
  if (isWindowTooltipOpen()) closeWindowTooltipTop();
  else if (!unwindTopModalEscLayer()) log.push("esc:panel");
}

function Harness() {
  const [, refresh] = useState(0);
  useEffect(() => {
    window.addEventListener("keydown", onShellEscape);
    return () => window.removeEventListener("keydown", onShellEscape);
  }, []);
  Object.assign(window, { __refresh: () => refresh((n) => n + 1) });
  return (
    <div className="ttd-parchment-window" style={{ height: "100vh", overflowY: "auto", backgroundColor: "var(--ttd-parchment-base)", padding: 14, display: "flex", flexDirection: "column", gap: 12 }} data-testid="page-scroll">
      {/* Fresh node objects on every render, as a data refresh would deliver them. */}
      <div style={{ width: "min(980px, 100%)" }}>
        <LineageTreeCanvas nodes={FAMILY.map((n) => ({ ...n }))} edges={EDGES} locale="en" height={330} nodeMinWidth={168} nodeMaxWidth={220} onSelectPerson={(id) => log.push(`open:${id}`)} />
      </div>
      <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(380px, 1fr))", gap: 10 }} data-testid="tie-grid">
        {TIES.map((t) => (
          <TieCard
            key={t.tie_id} tie={t} sectName={null} playerId="me" isSelfSubject lang="en" busy={false}
            onVerb={(row, verb) => log.push(`verb:${verb}:${row.target_id}`)} onCommand={(row, cmd) => log.push(`cmd:${cmd.kind}:${row.target_id}`)}
            onPin={noop} onVisit={(id) => log.push(`visit:${id}`)}
          />
        ))}
        <MetCard met={{ id: "m1", name: "Trần Cố Nhân", realm_index: 0, alive: false, location_id: "l3", place_name: "Hàn Đàm" }} sectName={null} pinned={false} dimmed={false} lang="en" busy={false} onPin={noop} onVisit={(id) => log.push(`visit:${id}`)} />
      </div>
      <div style={{ minHeight: 700 }} />
      <WindowTooltipPortal />
    </div>
  );
}

/** Mounts the harness; explicit so Vite re-importing this module for Fast Refresh never mounts it twice. */
export function mountHarness(): void {
  createRoot(document.getElementById("root")!).render(<Harness />);
}
