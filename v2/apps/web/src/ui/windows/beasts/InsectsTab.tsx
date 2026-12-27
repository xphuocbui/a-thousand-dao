/**
 * Insect Colonies tab for the v1-faithful Companions window (`BST-03`, `BST-10`, `BST-11`, `BST-12`).
 *
 * Uses a `420px` left `Colony Priority Roster` (`ColonyRosterCard` w/ `↑`/`↓`) paired
 * with a right 4-inset `ColonyDetailPane` on wide desktop (`> 1500px`). Empty state
 * delegates to `BeastsEmptyState`.
 */

import { useEffect, useMemo, useState } from "react";
import type { InsectColonyDto, ItemCardDto } from "@ttd/bridge-types";
import { playGameSfx } from "../../../audio/ui_cues.js";
import {
  FILTER_ROW_STYLE,
  InlineSymbol,
  formatRealm,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  COLONY_MODES,
  buildColonyDeployAction,
  expandMaterialCounts,
  formatColonyRealmSuffix as formatColonyRealmSuffixCore,
  getColonyEvolveMinCount,
  reconcileMaterialCounts,
} from "./beasts_logic.js";
import { BeastsEmptyState } from "./BeastsEmptyState.js";
import { ColonyDetailPane } from "./ColonyDetailPane.js";
import { ColonyRosterCard } from "./ColonyRosterCard.js";

export { COLONY_MODES, buildColonyDeployAction };

/** Formats optional colony realm suffix — strictly omits realm when `realm_index === null` (`RC608-P1-22`). */
export function formatColonyRealmSuffix(realmIndex: number | null, lang: UiLang): string {
  return formatColonyRealmSuffixCore(realmIndex, (idx) => formatRealm(idx, lang));
}

export interface InsectsTabProps {
  readonly colonies: readonly InsectColonyDto[];
  readonly broodItems: readonly ItemCardDto[];
  readonly advanceMaterials?: readonly ItemCardDto[];
  readonly isWide?: boolean;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onColonyOp: (
    op: string,
    colonyId: string,
    targetId?: string | null,
    valueI32?: number | null,
    valueBool?: boolean | null,
    materialIds?: readonly string[],
  ) => Promise<boolean>;
}

