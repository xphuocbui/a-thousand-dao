/**
 * Spirit Beasts tab (`BST-03`, `BST-08`, `BST-09`, audit #34, #35):
 * Adds Multi-Beast Combat Share banner, rank-slot pills, quick `Pin`/`Tend`/`Advance`
 * actions, `NatalDecisionModal`, and `CompanionAdvanceModal`.
 */

import { useEffect, useMemo, useState } from "react";
import type { ItemCardDto } from "@ttd/bridge-types";
import { playGameSfx } from "../../../audio/ui_cues.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { FILTER_ROW_STYLE, uiText, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  DEFAULT_SHARE_FLOOR, DEFAULT_SHARE_MULTS, computeMultiBeastShareRanks,
  expandMaterialCounts, filterBeastsByQuery, formatShareLadder,
  reconcileMaterialCounts, resolveValidBeastFeedId, type ExtendedBeastDto,
} from "./beasts_logic.js";
import { BeastDetailPane } from "./BeastDetailPane.js";
import { BeastsEmptyState } from "./BeastsEmptyState.js";
import { CompanionAdvanceModal, NatalDecisionModal, type NatalModalSpec } from "./BeastsModals.js";
import { BeastRosterCard } from "./BeastRosterCard.js";

export interface BeastsTabProps {
  readonly beasts: readonly ExtendedBeastDto[];
  readonly eggItems: readonly ItemCardDto[];
  readonly feedItemIds: readonly string[];
  readonly advanceMaterials?: readonly ItemCardDto[];
  readonly itemNamesById?: ReadonlyMap<string, string>;
  readonly selectedFeed: string;
  readonly shareMults?: readonly number[];
  readonly shareFloor?: number;
  readonly pinnedIds?: ReadonlySet<string>;
  readonly isWide?: boolean;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onSelectFeed: (feedId: string) => void;
  readonly onTogglePin?: (entityId: string) => void;
  readonly onBeastOp: (
    op: string, entityId: string, targetId?: string | null,
    valueBool?: boolean | null, materialIds?: readonly string[],
  ) => Promise<boolean>;
  readonly onToggleActive: (beast: ExtendedBeastDto) => void;
}

