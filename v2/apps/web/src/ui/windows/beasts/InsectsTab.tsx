/**
 * Insect Colonies tab (`BST-03`, `BST-10`, audit #35, #36):
 * Adds `SwarmControlBudget` / `OverloadBanner`, colony search bar, deploy Slider +
 * 5 preset chips (`0`, `Min`, `50%`, `Max Fit`, `All`), Cull preset chips, and
 * `CompanionAdvanceModal` (`evolve_swarm`).
 */

import { useEffect, useMemo, useState } from "react";
import type { ItemCardDto } from "@ttd/bridge-types";
import { playGameSfx } from "../../../audio/ui_cues.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { FILTER_ROW_STYLE, InlineSymbol, formatRealm, humanizeSlug, uiText, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  COLONY_MODES, buildColonyDeployAction, computeCullPresets, computeDeployPresets,
  computeSwarmBudgetSummary, expandMaterialCounts, filterBeastsByQuery,
  formatColonyRealmSuffix as formatColonyRealmSuffixCore, getColonyEvolveMinCount,
  reconcileMaterialCounts, type BeastsViewExtras, type ExtendedColonyDto,
} from "./beasts_logic.js";
import { BeastsEmptyState } from "./BeastsEmptyState.js";
import { CompanionAdvanceModal } from "./BeastsModals.js";
import { ColonyDetailPane } from "./ColonyDetailPane.js";
import { ColonyRosterCard } from "./ColonyRosterCard.js";

export { COLONY_MODES, buildColonyDeployAction };

/** Formats optional colony realm suffix — strictly omits realm when `realm_index === null`. */
export function formatColonyRealmSuffix(realmIndex: number | null, lang: UiLang): string {
  return formatColonyRealmSuffixCore(realmIndex, (idx) => formatRealm(idx, lang));
}

export interface InsectsTabProps {
  readonly colonies: readonly ExtendedColonyDto[];
  readonly broodItems: readonly ItemCardDto[];
  readonly advanceMaterials?: readonly ItemCardDto[];
  readonly viewExtras?: BeastsViewExtras;
  readonly pinnedIds?: ReadonlySet<string>;
  readonly isWide?: boolean;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onTogglePin?: (colonyId: string) => void;
  readonly onColonyOp: (
    op: string, colonyId: string, targetId?: string | null,
    valueI32?: number | null, valueBool?: boolean | null, materialIds?: readonly string[],
  ) => Promise<boolean>;
}