/** Insect Colonies tab with v1 2-column priority roster & 4-inset detail split. */
export function InsectsTab({
  colonies,
  broodItems,
  advanceMaterials = [],
  isWide = true,
  lang,
  busy,
  onColonyOp,
}: InsectsTabProps) {
  const [selectedBroodId, setSelectedBroodId] = useState<string>("");
  const [selectedColonyId, setSelectedColonyId] = useState<string | null>(null);
  const [armedAction, setArmedAction] = useState<string | null>(null);
  const [showMaterials, setShowMaterials] = useState<boolean>(false);
  const [cullKeep, setCullKeep] = useState<Readonly<Record<string, number>>>({});
  const [breedTargets, setBreedTargets] = useState<Readonly<Record<string, number>>>({});
  const [selectedEvolveCounts, setSelectedEvolveCounts] = useState<Readonly<Record<string, number>>>({});

  const activeBroodId =
    selectedBroodId.length > 0 && broodItems.some((b) => b.id === selectedBroodId)
      ? selectedBroodId
      : (broodItems[0]?.id ?? "");

  useEffect(() => {
    setArmedAction(null);
    setSelectedEvolveCounts({});
  }, [selectedColonyId]);

  useEffect(() => {
    setArmedAction(null);
  }, [colonies]);

  useEffect(() => {
    setSelectedEvolveCounts((prev) => reconcileMaterialCounts(prev, advanceMaterials));
  }, [advanceMaterials]);

  const selectedColony = useMemo(() => {
    if (colonies.length === 0) return null;
    if (selectedColonyId !== null) {
      const match = colonies.find((c) => c.colony_id === selectedColonyId);
      if (match !== undefined) return match;
    }
    return colonies[0] ?? null;
  }, [colonies, selectedColonyId]);

  const selectedEvolveIds = useMemo(
    () => expandMaterialCounts(selectedEvolveCounts),
    [selectedEvolveCounts],
  );

  const adjustEvolveMaterial = (id: string, maxQty: number, nextCount: number): void => {
    const clamped = Math.max(0, Math.min(Math.max(1, Math.floor(maxQty)), Math.floor(nextCount)));
    setSelectedEvolveCounts((prev) => {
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

  const broodBanner = broodItems.length > 0 && (
    <section
      className="ttd-v1-inset"
      style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap", padding: "6px 10px", fontSize: "var(--ttd-text-compact)" }}
      data-testid="insects-brood-hatch-section"
    >
      <span style={{ color: "var(--ttd-ink-muted)", whiteSpace: "nowrap" }}>
        {uiText(lang, "Brood Items:", "Ổ trùng:", "虫卵：")}
      </span>
      <select
        className="ttd-input"
        value={activeBroodId}
        data-testid="insects-brood-select"
        onChange={(ev) => setSelectedBroodId(ev.target.value)}
      >
        {broodItems.map((br) => (
          <option key={br.id} value={br.id}>
            {br.name}
          </option>
        ))}
      </select>
      <button
        type="button"
        className="ttd-btn ttd-btn-compact ttd-btn-commit"
        disabled={busy || activeBroodId.length === 0}
        data-testid="btn-hatch-insect-brood"
        onClick={() => {
          void onColonyOp("hatch_insect", activeBroodId).then((ok) => {
            if (ok === true) playGameSfx("beast_tame");
          });
        }}
      >
        {uiText(lang, "Hatch Brood", "Ấp Ổ Trùng", "孵化虫卵")}
      </button>
    </section>
  );

  const renderCareSlot = (col: InsectColonyDto) => {
    const isDormant = col.mode.toLowerCase() === "dormant";
    return (
      <div style={FILTER_ROW_STYLE}>
        <select
          className="ttd-input"
          value={col.mode}
          disabled={busy}
          aria-label={`Colony mode for ${col.name}`}
          onChange={(ev) => {
            const nextMode = ev.currentTarget.value;
            if (isDormant && nextMode !== "dormant") {
              setArmedAction(`wake:${col.colony_id}:${nextMode}`);
              return;
            }
            onColonyOp("set_colony_mode", col.colony_id, nextMode);
          }}
          style={{ maxWidth: 140 }}
        >
          {COLONY_MODES.map((m) => (
            <option key={m} value={m}>
              {humanizeSlug(m)}
            </option>
          ))}
        </select>

        {isDormant && armedAction?.startsWith(`wake:${col.colony_id}:`) && (() => {
          const wakeMode = armedAction.slice(`wake:${col.colony_id}:`.length);
          return (
            <>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busy}
                data-testid={`btn-confirm-wake-${col.colony_id}`}
                onClick={() => {
                  setArmedAction(null);
                  if (wakeMode === "deploy") {
                    const act = buildColonyDeployAction(col);
                    onColonyOp(act.op, act.colonyId, act.targetId, act.valueI32, act.valueBool);
                  } else {
                    onColonyOp("set_colony_mode", col.colony_id, wakeMode);
                  }
                }}
              >
                {uiText(lang, "Confirm Wake (1s lock)", "Xác nhận thức (khóa 1q)", "确认唤醒（锁1季）")}
              </button>
              <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setArmedAction(null)}>
                {uiText(lang, "Cancel", "Hủy", "取消")}
              </button>
            </>
          );
        })()}

        <button
          type="button"
          className={`ttd-btn ttd-btn-compact ${col.stone_substitute ? "ttd-btn-active" : ""}`}
          disabled={busy}
          onClick={() =>
            onColonyOp("set_colony_stone_substitute", col.colony_id, null, null, !col.stone_substitute)
          }
        >
          <InlineSymbol id="linh_thach" size={14} gapRight={4} />
          {uiText(lang, "LT Feed", "Dùng LT", "灵石代喂")}
        </button>
      </div>
    );
  };

  const renderDeploySlot = (col: InsectColonyDto) => {
    const isDormant = col.mode.toLowerCase() === "dormant";
    const breedTarget = breedTargets[col.colony_id] ?? col.breed_target ?? Math.max(10, col.population);
    return (
      <div style={FILTER_ROW_STYLE}>
        <button
          type="button"
          className={`ttd-btn ttd-btn-compact ${col.deployed ? "ttd-btn-active" : ""}`}
          disabled={busy}
          onClick={() => {
            if (isDormant && !col.deployed) {
              setArmedAction(`wake:${col.colony_id}:deploy`);
              return;
            }
            const act = buildColonyDeployAction(col);
            onColonyOp(act.op, act.colonyId, act.targetId, act.valueI32, act.valueBool);
          }}
        >
          {col.deployed
            ? uiText(lang, "Deployed", "Đang xuất trận", "已出战")
            : isDormant
              ? uiText(lang, "Wake & Deploy", "Đánh thức", "唤醒并出战")
              : uiText(lang, "Deploy", "Xuất trận", "出战")}
        </button>

        <label style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          <span>{uiText(lang, "Breed Target:", "Mục tiêu:", "繁殖目标：")}</span>
          <input
            type="number"
            min={0}
            max={10000}
            value={breedTarget}
            className="ttd-input"
            style={{ flex: "none", width: 64 }}
            aria-label={uiText(lang, "Breed target", "Mục tiêu sinh sản", "繁殖目标")}
            onChange={(ev) =>
              setBreedTargets((prev) => ({
                ...prev,
                [col.colony_id]: Math.max(0, Math.min(10000, Math.trunc(Number(ev.target.value) || 0))),
              }))
            }
          />
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={busy}
            onClick={() => onColonyOp("set_colony_breed_target", col.colony_id, null, breedTarget)}
          >
            {uiText(lang, "Set", "Đặt", "设定")}
          </button>
        </label>
      </div>
    );
  };

  const renderActionsSlot = (col: InsectColonyDto) => {
    const isDormant = col.mode.toLowerCase() === "dormant";
    const canCull = col.population > 1;
    const maxKeep = Math.max(1, col.population - 1);
    const rawKeep = cullKeep[col.colony_id] ?? Math.min(10, maxKeep);
    const clampedKeep = Math.max(1, Math.min(maxKeep, Math.trunc(rawKeep)));
    const removeCount = Math.max(0, col.population - clampedKeep);
    const evolveMin = getColonyEvolveMinCount(col.realm_index ?? 0);
    const atMaxTier = evolveMin === null;
    const belowPop = evolveMin !== null && col.population < evolveMin;
    const evolveBlocked = busy || isDormant || atMaxTier || belowPop || selectedEvolveIds.length === 0;
    const evolveReason = atMaxTier
      ? uiText(lang, "Already at apex evolution tier.", "Đã đạt cấp tiến hóa tối đa.", "已达最高进化阶位。")
      : isDormant
        ? uiText(lang, "Wake the swarm before evolving.", "Hãy đánh thức trùng bầy trước khi tiến hóa.", "请先唤醒虫群后再进化。")
        : belowPop && evolveMin !== null
          ? uiText(lang, `Requires ${evolveMin} swarm population (have ${col.population}).`, `Cần ${evolveMin} cá thể (hiện có ${col.population}).`, `需要 ${evolveMin} 只虫群（当前 ${col.population}）。`)
          : selectedEvolveIds.length === 0
            ? uiText(lang, "Select evolution materials first.", "Chọn nguyên liệu tiến hóa trước.", "请先选择进化材料。")
            : null;

    return (
      <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
        <div style={FILTER_ROW_STYLE}>
          <span
            style={{ display: "inline-flex" }}
            {...(evolveReason !== null
              ? createTooltipTriggerProps<HTMLSpanElement>({
                  entityKey: `ui:colony:evolve_reason:${col.colony_id}`,
                  inlineFallback: buildInlineTooltip(
                    `ui:colony:evolve_reason:${col.colony_id}`,
                    uiText(lang, "Evolution Locked", "Chưa thể tiến hóa", "暂无法进化"),
                    evolveReason,
                  ),
                })
              : {})}
          >
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={evolveBlocked}
              data-testid={`btn-evolve-swarm-${col.colony_id}`}
              onClick={() => void onColonyOp("evolve_swarm", col.colony_id, null, null, null, selectedEvolveIds)}
            >
              {uiText(lang, "Evolve Swarm", "Tiến hóa", "虫群进化")}
            </button>
          </span>

        <button
          type="button"
          className="ttd-wood-btn"
          aria-expanded={showMaterials}
          onClick={() => setShowMaterials((prev) => !prev)}
        >
          {uiText(lang, `Materials (${selectedEvolveIds.length})`, `Nguyên liệu (${selectedEvolveIds.length})`, `材料 (${selectedEvolveIds.length})`)}
        </button>

        {armedAction === `cull:${col.colony_id}` && canCull ? (
          <>
            <label style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              <span>{uiText(lang, "Keep:", "Giữ lại:", "保留：")}</span>
              <input
                type="number"
                min={1}
                max={maxKeep}
                value={clampedKeep}
                className="ttd-input"
                style={{ flex: "none", width: 58 }}
                aria-label={uiText(lang, "Keep count", "Số giữ lại", "保留数量")}
                onChange={(ev) => {
                  const parsed = Number(ev.target.value);
                  const safe = Number.isFinite(parsed)
                    ? Math.max(1, Math.min(maxKeep, Math.trunc(parsed)))
                    : 1;
                  setCullKeep((prev) => ({ ...prev, [col.colony_id]: safe }));
                }}
              />
              <span>{uiText(lang, `(remove ${removeCount})`, `(loại ${removeCount})`, `(裁减 ${removeCount})`)}</span>
            </label>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={busy || removeCount <= 0 || clampedKeep < 1}
              data-testid={`btn-confirm-cull-${col.colony_id}`}
              onClick={() => {
                if (removeCount <= 0 || clampedKeep < 1) return;
                setArmedAction(null);
                onColonyOp("cull_colony", col.colony_id, null, clampedKeep);
              }}
            >
              {uiText(lang, "Confirm Cull", "Xác nhận loại", "确认裁减")}
            </button>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setArmedAction(null)}>
              {uiText(lang, "Cancel", "Hủy", "取消")}
            </button>
          </>
        ) : (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={busy || !canCull}
            onClick={() => setArmedAction(`cull:${col.colony_id}`)}
          >
            {uiText(lang, "Cull", "Loại bớt", "裁减")}
          </button>
        )}

        {armedAction === `disband:${col.colony_id}` ? (
          <>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={busy}
              data-testid={`btn-confirm-disband-${col.colony_id}`}
              onClick={() => {
                setArmedAction(null);
                onColonyOp("disband_colony", col.colony_id);
              }}
            >
              {uiText(lang, "Confirm Disband", "Xác nhận giải tán", "确认解散")}
            </button>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setArmedAction(null)}>
              {uiText(lang, "Cancel", "Hủy", "取消")}
            </button>
          </>
        ) : (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={busy}
            onClick={() => setArmedAction(`disband:${col.colony_id}`)}
          >
            {uiText(lang, "Disband", "Giải tán", "解散")}
          </button>
        )}
        </div>
        {evolveReason !== null && (
          <div
            data-testid={`colony-evolve-reason-${col.colony_id}`}
            style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}
          >
            {evolveReason}
          </div>
        )}
      </div>
    );
  };

  const materialsDrawer = showMaterials && (
    <div
      className="ttd-v1-ground"
      data-testid="insects-evolve-materials-section"
      style={{ padding: 8, borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", display: "flex", flexDirection: "column", gap: 6 }}
    >
      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
        {uiText(
          lang,
          `Evolution Materials (${selectedEvolveIds.length} selected):`,
          `Nguyên liệu tiến hóa (đã chọn ${selectedEvolveIds.length}):`,
          `进化材料（已选 ${selectedEvolveIds.length} 项）：`,
        )}
      </div>
      {advanceMaterials.length === 0 ? (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "No eligible materials/herbs in satchel.", "Chưa có nguyên liệu hoặc linh thảo phù hợp.", "行囊中暂无可用进化材料。")}
        </div>
      ) : (
        <div style={{ ...FILTER_ROW_STYLE, maxHeight: 96, overflowY: "auto" }}>
          {advanceMaterials.map((mat) => {
            const maxQty = Math.max(1, Math.floor(mat.qty));
            const pickedQty = selectedEvolveCounts[mat.id] ?? 0;
            const picked = pickedQty > 0;
            return (
              <div key={mat.id} style={{ display: "inline-flex", alignItems: "center", gap: 3 }}>
                <button
                  type="button"
                  className={`ttd-btn ttd-btn-compact ${picked ? "ttd-btn-active" : ""}`}
                  disabled={busy}
                  aria-pressed={picked}
                  data-testid={`btn-swarm-evolve-mat-${mat.id}`}
                  onClick={() => adjustEvolveMaterial(mat.id, maxQty, picked ? 0 : 1)}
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
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || pickedQty <= 0} onClick={() => adjustEvolveMaterial(mat.id, maxQty, pickedQty - 1)}>-</button>
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || pickedQty >= maxQty} onClick={() => adjustEvolveMaterial(mat.id, maxQty, pickedQty + 1)}>+</button>
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || pickedQty >= maxQty} onClick={() => adjustEvolveMaterial(mat.id, maxQty, maxQty)}>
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
          <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, textTransform: "uppercase", letterSpacing: "0.04em", color: "var(--ttd-ink-dark)" }}>
            {uiText(lang, "Colony Priority Roster", "Thứ Tự Ưu Tiên Trùng Bầy", "虫群优先级名录")} ({colonies.length})
          </span>
          <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
          <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
            {colonies.map((col, idx) => (
              <ColonyRosterCard
                key={col.colony_id}
                colony={col}
                index={idx}
                total={colonies.length}
                selected={selectedColony?.colony_id === col.colony_id}
                lang={lang}
                busy={busy}
                onSelect={() => setSelectedColonyId(col.colony_id)}
                onMoveUp={() => onColonyOp("reorder_colony", col.colony_id, null, Math.max(0, idx - 1))}
                onMoveDown={() => onColonyOp("reorder_colony", col.colony_id, null, Math.min(colonies.length - 1, idx + 1))}
              />
            ))}
          </div>
        </section>

        <div style={{ overflowY: "auto", minHeight: 0 }}>
          {selectedColony !== null && (
            <ColonyDetailPane
              colony={selectedColony}
              lang={lang}
              careSlot={renderCareSlot(selectedColony)}
              deploySlot={renderDeploySlot(selectedColony)}
              actionsSlot={renderActionsSlot(selectedColony)}
              materialsSlot={materialsDrawer}
            />
          )}
        </div>
      </div>
    </div>
  );
}