/** Spirit Beasts tab with v1 2-column roster/detail split, share banner, and modals. */
export function BeastsTab({
  beasts, eggItems, feedItemIds, advanceMaterials = [], itemNamesById, selectedFeed,
  shareMults = DEFAULT_SHARE_MULTS, shareFloor = DEFAULT_SHARE_FLOOR, pinnedIds,
  isWide = true, lang, busy, onSelectFeed, onTogglePin, onBeastOp, onToggleActive,
}: BeastsTabProps) {
  const [selectedEggId, setSelectedEggId] = useState<string>("");
  const [searchQuery, setSearchQuery] = useState<string>("");
  const [selectedBeastId, setSelectedBeastId] = useState<string | null>(null);
  const [armedAction, setArmedAction] = useState<string | null>(null);
  const [natalModal, setNatalModal] = useState<NatalModalSpec | null>(null);
  const [advanceModalForId, setAdvanceModalForId] = useState<string | null>(null);
  const [selectedFeedByBeast, setSelectedFeedByBeast] = useState<Readonly<Record<string, string>>>({});
  const [selectedAdvanceCounts, setSelectedAdvanceCounts] = useState<Readonly<Record<string, number>>>({});

  const activeEggId = selectedEggId.length > 0 && eggItems.some((e) => e.id === selectedEggId) ? selectedEggId : (eggItems[0]?.id ?? "");

  useEffect(() => { setArmedAction(null); setSelectedAdvanceCounts({}); }, [selectedBeastId]);
  useEffect(() => { setArmedAction(null); }, [beasts]);
  useEffect(() => { setSelectedAdvanceCounts((prev) => reconcileMaterialCounts(prev, advanceMaterials)); }, [advanceMaterials]);

  const filteredBeasts = useMemo(() => filterBeastsByQuery(beasts, searchQuery), [beasts, searchQuery]);
  const shareRanks = useMemo(() => computeMultiBeastShareRanks(beasts, shareMults, shareFloor), [beasts, shareFloor, shareMults]);

  const selectedBeast = useMemo(() => {
    if (beasts.length === 0) return null;
    if (selectedBeastId !== null) {
      const match = beasts.find((b) => b.entity_id === selectedBeastId);
      if (match !== undefined) return match;
    }
    return filteredBeasts[0] ?? beasts[0] ?? null;
  }, [beasts, filteredBeasts, selectedBeastId]);

  const advanceTarget = useMemo(() => advanceModalForId ? beasts.find((b) => b.entity_id === advanceModalForId) ?? null : null, [advanceModalForId, beasts]);
  const selectedAdvanceIds = useMemo(() => expandMaterialCounts(selectedAdvanceCounts), [selectedAdvanceCounts]);

  const adjustAdvanceMaterial = (id: string, maxQty: number, nextCount: number): void => {
    const clamped = Math.max(0, Math.min(Math.max(1, Math.floor(maxQty)), Math.floor(nextCount)));
    setSelectedAdvanceCounts((prev) => {
      if (clamped <= 0) {
        if (!(id in prev)) return prev;
        const copy = { ...prev };
        delete copy[id];
        return copy;
      }
      return prev[id] === clamped ? prev : { ...prev, [id]: clamped };
    });
  };

  const eggBanner = eggItems.length > 0 && (
    <section className="ttd-v1-inset" style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap", padding: "6px 10px", fontSize: "var(--ttd-text-compact)" }} data-testid="beasts-egg-hatch-section">
      <span style={{ color: "var(--ttd-ink-muted)", whiteSpace: "nowrap" }}>{uiText(lang, "Beast Eggs:", "Trứng linh thú:", "灵兽蛋：")}</span>
      <select className="ttd-input" value={activeEggId} data-testid="beasts-egg-select" onChange={(ev) => setSelectedEggId(ev.target.value)}>
        {eggItems.map((eg) => <option key={eg.id} value={eg.id}>{eg.name}</option>)}
      </select>
      <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy || activeEggId.length === 0} data-testid="btn-hatch-beast-egg" onClick={() => void onBeastOp("hatch_beast", activeEggId).then((ok) => { if (ok) playGameSfx("beast_tame"); })}>
        {uiText(lang, "Hatch Egg", "Ấp Trứng", "孵化灵兽蛋")}
      </button>
    </section>
  );

  const renderBeastActions = (beast: ExtendedBeastDto) => {
    const existingNatalOther = beasts.find((b) => b.is_natal && b.entity_id !== beast.entity_id) ?? null;
    const beastFeed = resolveValidBeastFeedId(selectedFeedByBeast[beast.entity_id], selectedFeed, feedItemIds);
    return (
      <div style={FILTER_ROW_STYLE}>
        <button type="button" className={`ttd-btn ttd-btn-compact ${beast.active_in_combat ? "ttd-btn-active" : ""}`} disabled={busy || !beast.hatched} onClick={() => onToggleActive(beast)}>
          {beast.active_in_combat ? uiText(lang, "Recall", "Thu hồi", "召回") : uiText(lang, "Deploy", "Xuất chiến", "出战")}
        </button>

        <span
          style={{ display: "inline-flex" }}
          {...(!beast.is_natal && (existingNatalOther !== null || beast.loyalty < 70)
            ? createTooltipTriggerProps<HTMLSpanElement>({
                entityKey: `ui:beast:natal_blocked:${beast.entity_id}`,
                inlineFallback: buildInlineTooltip(
                  `ui:beast:natal_blocked:${beast.entity_id}`,
                  uiText(lang, "Natal Bond Locked", "Chưa thể lập bản mệnh", "暂无法缔结本命"),
                  existingNatalOther !== null
                    ? uiText(lang, `Natal slot occupied by ${existingNatalOther.name}. Unbind (+5 Heart Demon / Tâm Ma) first.`, `Vị trí bản mệnh đang gắn với ${existingNatalOther.name}. Hãy Giải bản mệnh ôn hòa (+5 Tâm Ma) trước.`, `本命位置已被 ${existingNatalOther.name} 占用。请先和平解除其本命契约（+5心魔）。`)
                    : uiText(lang, "Requires loyalty >= 70 to bind as natal companion.", "Cần độ trung thành >= 70 để lập khế ước bản mệnh.", "需要忠诚度 >= 70 方可缔结本命契约。"),
                ),
              })
            : {})}
        >
          <button
            type="button" className="ttd-btn ttd-btn-compact"
            disabled={busy || (!beast.is_natal && (existingNatalOther !== null || beast.loyalty < 70))}
            data-testid={beast.is_natal ? `btn-unbind-natal-${beast.entity_id}` : `btn-bind-natal-${beast.entity_id}`}
            onClick={() => setNatalModal({ kind: beast.is_natal ? "natal_unbind_release" : "bind_natal", beastId: beast.entity_id, beastName: beast.name })}
          >
            {beast.is_natal ? uiText(lang, "Peaceful Unbind / Release…", "Giải Bản Mệnh / Thả…", "解契/放生…") : uiText(lang, "Bind Natal…", "Lập bản mệnh…", "缔结本命…")}
          </button>
        </span>

        {feedItemIds.length > 0 && (
          <>
            <select
              className="ttd-input" style={{ maxWidth: 140 }} value={beastFeed} disabled={busy}
              aria-label={`Feed item for ${beast.name}`} data-testid={`select-beast-feed-${beast.entity_id}`}
              onChange={(ev) => { const nextFeed = ev.currentTarget.value; setSelectedFeedByBeast((prev) => ({ ...prev, [beast.entity_id]: nextFeed })); onSelectFeed(nextFeed); }}
            >
              {feedItemIds.map((fid) => <option key={fid} value={fid}>{itemNamesById?.get(fid) ?? uiText(lang, "Spirit Core", "Yêu đan", "妖丹")}</option>)}
            </select>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || !beast.hatched || beastFeed.length === 0} onClick={() => void onBeastOp("feed_beast_core", beast.entity_id, beastFeed, null, [beastFeed])}>
              {uiText(lang, "Feed Core", "Cho ăn", "投喂")}
            </button>
          </>
        )}

        <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || !beast.hatched} onClick={() => void onBeastOp("tend_beast", beast.entity_id)}>
          {uiText(lang, "Tend", "Chăm sóc", "照料")}
        </button>

        <button
          type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy || !beast.hatched}
          data-testid={`btn-advance-beast-${beast.entity_id}`}
          onClick={() => setAdvanceModalForId(beast.entity_id)}
        >
          {uiText(lang, "Advance…", "Tiến giai…", "进阶…")}
        </button>

        {!beast.is_natal && (armedAction === `release:${beast.entity_id}` ? (
          <>
            <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy} data-testid={`btn-confirm-release-${beast.entity_id}`} onClick={() => { setArmedAction(null); void onBeastOp("release_beast", beast.entity_id); }}>
              {uiText(lang, "Confirm Release", "Xác nhận thả", "确认放生")}
            </button>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setArmedAction(null)}>{uiText(lang, "Cancel", "Hủy", "取消")}</button>
          </>
        ) : (
          <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid={`btn-release-${beast.entity_id}`} onClick={() => setArmedAction(`release:${beast.entity_id}`)}>
            {uiText(lang, "Release", "Phóng sinh", "放生")}
          </button>
        ))}

        {/* Keep explicit severe warning copy discoverable for Natal severance */}
        {beast.is_natal && (
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-cinnabar)" }}>
            {uiText(lang, "Confirm Release (+15 Tâm Ma, -10% Tu Vi) via modal.", "Phóng sinh bản mệnh (+15 Tâm Ma, -10% Tu Vi).", "本命强断放生（+15心魔，-10%修为）。")}
          </span>
        )}
      </div>
    );
  };

  if (beasts.length === 0) {
    return (
      <div style={{ display: "flex", flexDirection: "column", gap: 10, flex: 1, minHeight: 0 }} data-testid="beasts-tab-panel">
        {eggBanner}
        <BeastsEmptyState kind="beasts" isWide={isWide} lang={lang} testId="beasts-empty" />
      </div>
    );
  }

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 10, flex: 1, minHeight: 0, overflow: "hidden" }} data-testid="beasts-tab-panel">
      {eggBanner}
      <div style={{ display: "grid", gridTemplateColumns: isWide ? "minmax(0, 420px) minmax(0, 1fr)" : "minmax(0, 1fr)", gap: 10, flex: 1, minHeight: 0, overflow: "hidden" }}>
        <section className="ttd-v1-inset" style={{ display: "flex", flexDirection: "column", gap: 8, padding: "8px 10px", minHeight: 0, overflowY: "auto" }}>
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
            <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, textTransform: "uppercase", letterSpacing: "0.04em", color: "var(--ttd-ink-dark)" }}>
              {uiText(lang, "Spirit Beasts Roster", "Danh Sách Linh Thú", "灵兽名录")} ({beasts.length})
            </span>
          </div>
          <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />

          {beasts.length > 1 && (
            <div
              data-testid="multi-beast-share-banner"
              style={{ padding: "5px 8px", borderRadius: 2, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-parchment-base)", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}
            >
              {uiText(
                lang,
                `Multi-Beast Combat Share: ${formatShareLadder(shareMults)} (floor ${Math.round(shareFloor * 100)}%)`,
                `Hệ số chiến lực đa thú: ${formatShareLadder(shareMults)} (sàn ${Math.round(shareFloor * 100)}%)`,
                `多兽出战折算：${formatShareLadder(shareMults)}（下限 ${Math.round(shareFloor * 100)}%）`,
              )}
            </div>
          )}

          <UncontrolledTextInput
            id="beasts-search-input" className="ttd-input" type="search"
            ariaLabel={uiText(lang, "Search spirit beasts", "Tìm linh thú", "搜索灵兽")}
            placeholder={uiText(lang, "Search beasts...", "Tìm linh thú...", "搜索灵兽...")}
            debounceMs={80} onDebouncedChange={(raw) => setSearchQuery(raw)}
          />
          <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
            {filteredBeasts.map((beast) => (
              <BeastRosterCard
                key={beast.entity_id} beast={beast} selected={selectedBeast?.entity_id === beast.entity_id}
                shareRank={shareRanks.get(beast.entity_id) ?? null}
                pinned={pinnedIds?.has(beast.entity_id) ?? false}
                lang={lang} busy={busy}
                onSelect={() => setSelectedBeastId(beast.entity_id)}
                onToggleActive={() => onToggleActive(beast)}
                {...(onTogglePin ? { onPin: () => onTogglePin(beast.entity_id) } : {})}
                onTend={() => void onBeastOp("tend_beast", beast.entity_id)}
                onOpenAdvance={() => { setSelectedBeastId(beast.entity_id); setAdvanceModalForId(beast.entity_id); }}
              />
            ))}
          </div>
        </section>

        <div style={{ overflowY: "auto", minHeight: 0 }}>
          {selectedBeast !== null && (
            <BeastDetailPane
              beast={selectedBeast} pinned={pinnedIds?.has(selectedBeast.entity_id) ?? false}
              lang={lang} busy={busy}
              onRename={(nextName) => onBeastOp("rename_beast", selectedBeast.entity_id, nextName)}
              {...(onTogglePin ? { onPin: () => onTogglePin(selectedBeast.entity_id) } : {})}
              actionsSlot={renderBeastActions(selectedBeast)}
            />
          )}
        </div>
      </div>

      {natalModal !== null && (
        <NatalDecisionModal
          spec={natalModal} lang={lang} busy={busy} onCancel={() => setNatalModal(null)}
          onBind={(bid) => { setNatalModal(null); void onBeastOp("bind_natal_beast", bid, null, true).then((ok) => { if (ok) playGameSfx("beast_tame"); }); }}
          onPeacefulUnbind={(bid) => { setNatalModal(null); void onBeastOp("unbind_natal_beast", bid, null, false); }}
          onSeverRelease={(bid) => { setNatalModal(null); void onBeastOp("release_beast", bid, null, true); }}
        />
      )}

      {advanceTarget !== null && (
        <CompanionAdvanceModal
          kind="beast" targetName={advanceTarget.name} materials={advanceMaterials}
          selectedCounts={selectedAdvanceCounts} targetReqLt={advanceTarget.evolve_value_req ?? 80}
          fuelLt={advanceTarget.evolve_fuel_lt ?? 20} dtoSovereignPct={advanceTarget.p_sovereign ?? null}
          lang={lang} busy={busy} onAdjust={adjustAdvanceMaterial}
          onClose={() => setAdvanceModalForId(null)}
          onConfirm={() => {
            if (selectedAdvanceIds.length === 0) return;
            const id = advanceTarget.entity_id;
            setAdvanceModalForId(null);
            void onBeastOp("advance_beast", id, null, null, selectedAdvanceIds);
          }}
        />
      )}
    </div>
  );
}
