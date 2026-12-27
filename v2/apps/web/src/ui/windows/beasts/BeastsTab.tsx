/**
 * Spirit Beasts tab for the v1-faithful Companions window (`BST-03`, `BST-08`, `BST-09`, `BST-11`, `BST-12`).
 *
 * Uses a `420px` left roster (`BeastRosterCard` + `BeastsSearch`) paired with a right
 * 4-inset `BeastDetailPane` on wide desktop (`> 1500px`), collapsing to 1 column on
 * narrower viewports. Empty state delegates to `BeastsEmptyState`.
 */

import { useEffect, useMemo, useState } from "react";
import type { BeastDto, ItemCardDto } from "@ttd/bridge-types";
import { playGameSfx } from "../../../audio/ui_cues.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  FILTER_ROW_STYLE,
  InlineSymbol,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  expandMaterialCounts,
  filterBeastsByQuery,
  reconcileMaterialCounts,
  resolveValidBeastFeedId,
} from "./beasts_logic.js";
import { BeastDetailPane } from "./BeastDetailPane.js";
import { BeastsEmptyState } from "./BeastsEmptyState.js";
import { BeastRosterCard } from "./BeastRosterCard.js";

export interface BeastsTabProps {
  readonly beasts: readonly BeastDto[];
  readonly eggItems: readonly ItemCardDto[];
  readonly feedItemIds: readonly string[];
  readonly advanceMaterials?: readonly ItemCardDto[];
  readonly itemNamesById?: ReadonlyMap<string, string>;
  readonly selectedFeed: string;
  readonly isWide?: boolean;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onSelectFeed: (feedId: string) => void;
  readonly onBeastOp: (
    op: string,
    entityId: string,
    targetId?: string | null,
    valueBool?: boolean | null,
    materialIds?: readonly string[],
  ) => Promise<boolean>;
  readonly onToggleActive: (beast: BeastDto) => void;
}