/** Insect Colonies tab with Swarm Budget strip, search bar, deploy slider & presets, and evolution modal. */
export function InsectsTab({
  colonies, broodItems, advanceMaterials = [], viewExtras = {}, pinnedIds,
  isWide = true, lang, busy, onTogglePin, onColonyOp,
}: InsectsTabProps) {
  const [selectedBroodId, setSelectedBroodId] = useState<string>("");
  const [searchQuery, setSearchQuery] = useState<string>("");
  const [selectedColonyId, setSelectedColonyId] = useState<string | null>(null);
  const [armedAction, setArmedAction] = useState<string | null>(null);
  const [evolveModalForId, setEvolveModalForId] = useState<string | null>(null);
  const [cullKeep, setCullKeep] = useState<Readonly<Record<string, number>>>({});
  const [breedTargets, setBreedTargets] = useState<Readonly<Record<string, number>>>({});
  const [deployDrafts, setDeployDrafts] = useState<Readonly<Record<string, number>>>({});
  const [selectedEvolveCounts, setSelectedEvolveCounts] = useState<Readonly<Record<string, number>>>({});

  const activeBroodId = selectedBroodId.length > 0 && broodItems.some((b) => b.id === selectedBroodId) ? selectedBroodId : (broodItems[0]?.id ?? "");

  useEffect(() => { setArmedAction(null); setSelectedEvolveCounts({}); }, [selectedColonyId]);
  useEffect(() => { setArmedAction(null); }, [colonies]);
  useEffect(() => { setSelectedEvolveCounts((prev) => reconcileMaterialCounts(prev, advanceMaterials)); }, [advanceMaterials]);

  const filteredColonies = useMemo(() => filterBeastsByQuery(colonies, searchQuery), [colonies, searchQuery]);
  const swarmBudget = useMemo(() => computeSwarmBudgetSummary(colonies, viewExtras), [colonies, viewExtras]);

  const selectedColony = useMemo(() => {
    if (colonies.length === 0) return null;
    if (selectedColonyId !== null) {
      const match = colonies.find((c) => c.colony_id === selectedColonyId);
      if (match !== undefined) return match;
    }
    return filteredColonies[0] ?? colonies[0] ?? null;
  }, [colonies, filteredColonies, selectedColonyId]);

  const evolveTargetCol = useMemo(() => evolveModalForId ? colonies.find((c) => c.colony_id === evolveModalForId) ?? null : null, [colonies, evolveModalForId]);
  const selectedEvolveIds = useMemo(() => expandMaterialCounts(selectedEvolveCounts), [selectedEvolveCounts]);

  const adjustEvolveMaterial = (id: string, maxQty: number, nextCount: number): void => {
    const clamped = Math.max(0, Math.min(Math.max(1, Math.floor(maxQty)), Math.floor(nextCount)));
    setSelectedEvolveCounts((prev) => {
      if (clamped <= 0) {
        if (!(id in prev)) return prev;
        const copy = { ...prev };
        delete copy[id];
        return copy;
      }
      return prev[id] === clamped ? prev : { ...prev, [id]: clamped };
    });
  };

  const broodBanner = broodItems.length > 0 && (
    <section className="ttd-v1-inset" style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap", padding: "6px 10px", fontSize: "var(--ttd-text-compact)" }} data-testid="insects-brood-hatch-section">
      <span style={{ color: "var(--ttd-ink-muted)", whiteSpace: "nowrap" }}>{uiText(lang, "Brood Items:", "Ổ trùng:", "虫卵：")}</span>
      <select className="ttd-input" value={activeBroodId} data-testid="insects-brood-select" onChange={(ev) => setSelectedBroodId(ev.target.value)}>
        {broodItems.map((br) => <option key={br.id} value={br.id}>{br.name}</option>)}
      </select>
      <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy || activeBroodId.length === 0} data-testid="btn-hatch-insect-brood" onClick={() => void onColonyOp("hatch_insect", activeBroodId).then((ok) => { if (ok === true) playGameSfx("beast_tame"); })}>
        {uiText(lang, "Hatch Brood", "Ấp Ổ Trùng", "孵化虫卵")}
      </button>
    </section>
  );

  const budgetStrip = (
    <section className="ttd-v1-inset" data-testid="swarm-budget-strip" style={{ padding: "6px 10px", display: "flex", flexDirection: "column", gap: 4, borderColor: swarmBudget.overloaded ? "var(--ttd-cinnabar)" : undefined }}>
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>
        <strong>{uiText(lang, `Swarm Control Budget: ${swarmBudget.load} / ${swarmBudget.budget} (${Math.round(swarmBudget.pct)}%)`, `Ngân sách điều khiển: ${swarmBudget.load} / ${swarmBudget.budget} (${Math.round(swarmBudget.pct)}%)`, `虫群控制负荷：${swarmBudget.load} / ${swarmBudget.budget} (${Math.round(swarmBudget.pct)}%)`)}</strong>
      </div>
      <div className="ttd-kit-bar-trough" style={{ height: 8 }}>
        <div style={{ width: `${Math.min(100, swarmBudget.pct)}%`, height: "100%", backgroundColor: swarmBudget.overloaded ? "var(--ttd-meter-bad)" : "var(--ttd-meter-good)" }} />
      </div>
      {swarmBudget.overloaded && (
        <div data-testid="swarm-overload-banner" role="alert" style={{ padding: "4px 8px", borderRadius: 2, backgroundColor: "var(--ttd-cinnabar)", color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 700 }}>
          {uiText(lang, `OVERLOAD: ${swarmBudget.load} / ${swarmBudget.budget} (+${Math.max(0, swarmBudget.load - swarmBudget.budget)} excess) — reverse-priority colonies trimmed in combat.`, `QUÁ TẢI: ${swarmBudget.load} / ${swarmBudget.budget} (vượt ${Math.max(0, swarmBudget.load - swarmBudget.budget)}) — các bầy cuối sẽ bị cắt giảm.`, `超载：${swarmBudget.load} / ${swarmBudget.budget}（超出 ${Math.max(0, swarmBudget.load - swarmBudget.budget)}）——低优先级虫群将被削减。`)}
        </div>
      )}
    </section>
  );

  const renderCareSlot = (col: ExtendedColonyDto) => {
    const isDormant = col.mode.toLowerCase() === "dormant";
    return (
      <div style={FILTER_ROW_STYLE}>
        <select
          className="ttd-input" value={col.mode} disabled={busy || Boolean(col.heirloom_locked)}
          aria-label={`Colony mode for ${col.name}`}
          onChange={(ev) => {
            const nextMode = ev.currentTarget.value;
            if (isDormant && nextMode !== "dormant") { setArmedAction(`wake:${col.colony_id}:${nextMode}`); return; }
            void onColonyOp("set_colony_mode", col.colony_id, nextMode);
          }}
          style={{ maxWidth: 140 }}
        >
          {COLONY_MODES.map((m) => <option key={m} value={m}>{humanizeSlug(m)}</option>)}
        </select>

        {isDormant && armedAction?.startsWith(`wake:${col.colony_id}:`) && (() => {
          const wakeMode = armedAction.slice(`wake:${col.colony_id}:`.length);
          return (
            <>
              <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy} data-testid={`btn-confirm-wake-${col.colony_id}`} onClick={() => { setArmedAction(null); if (wakeMode === "deploy") { const act = buildColonyDeployAction(col); void onColonyOp(act.op, act.colonyId, act.targetId, act.valueI32, act.valueBool); } else { void onColonyOp("set_colony_mode", col.colony_id, wakeMode); } }}>
                {uiText(lang, "Confirm Wake (1s lock)", "Xác nhận thức (khóa 1q)", "确认唤醒（锁1季）")}
              </button>
              <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setArmedAction(null)}>{uiText(lang, "Cancel", "Hủy", "取消")}</button>
            </>
          );
        })()}

        <button type="button" className={`ttd-btn ttd-btn-compact ${col.stone_substitute ? "ttd-btn-active" : ""}`} disabled={busy} onClick={() => void onColonyOp("set_colony_stone_substitute", col.colony_id, null, null, !col.stone_substitute)}>
          <InlineSymbol id="linh_thach" size={14} gapRight={4} />
          {uiText(lang, "LT Feed", "Dùng LT", "灵石代喂")}
        </button>
      </div>
    );
  };

  const renderDeploySlot = (col: ExtendedColonyDto) => {
    const isDormant = col.mode.toLowerCase() === "dormant";
    const depDisabled = busy || col.heirloom_locked === true || isDormant;
    const currentDeploy = deployDrafts[col.colony_id] ?? col.deploy_count ?? (col.deployed ? col.population : 0);
    const maxFit = Math.min(col.population, Math.max(0, swarmBudget.budget - (swarmBudget.load - (col.deployed ? currentDeploy : 0))));
    const presets = computeDeployPresets(col.population, col.n_deploy_min ?? 5, maxFit);
    const breedTarget = breedTargets[col.colony_id] ?? col.breed_target ?? Math.max(10, col.population);
    const draftDeploy = (nextVal: number) => {
      const clamped = Math.max(0, Math.min(col.population, Math.round(nextVal)));
      setDeployDrafts((prev) => ({ ...prev, [col.colony_id]: clamped }));
    };
    const commitDeploy = (nextVal: number) => {
      const clamped = Math.max(0, Math.min(col.population, Math.round(nextVal)));
      setDeployDrafts((prev) => ({ ...prev, [col.colony_id]: clamped }));
      void onColonyOp("set_colony_deploy", col.colony_id, null, clamped, clamped > 0);
    };

    return (
      <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
        <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
          <input
            type="range" min={0} max={Math.max(0, col.population)} step={1} value={currentDeploy}
            disabled={depDisabled} data-testid={`colony-deploy-slider-${col.colony_id}`}
            aria-label={`Deploy count for ${col.name}`} style={{ flex: 1 }}
            onChange={(ev) => draftDeploy(Number(ev.currentTarget.value))}
            onPointerUp={(ev) => commitDeploy(Number(ev.currentTarget.value))}
            onKeyUp={(ev) => {
              if (ev.key === "ArrowLeft" || ev.key === "ArrowRight" || ev.key === "ArrowUp" || ev.key === "ArrowDown" || ev.key === "Home" || ev.key === "End" || ev.key === "Enter") {
                commitDeploy(Number(ev.currentTarget.value));
              }
            }}
            onBlur={(ev) => commitDeploy(Number(ev.currentTarget.value))}
          />
          <input
            type="number" min={0} max={Math.max(0, col.population)} value={currentDeploy}
            disabled={depDisabled} className="ttd-input" style={{ flex: "none", width: 72 }}
            aria-label={`Deploy numeric count for ${col.name}`}
            onChange={(ev) => draftDeploy(Number(ev.currentTarget.value) || 0)}
            onBlur={(ev) => commitDeploy(Number(ev.currentTarget.value) || 0)}
            onKeyDown={(ev) => { if (ev.key === "Enter") commitDeploy(Number(ev.currentTarget.value) || 0); }}
          />
        </div>
        <div style={FILTER_ROW_STYLE} data-testid={`colony-deploy-presets-${col.colony_id}`}>
          {presets.map((p) => (
            <button key={p.id} type="button" className={`ttd-btn ttd-btn-compact ${currentDeploy === p.value ? "ttd-btn-active" : ""}`} disabled={depDisabled} data-testid={`btn-deploy-preset-${p.id}-${col.colony_id}`} onClick={() => commitDeploy(p.value)}>
              {p.label}
            </button>
          ))}
        </div>
        <label style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          <span>{uiText(lang, "Breed Target:", "Mục tiêu:", "繁殖目标：")}</span>
          <input type="number" min={0} max={10000} value={breedTarget} className="ttd-input" style={{ flex: "none", width: 64 }} aria-label={uiText(lang, "Breed target", "Mục tiêu sinh sản", "繁殖目标")} onChange={(ev) => setBreedTargets((prev) => ({ ...prev, [col.colony_id]: Math.max(0, Math.min(10000, Math.trunc(Number(ev.target.value) || 0))) }))} />
          <button type="button" className="ttd-wood-btn" disabled={busy} onClick={() => void onColonyOp("set_colony_breed_target", col.colony_id, null, breedTarget)}>{uiText(lang, "Set", "Đặt", "设定")}</button>
        </label>
      </div>
    );
  };

  const renderActionsSlot = (col: ExtendedColonyDto) => {
    const isDormant = col.mode.toLowerCase() === "dormant";
    const canCull = col.population > 1;
    const maxKeep = Math.max(1, col.population - 1);
    const clampedKeep = Math.max(1, Math.min(maxKeep, Math.trunc(cullKeep[col.colony_id] ?? Math.min(10, maxKeep))));
    const removeCount = Math.max(0, col.population - clampedKeep);
    const cullPresets = computeCullPresets(col.population);
    const evolveMin = getColonyEvolveMinCount(col.realm_index ?? 0);
    const atMaxTier = evolveMin === null;
    const belowPop = evolveMin !== null && col.population < evolveMin;
    const evolveReason = atMaxTier
      ? uiText(lang, "Already at apex evolution tier.", "Đã đạt cấp tiến hóa tối đa.", "已达最高进化阶位。")
      : isDormant ? uiText(lang, "Wake the swarm before evolving.", "Hãy đánh thức trùng bầy trước khi tiến hóa.", "请先唤醒虫群后再进化。")
        : belowPop && evolveMin !== null ? uiText(lang, `Requires ${evolveMin} swarm population (have ${col.population}).`, `Cần ${evolveMin} cá thể (hiện có ${col.population}).`, `需要 ${evolveMin} 只虫群（当前 ${col.population}）。`) : null;

    return (
      <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
        <div style={FILTER_ROW_STYLE}>
          <span style={{ display: "inline-flex" }} {...(evolveReason !== null ? createTooltipTriggerProps<HTMLSpanElement>({ entityKey: `ui:colony:evolve_reason:${col.colony_id}`, inlineFallback: buildInlineTooltip(`ui:colony:evolve_reason:${col.colony_id}`, uiText(lang, "Evolution Locked", "Chưa thể tiến hóa", "暂无法进化"), evolveReason) }) : {})}>
            <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy || evolveReason !== null} data-testid={`btn-evolve-swarm-${col.colony_id}`} onClick={() => setEvolveModalForId(col.colony_id)}>
              {uiText(lang, "Devouring Evolution…", "Tiến hóa…", "吞噬进化…")}
            </button>
          </span>

          {armedAction === `cull:${col.colony_id}` && canCull ? (
            <>
              <div style={FILTER_ROW_STYLE} data-testid={`cull-presets-${col.colony_id}`}>
                {cullPresets.map((cp) => (
                  <button key={cp.label} type="button" className="ttd-wood-btn" disabled={busy} style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} onClick={() => setCullKeep((prev) => ({ ...prev, [col.colony_id]: cp.keep }))}>{cp.label}</button>
                ))}
              </div>
              <label style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                <span>{uiText(lang, "Keep:", "Giữ lại:", "保留：")}</span>
                <input type="number" min={1} max={maxKeep} value={clampedKeep} className="ttd-input" style={{ flex: "none", width: 58 }} aria-label={uiText(lang, "Keep count", "Số giữ lại", "保留数量")} onChange={(ev) => { const p = Number(ev.target.value); setCullKeep((prev) => ({ ...prev, [col.colony_id]: Number.isFinite(p) ? Math.max(1, Math.min(maxKeep, Math.trunc(p))) : 1 })); }} />
                <span>{uiText(lang, `(remove ${removeCount})`, `(loại ${removeCount})`, `(裁减 ${removeCount})`)}</span>
              </label>
              <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy || removeCount <= 0} data-testid={`btn-confirm-cull-${col.colony_id}`} onClick={() => { setArmedAction(null); void onColonyOp("cull_colony", col.colony_id, null, clampedKeep); }}>{uiText(lang, "Confirm Cull", "Xác nhận loại", "确认裁减")}</button>
              <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setArmedAction(null)}>{uiText(lang, "Cancel", "Hủy", "取消")}</button>
            </>
          ) : (
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || !canCull} onClick={() => setArmedAction(`cull:${col.colony_id}`)}>{uiText(lang, "Cull…", "Loại bớt…", "裁减…")}</button>
          )}

          {armedAction === `disband:${col.colony_id}` ? (
            <>
              <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy} data-testid={`btn-confirm-disband-${col.colony_id}`} onClick={() => { setArmedAction(null); void onColonyOp("disband_colony", col.colony_id); }}>{uiText(lang, "Confirm Disband", "Xác nhận giải tán", "确认解散")}</button>
              <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setArmedAction(null)}>{uiText(lang, "Cancel", "Hủy", "取消")}</button>
            </>
          ) : (
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setArmedAction(`disband:${col.colony_id}`)}>{uiText(lang, "Disband", "Giải tán", "解散")}</button>
          )}
        </div>
        {evolveReason !== null && <div data-testid={`colony-evolve-reason-${col.colony_id}`} style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>{evolveReason}</div>}
      </div>
    );
  };

  if (colonies.length === 0) {
    return (
      <div style={{ display: "flex", flexDirection: "column", gap: 10, flex: 1, minHeight: 0 }} data-testid="insects-tab-panel">
        {broodBanner}
        <BeastsEmptyState kind="colonies" isWide={isWide} lang={lang} testId="colonies-empty" />
      </div>
    );
  }

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 10, flex: 1, minHeight: 0, overflow: "hidden" }} data-testid="insects-tab-panel">
      {broodBanner}
      {budgetStrip}
      <div style={{ display: "grid", gridTemplateColumns: isWide ? "minmax(0, 420px) minmax(0, 1fr)" : "minmax(0, 1fr)", gap: 10, flex: 1, minHeight: 0, overflow: "hidden" }}>
        <section className="ttd-v1-inset" style={{ display: "flex", flexDirection: "column", gap: 8, padding: "8px 10px", minHeight: 0, overflowY: "auto" }}>
          <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, textTransform: "uppercase", letterSpacing: "0.04em", color: "var(--ttd-ink-dark)" }}>
            {uiText(lang, "Colony Priority Roster", "Thứ Tự Ưu Tiên Trùng Bầy", "虫群优先级名录")} ({colonies.length})
          </span>
          <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
          <UncontrolledTextInput
            id="colonies-search-input" className="ttd-input" type="search"
            ariaLabel={uiText(lang, "Search insect colonies", "Tìm trùng bầy", "搜索虫群")}
            placeholder={uiText(lang, "Search colonies...", "Tìm trùng bầy...", "搜索虫群...")}
            debounceMs={80} onDebouncedChange={(raw) => setSearchQuery(raw)}
          />
          <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
            {filteredColonies.map((col, idx) => {
              const origIdx = colonies.findIndex((c) => c.colony_id === col.colony_id);
              const safeOrigIdx = origIdx >= 0 ? origIdx : idx;
              return (
                <ColonyRosterCard
                  key={col.colony_id} colony={col} index={idx} total={filteredColonies.length}
                  selected={selectedColony?.colony_id === col.colony_id} lang={lang} busy={busy}
                  onSelect={() => setSelectedColonyId(col.colony_id)}
                  onMoveUp={() => {
                    const prevCol = idx > 0 ? filteredColonies[idx - 1] : undefined;
                    const targetOrig = prevCol !== undefined ? colonies.findIndex((c) => c.colony_id === prevCol.colony_id) : Math.max(0, safeOrigIdx - 1);
                    void onColonyOp("reorder_colony", col.colony_id, null, Math.max(0, targetOrig >= 0 ? targetOrig : safeOrigIdx - 1));
                  }}
                  onMoveDown={() => {
                    const nextCol = idx + 1 < filteredColonies.length ? filteredColonies[idx + 1] : undefined;
                    const targetOrig = nextCol !== undefined ? colonies.findIndex((c) => c.colony_id === nextCol.colony_id) : Math.min(colonies.length - 1, safeOrigIdx + 1);
                    void onColonyOp("reorder_colony", col.colony_id, null, Math.min(colonies.length - 1, targetOrig >= 0 ? targetOrig : safeOrigIdx + 1));
                  }}
                />
              );
            })}
          </div>
        </section>

        <div style={{ overflowY: "auto", minHeight: 0 }}>
          {selectedColony !== null && (
            <ColonyDetailPane
              colony={selectedColony} pinned={pinnedIds?.has(selectedColony.colony_id) ?? false}
              deployCount={deployDrafts[selectedColony.colony_id] ?? selectedColony.deploy_count ?? (selectedColony.deployed ? selectedColony.population : 0)}
              lang={lang} busy={busy}
              {...(onTogglePin ? { onPin: () => onTogglePin(selectedColony.colony_id) } : {})}
              careSlot={renderCareSlot(selectedColony)} deploySlot={renderDeploySlot(selectedColony)}
              actionsSlot={renderActionsSlot(selectedColony)}
            />
          )}
        </div>
      </div>

      {evolveTargetCol !== null && (
        <CompanionAdvanceModal
          kind="colony" targetName={evolveTargetCol.name} materials={advanceMaterials}
          selectedCounts={selectedEvolveCounts} targetReqLt={evolveTargetCol.evolve_value_req ?? 120}
          fuelLt={evolveTargetCol.evolve_fuel_lt ?? 30} dtoSovereignPct={evolveTargetCol.p_sovereign ?? null}
          lang={lang} busy={busy} onAdjust={adjustEvolveMaterial}
          onClose={() => setEvolveModalForId(null)}
          onConfirm={() => {
            if (selectedEvolveIds.length === 0) return;
            const cid = evolveTargetCol.colony_id;
            setEvolveModalForId(null);
            void onColonyOp("evolve_swarm", cid, null, null, null, selectedEvolveIds);
          }}
        />
      )}
    </div>
  );
}