/** Spirit Beasts tab with v1 2-column roster/detail split and full lifecycle controls. */
export function BeastsTab({
  beasts,
  eggItems,
  feedItemIds,
  advanceMaterials = [],
  itemNamesById,
  selectedFeed,
  isWide = true,
  lang,
  busy,
  onSelectFeed,
  onBeastOp,
  onToggleActive,
}: BeastsTabProps) {
  const [selectedEggId, setSelectedEggId] = useState<string>("");
  const [searchQuery, setSearchQuery] = useState<string>("");
  const [selectedBeastId, setSelectedBeastId] = useState<string | null>(null);
  const [armedAction, setArmedAction] = useState<string | null>(null);
  const [showMaterials, setShowMaterials] = useState<boolean>(false);
  const [selectedFeedByBeast, setSelectedFeedByBeast] = useState<Readonly<Record<string, string>>>({});
  const [selectedAdvanceCounts, setSelectedAdvanceCounts] = useState<Readonly<Record<string, number>>>({});

  const activeEggId =
    selectedEggId.length > 0 && eggItems.some((e) => e.id === selectedEggId)
      ? selectedEggId
      : (eggItems[0]?.id ?? "");

  useEffect(() => {
    setArmedAction(null);
    setSelectedAdvanceCounts({});
  }, [selectedBeastId]);

  useEffect(() => {
    setArmedAction(null);
  }, [beasts]);

  useEffect(() => {
    setSelectedAdvanceCounts((prev) => reconcileMaterialCounts(prev, advanceMaterials));
  }, [advanceMaterials]);

  const filteredBeasts = useMemo(
    () => filterBeastsByQuery(beasts, searchQuery),
    [beasts, searchQuery],
  );

  const selectedBeast = useMemo(() => {
    if (beasts.length === 0) return null;
    if (selectedBeastId !== null) {
      const match = beasts.find((b) => b.entity_id === selectedBeastId);
      if (match !== undefined) return match;
    }
    return filteredBeasts[0] ?? beasts[0] ?? null;
  }, [beasts, filteredBeasts, selectedBeastId]);

  const selectedAdvanceIds = useMemo(
    () => expandMaterialCounts(selectedAdvanceCounts),
    [selectedAdvanceCounts],
  );

  const adjustAdvanceMaterial = (id: string, maxQty: number, nextCount: number): void => {
    const clamped = Math.max(0, Math.min(Math.max(1, Math.floor(maxQty)), Math.floor(nextCount)));
    setSelectedAdvanceCounts((prev) => {
      if (clamped <= 0) {
        if (!(id in prev)) return prev;
        const copy = { ...prev };
        delete copy[id];
        return copy;
      }
      if (prev[id] === clamped) return prev;
      return { ...prev, [id]: clamped };
    });
  };

  const eggBanner = eggItems.length > 0 && (
    <section
      className="ttd-v1-inset"
      style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap", padding: "6px 10px", fontSize: "var(--ttd-text-compact)" }}
      data-testid="beasts-egg-hatch-section"
    >
      <span style={{ color: "var(--ttd-ink-muted)", whiteSpace: "nowrap" }}>
        {uiText(lang, "Beast Eggs:", "Trứng linh thú:", "灵兽蛋：")}
      </span>
      <select
        className="ttd-input"
        value={activeEggId}
        data-testid="beasts-egg-select"
        onChange={(ev) => setSelectedEggId(ev.target.value)}
      >
        {eggItems.map((eg) => (
          <option key={eg.id} value={eg.id}>
            {eg.name}
          </option>
        ))}
      </select>
      <button
        type="button"
        className="ttd-btn ttd-btn-compact ttd-btn-commit"
        disabled={busy || activeEggId.length === 0}
        data-testid="btn-hatch-beast-egg"
        onClick={() =>
          void onBeastOp("hatch_beast", activeEggId).then((ok) => {
            if (ok) playGameSfx("beast_tame");
          })
        }
      >
        {uiText(lang, "Hatch Egg", "Ấp Trứng", "孵化灵兽蛋")}
      </button>
    </section>
  );

  const renderBeastActions = (beast: BeastDto) => {
    const existingNatalOther = beasts.find((b) => b.is_natal && b.entity_id !== beast.entity_id) ?? null;
    const beastFeed = resolveValidBeastFeedId(selectedFeedByBeast[beast.entity_id], selectedFeed, feedItemIds);
    return (
      <div style={FILTER_ROW_STYLE}>
        <span
          style={{ display: "inline-flex" }}
          {...(!beast.hatched
            ? createTooltipTriggerProps<HTMLSpanElement>({
                entityKey: `ui:beast:tab_deploy:${beast.entity_id}`,
                inlineFallback: buildInlineTooltip(
                  `ui:beast:tab_deploy:${beast.entity_id}`,
                  uiText(lang, "Cannot Deploy", "Không thể xuất chiến", "无法出战"),
                  uiText(lang, "Unhatched eggs cannot be deployed.", "Trứng chưa nở không thể xuất chiến.", "未孵化的灵兽蛋无法出战。"),
                ),
              })
            : {})}
        >
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${beast.active_in_combat ? "ttd-btn-active" : ""}`}
            disabled={busy || !beast.hatched}
            onClick={() => onToggleActive(beast)}
          >
            {beast.active_in_combat ? uiText(lang, "Recall", "Thu hồi", "召回") : uiText(lang, "Deploy", "Xuất chiến", "出战")}
          </button>
        </span>

        {beast.is_natal && armedAction === `unbind:${beast.entity_id}` ? (
          <>
            <span
              style={{ display: "inline-flex" }}
              {...createTooltipTriggerProps<HTMLSpanElement>({
                entityKey: `ui:beast:unbind:${beast.entity_id}`,
                inlineFallback: buildInlineTooltip(
                  `ui:beast:unbind:${beast.entity_id}`,
                  uiText(lang, "Unbind Natal Beast", "Giải bản mệnh", "解除本命契约"),
                  uiText(lang, "Peaceful unbind inflicts +5 Heart Demon (Tâm Ma).", "Giải bản mệnh ôn hòa gây +5 Tâm Ma.", "和平解除本命契约将增加 5 点心魔。"),
                ),
              })}
            >
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busy}
                data-testid={`btn-confirm-unbind-natal-${beast.entity_id}`}
                onClick={() => {
                  setArmedAction(null);
                  void onBeastOp("unbind_natal_beast", beast.entity_id, null, false);
                }}
              >
                {uiText(lang, "Confirm Unbind (+5 Tâm Ma)", "Xác nhận giải (+5 Tâm Ma)", "确认解契（+5心魔）")}
              </button>
            </span>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setArmedAction(null)}>
              {uiText(lang, "Cancel", "Hủy", "取消")}
            </button>
          </>
        ) : !beast.is_natal && armedAction === `bind:${beast.entity_id}` ? (
          <>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={busy}
              data-testid={`btn-confirm-bind-natal-${beast.entity_id}`}
              onClick={() => {
                setArmedAction(null);
                void onBeastOp("bind_natal_beast", beast.entity_id, null, true).then((ok) => {
                  if (ok) playGameSfx("beast_tame");
                });
              }}
            >
              {uiText(lang, "Confirm Blood-Soul Contract?", "Xác nhận Huyết Hồn Khế Ước?", "确认血魂契约？")}
            </button>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setArmedAction(null)}>
              {uiText(lang, "Cancel", "Hủy", "取消")}
            </button>
          </>
        ) : (
          <span
            style={{ display: "inline-flex" }}
            {...(!beast.is_natal && (existingNatalOther !== null || beast.loyalty < 70)
              ? createTooltipTriggerProps<HTMLSpanElement>({
                  entityKey: `ui:beast:natal_blocked:${beast.entity_id}`,
                  inlineFallback: buildInlineTooltip(
                    `ui:beast:natal_blocked:${beast.entity_id}`,
                    uiText(lang, "Natal Bond Locked", "Chưa thể lập bản mệnh", "暂无法缔结本命"),
                    existingNatalOther !== null
                      ? uiText(
                          lang,
                          `Natal slot occupied by ${existingNatalOther.name}. Unbind (+5 Heart Demon / Tâm Ma) first.`,
                          `Vị trí bản mệnh đang gắn với ${existingNatalOther.name}. Hãy Giải bản mệnh ôn hòa (+5 Tâm Ma) trước.`,
                          `本命位置已被 ${existingNatalOther.name} 占用。请先和平解除其本命契约（+5心魔）。`,
                        )
                      : uiText(
                          lang,
                          "Requires loyalty >= 70 to bind as natal companion.",
                          "Cần độ trung thành >= 70 để lập khế ước bản mệnh.",
                          "需要忠诚度 >= 70 方可缔结本命契约。",
                        ),
                  ),
                })
              : {})}
          >
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={
                busy ||
                (!beast.is_natal && (existingNatalOther !== null || beast.loyalty < 70))
              }
              data-testid={beast.is_natal ? `btn-unbind-natal-${beast.entity_id}` : `btn-bind-natal-${beast.entity_id}`}
              onClick={() => {
                if (beast.is_natal) setArmedAction(`unbind:${beast.entity_id}`);
                else setArmedAction(`bind:${beast.entity_id}`);
              }}
            >
              {beast.is_natal ? uiText(lang, "Unbind Natal", "Giải bản mệnh", "解除本命") : uiText(lang, "Bind Natal", "Lập bản mệnh", "缔结本命")}
            </button>
          </span>
        )}

        {feedItemIds.length > 0 && (
          <>
            <select
              className="ttd-input"
              style={{ maxWidth: 140 }}
              value={beastFeed}
              disabled={busy}
              aria-label={`Feed item for ${beast.name}`}
              data-testid={`select-beast-feed-${beast.entity_id}`}
              onChange={(ev) => {
                const nextFeed = ev.currentTarget.value;
                setSelectedFeedByBeast((prev) => ({ ...prev, [beast.entity_id]: nextFeed }));
                onSelectFeed(nextFeed);
              }}
            >
              {feedItemIds.map((fid) => (
                <option key={fid} value={fid}>
                  {itemNamesById?.get(fid) ?? uiText(lang, "Spirit Core", "Yêu đan", "妖丹")}
                </option>
              ))}
            </select>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={busy || !beast.hatched || beastFeed.length === 0}
              onClick={() =>
                void onBeastOp("feed_beast_core", beast.entity_id, beastFeed, null, [beastFeed])
              }
            >
              {uiText(lang, "Feed Core", "Cho ăn", "投喂")}
            </button>
          </>
        )}

        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={busy || !beast.hatched}
          onClick={() => void onBeastOp("tend_beast", beast.entity_id)}
        >
          {uiText(lang, "Tend", "Chăm sóc", "照料")}
        </button>

        <span
          style={{ display: "inline-flex" }}
          {...(selectedAdvanceIds.length === 0
            ? createTooltipTriggerProps<HTMLSpanElement>({
                entityKey: `ui:beast:adv_blocked:${beast.entity_id}`,
                inlineFallback: buildInlineTooltip(
                  `ui:beast:adv_blocked:${beast.entity_id}`,
                  uiText(lang, "Advancement Locked", "Chưa thể tiến giai", "暂无法进阶"),
                  uiText(lang, "Select advancement materials below first.", "Chọn nguyên liệu tiến giai bên dưới trước.", "请先选择进阶材料。"),
                ),
              })
            : {})}
        >
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={busy || !beast.hatched || selectedAdvanceIds.length === 0}
            data-testid={`btn-advance-beast-${beast.entity_id}`}
            onClick={() => void onBeastOp("advance_beast", beast.entity_id, null, null, selectedAdvanceIds)}
          >
            {uiText(lang, "Advance", "Tiến giai", "进阶")}
          </button>
        </span>

        <button
          type="button"
          className="ttd-wood-btn"
          aria-expanded={showMaterials}
          onClick={() => setShowMaterials((prev) => !prev)}
        >
          {uiText(
            lang,
            `Materials (${selectedAdvanceIds.length})`,
            `Nguyên liệu (${selectedAdvanceIds.length})`,
            `材料 (${selectedAdvanceIds.length})`,
          )}
        </button>

        {armedAction === `release:${beast.entity_id}` ? (
          <>
            <span
              style={{ display: "inline-flex" }}
              {...(beast.is_natal
                ? createTooltipTriggerProps<HTMLSpanElement>({
                    entityKey: `ui:beast:release:${beast.entity_id}`,
                    inlineFallback: buildInlineTooltip(
                      `ui:beast:release:${beast.entity_id}`,
                      uiText(lang, "Release Natal Beast", "Phóng sinh linh thú bản mệnh", "放生本命灵兽"),
                      uiText(lang, "Inflicts +15 Heart Demon (Tâm Ma) and -10% Cultivation (Tu Vi).", "Gây +15 Tâm Ma và -10% Tu Vi.", "将增加 15 点心魔并损失 10% 修为。"),
                    ),
                  })
                : {})}
            >
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busy}
                data-testid={`btn-confirm-release-${beast.entity_id}`}
                onClick={() => {
                  setArmedAction(null);
                  void onBeastOp("release_beast", beast.entity_id);
                }}
              >
                {beast.is_natal
                  ? uiText(
                      lang,
                      "Confirm Release (+15 Tâm Ma, -10% Tu Vi)",
                      "Xác nhận thả (+15 Tâm Ma, -10% Tu Vi)",
                      "确认放生（+15心魔，-10%修为）",
                    )
                  : uiText(lang, "Confirm Release", "Xác nhận thả", "确认放生")}
              </button>
            </span>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setArmedAction(null)}>
              {uiText(lang, "Cancel", "Hủy", "取消")}
            </button>
          </>
        ) : (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={busy}
            data-testid={`btn-release-${beast.entity_id}`}
            onClick={() => setArmedAction(`release:${beast.entity_id}`)}
          >
            {uiText(lang, "Release", "Phóng sinh", "放生")}
          </button>
        )}
      </div>
    );
  };

  const materialsDrawer = showMaterials && (
    <div
      className="ttd-v1-ground"
      data-testid="beasts-advance-materials-section"
      style={{ padding: 8, borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", display: "flex", flexDirection: "column", gap: 6 }}
    >
      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
        {uiText(
          lang,
          `Advancement Materials (${selectedAdvanceIds.length} selected):`,
          `Nguyên liệu tiến giai (đã chọn ${selectedAdvanceIds.length}):`,
          `进阶材料（已选 ${selectedAdvanceIds.length} 项）：`,
        )}
      </div>
      {advanceMaterials.length === 0 ? (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "No eligible materials/herbs in satchel.", "Chưa có nguyên liệu hoặc linh thảo phù hợp.", "行囊中暂无可用进阶材料。")}
        </div>
      ) : (
        <div style={{ ...FILTER_ROW_STYLE, maxHeight: 96, overflowY: "auto" }}>
          {advanceMaterials.map((mat) => {
            const maxQty = Math.max(1, Math.floor(mat.qty));
            const pickedQty = selectedAdvanceCounts[mat.id] ?? 0;
            const picked = pickedQty > 0;
            return (
              <div key={mat.id} style={{ display: "inline-flex", alignItems: "center", gap: 3 }}>
                <button
                  type="button"
                  className={`ttd-btn ttd-btn-compact ${picked ? "ttd-btn-active" : ""}`}
                  disabled={busy}
                  aria-pressed={picked}
                  data-testid={`btn-beast-adv-mat-${mat.id}`}
                  onClick={() => adjustAdvanceMaterial(mat.id, maxQty, picked ? 0 : 1)}
                >
                  {picked && (
                    <>
                      <InlineSymbol id="check_done" size={14} gapRight={3} />
                      <span>{`${pickedQty}/${maxQty} `}</span>
                    </>
                  )}
                  {mat.name} (×{maxQty})
                </button>
                {maxQty > 1 && (
                  <>
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || pickedQty <= 0} onClick={() => adjustAdvanceMaterial(mat.id, maxQty, pickedQty - 1)}>-</button>
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || pickedQty >= maxQty} onClick={() => adjustAdvanceMaterial(mat.id, maxQty, pickedQty + 1)}>+</button>
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || pickedQty >= maxQty} onClick={() => adjustAdvanceMaterial(mat.id, maxQty, maxQty)}>
                      {uiText(lang, "Max", "Tối đa", "全部")}
                    </button>
                  </>
                )}
              </div>
            );
          })}
        </div>
      )}
    </div>
  );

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
      <div
        style={{
          display: "grid",
          gridTemplateColumns: isWide ? "minmax(0, 420px) minmax(0, 1fr)" : "minmax(0, 1fr)",
          gap: 10,
          flex: 1,
          minHeight: 0,
          overflow: "hidden",
        }}
      >
        <section
          className="ttd-v1-inset"
          style={{ display: "flex", flexDirection: "column", gap: 8, padding: "8px 10px", minHeight: 0, overflowY: "auto" }}
        >
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
            <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, textTransform: "uppercase", letterSpacing: "0.04em", color: "var(--ttd-ink-dark)" }}>
              {uiText(lang, "Spirit Beasts Roster", "Danh Sách Linh Thú", "灵兽名录")} ({beasts.length})
            </span>
          </div>
          <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
          <UncontrolledTextInput
            id="beasts-search-input"
            className="ttd-input"
            type="search"
            ariaLabel={uiText(lang, "Search spirit beasts", "Tìm linh thú", "搜索灵兽")}
            placeholder={uiText(lang, "Search beasts...", "Tìm linh thú...", "搜索灵兽...")}
            debounceMs={80}
            onDebouncedChange={(raw) => setSearchQuery(raw)}
          />
          <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
            {filteredBeasts.map((beast) => (
              <BeastRosterCard
                key={beast.entity_id}
                beast={beast}
                selected={selectedBeast?.entity_id === beast.entity_id}
                lang={lang}
                busy={busy}
                onSelect={() => setSelectedBeastId(beast.entity_id)}
                onToggleActive={() => onToggleActive(beast)}
              />
            ))}
          </div>
        </section>

        <div style={{ overflowY: "auto", minHeight: 0 }}>
          {selectedBeast !== null && (
            <BeastDetailPane
              beast={selectedBeast}
              lang={lang}
              busy={busy}
              onRename={(nextName) => onBeastOp("rename_beast", selectedBeast.entity_id, nextName)}
              actionsSlot={renderBeastActions(selectedBeast)}
              materialsSlot={materialsDrawer}
            />
          )}
        </div>
      </div>
    </div>
  );
}
