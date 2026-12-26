/**
 * Insect Colonies tab for the Song-Ming Beasts & Colonies window.
 *
 * Uses all 8 verified `/assets/icons/insects/*.png` artwork icons (real painted
 * insect portraits), swarm population bars, mode controls, LT substitute
 * toggle, evolve/hatch/cull/disband actions.
 */

import { useEffect, useMemo, useState } from "react";
import type { InsectColonyDto, ItemCardDto } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  formatNum,
  formatRealm,
  humanizeSlug,
  stableAssetHash,
  uiText,
  type UiLang,
} from "../../components/index.js";

import { PANEL_CARD_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import {
  COLONY_MODES,
  buildColonyDeployAction,
  expandMaterialCounts,
  formatColonyRealmSuffix as formatColonyRealmSuffixCore,
  reconcileMaterialCounts,
} from "./beasts_logic.js";

export { COLONY_MODES, buildColonyDeployAction };

/** Formats optional colony realm suffix — strictly omits realm when `realm_index === null` (`RC608-P1-22`). */
export function formatColonyRealmSuffix(realmIndex: number | null, lang: UiLang): string {
  return formatColonyRealmSuffixCore(realmIndex, (idx) => formatRealm(idx, lang));
}

const VERIFIED_INSECTS = [
  "bich_doc",
  "han_tam",
  "huyet_sat",
  "loi_cham",
  "thiet_khai",
  "thon_linh",
  "u_anh",
  "xich_diem",
] as const;

const INSECT_SET: ReadonlySet<string> = new Set(VERIFIED_INSECTS);

function resolveInsectIcon(species: string): string {
  const slug = species
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[đĐ]/g, "d")
    .toLowerCase()
    .trim()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "");
  if (INSECT_SET.has(slug)) return `/assets/icons/insects/${slug}.png`;
  for (const key of VERIFIED_INSECTS) {
    if (slug.includes(key)) return `/assets/icons/insects/${key}.png`;
  }
  const fallback = VERIFIED_INSECTS[stableAssetHash(slug || "swarm") % VERIFIED_INSECTS.length] ?? "thiet_khai";
  return `/assets/icons/insects/${fallback}.png`;
}

export interface InsectsTabProps {
  readonly colonies: readonly InsectColonyDto[];
  readonly broodItems: readonly ItemCardDto[];
  readonly advanceMaterials?: readonly ItemCardDto[];
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onColonyOp: (
    op: string,
    colonyId: string,
    targetId?: string | null,
    valueI32?: number | null,
    valueBool?: boolean | null,
    materialIds?: readonly string[],
  ) => void;
}

/** Insect Colonies tab with painted insect art and swarm management controls. */
export function InsectsTab({
  colonies,
  broodItems,
  advanceMaterials = [],
  lang,
  busy,
  onColonyOp,
}: InsectsTabProps) {
  const [selectedBroodId, setSelectedBroodId] = useState<string>("");
  const [armedAction, setArmedAction] = useState<string | null>(null);
  const [cullKeep, setCullKeep] = useState<Readonly<Record<string, number>>>({});
  const [breedTargets, setBreedTargets] = useState<Readonly<Record<string, number>>>({});
  const [selectedEvolveCounts, setSelectedEvolveCounts] = useState<Readonly<Record<string, number>>>({});
  const activeBroodId =
    selectedBroodId.length > 0 && broodItems.some((b) => b.id === selectedBroodId)
      ? selectedBroodId
      : (broodItems[0]?.id ?? "");

  useEffect(() => {
    setArmedAction(null);
  }, [colonies]);

  useEffect(() => {
    setSelectedEvolveCounts((prev) => reconcileMaterialCounts(prev, advanceMaterials));
  }, [advanceMaterials]);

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

  return (
    <section style={PANEL_SECTION_STYLE} data-testid="insects-tab-panel">
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/insects/thiet_khai.png" alt="" aria-hidden="true" width={18} height={18} style={{ objectFit: "contain" }} />
          {uiText(lang, "Insect Colonies", "Trùng Bầy")}
        </strong>
        <span style={PILL_BADGE_STYLE}>{colonies.length}</span>
      </div>

      {broodItems.length > 0 && (
        <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap", fontSize: "var(--ttd-text-compact)" }} data-testid="insects-brood-hatch-section">
          <span style={{ color: "var(--ttd-ink-muted)", whiteSpace: "nowrap" }}>
            {uiText(lang, "Brood Items:", "Ổ trùng:")}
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
            onClick={() => onColonyOp("hatch_insect", activeBroodId)}
          >
            {uiText(lang, "Hatch Brood", "Ấp Ổ Trùng")}
          </button>
        </div>
      )}

      {colonies.length > 0 && (
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }} data-testid="insects-evolve-materials-section">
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
                  <div
                    key={mat.id}
                    style={{ display: "inline-flex", alignItems: "center", gap: 3 }}
                  >
                    <button
                      type="button"
                      className={`ttd-btn ttd-btn-compact ${picked ? "ttd-btn-active" : ""}`}
                      disabled={busy}
                      aria-pressed={picked}
                      data-testid={`btn-swarm-evolve-mat-${mat.id}`}
                      onClick={() => adjustEvolveMaterial(mat.id, maxQty, picked ? 0 : 1)}
                    >
                      {picked ? `✓ ${pickedQty}/${maxQty} ` : ""}{mat.name} (×{maxQty})
                    </button>
                    {maxQty > 1 && (
                      <>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busy || pickedQty <= 0}
                          aria-label={`Decrease ${mat.name}`}
                          onClick={() => adjustEvolveMaterial(mat.id, maxQty, pickedQty - 1)}
                        >
                          -
                        </button>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busy || pickedQty >= maxQty}
                          aria-label={`Increase ${mat.name}`}
                          onClick={() => adjustEvolveMaterial(mat.id, maxQty, pickedQty + 1)}
                        >
                          +
                        </button>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busy || pickedQty >= maxQty}
                          aria-label={`Max ${mat.name}`}
                          onClick={() => adjustEvolveMaterial(mat.id, maxQty, maxQty)}
                        >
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
      )}

      {colonies.length === 0 ? (
        <div style={NOTICE_STYLE} data-testid="colonies-empty">
          {uiText(lang, "No insect colonies established.", "Chưa nuôi dưỡng trùng bầy nào.")}
        </div>
      ) : (
        <div style={LIST_STACK_STYLE}>
          {colonies.map((col, idx) => {
            const swarmPct = Math.max(0, Math.min(100, (col.population / 500) * 100));
            const isDormant = col.mode.toLowerCase() === "dormant";
            const canCull = col.population > 1;
            const maxKeep = Math.max(1, col.population - 1);
            const rawKeep = cullKeep[col.colony_id] ?? Math.min(10, maxKeep);
            const clampedKeep = Math.max(1, Math.min(maxKeep, Math.trunc(rawKeep)));
            const removeCount = Math.max(0, col.population - clampedKeep);
            const breedTarget = breedTargets[col.colony_id] ?? col.breed_target ?? Math.max(10, col.population);
            return (
              <article
                key={col.colony_id}
                style={{
                  ...PANEL_CARD_STYLE,
                  borderColor: col.deployed ? "var(--ttd-jade)" : "var(--ttd-parchment-border)",
                }}
                data-testid={`colony-card-${col.colony_id}`}
              >
                <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
                  <div
                    style={{
                      width: 48,
                      height: 48,
                      borderRadius: 4,
                      flexShrink: 0,
                      border: "1.5px solid var(--ttd-brass-line)",
                      backgroundColor: "var(--ttd-lacquer-deep)",
                      display: "inline-flex",
                      alignItems: "center",
                      justifyContent: "center",
                      overflow: "hidden",
                    }}
                  >
                    <img
                      src={resolveInsectIcon(col.species)}
                      alt={col.name}
                      width={40}
                      height={40}
                      style={{ width: 40, height: 40, objectFit: "contain" }}
                    />
                  </div>

                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
                      <strong style={{ color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-small)" }}>
                        {col.name}
                      </strong>
                      <span style={PILL_BADGE_STYLE}>{humanizeSlug(col.mode)}</span>
                    </div>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", marginTop: 2, fontVariantNumeric: "tabular-nums" }}>
                      {humanizeSlug(col.species)}
                      {formatColonyRealmSuffix(col.realm_index, lang)}
                      {" · "}
                      {formatNum(col.population, 0)} {uiText(lang, "swarm", "cá thể")}
                    </div>
                    <div className="ttd-kit-bar-trough" style={{ height: 7, marginTop: 4 }}>
                      <div style={{ width: `${swarmPct}%`, height: "100%", backgroundColor: "var(--ttd-brass)" }} />
                    </div>
                  </div>
                </div>

                <div style={FILTER_ROW_STYLE}>
                  <select
                    className="ttd-input"
                    value={col.mode}
                    disabled={busy}
                    aria-label={`Colony mode for ${col.name}`}
                    onChange={(ev) => onColonyOp("set_colony_mode", col.colony_id, ev.target.value)}
                    style={{ maxWidth: 120 }}
                  >
                    {COLONY_MODES.map((m) => (
                      <option key={m} value={m}>
                        {humanizeSlug(m)}
                      </option>
                    ))}
                  </select>
                  <button
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${col.deployed ? "ttd-btn-active" : ""}`}
                    disabled={busy}
                    title={
                      isDormant && !col.deployed
                        ? uiText(lang, "Wakes dormant swarm and deploys into combat mode.", "Đánh thức đàn ngủ đông và xuất chiến.")
                        : undefined
                    }
                    onClick={() => {
                      const act = buildColonyDeployAction(col);
                      onColonyOp(act.op, act.colonyId, act.targetId, act.valueI32, act.valueBool);
                    }}
                  >
                    {col.deployed
                      ? uiText(lang, "Deployed", "Đang xuất trận")
                      : isDormant
                        ? uiText(lang, "Wake & Deploy", "Đánh thức")
                        : uiText(lang, "Deploy", "Xuất trận")}
                  </button>
                  {colonies.length > 1 && (
                    <>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busy || idx === 0}
                        aria-label={`Move ${col.name} up`}
                        onClick={() => onColonyOp("reorder_colony", col.colony_id, null, Math.max(0, idx - 1))}
                      >
                        ↑
                      </button>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busy || idx === colonies.length - 1}
                        aria-label={`Move ${col.name} down`}
                        onClick={() => onColonyOp("reorder_colony", col.colony_id, null, Math.min(colonies.length - 1, idx + 1))}
                      >
                        ↓
                      </button>
                    </>
                  )}
                  <label style={{ display: "inline-flex", alignItems: "center", gap: 3, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    <span>{uiText(lang, "Breed:", "Mục tiêu:")}</span>
                    <input
                      type="number"
                      min={0}
                      max={10000}
                      value={breedTarget}
                      className="ttd-input"
                      style={{ flex: "none", width: 58 }}
                      aria-label={uiText(lang, "Breed target", "Mục tiêu sinh sản")}
                      onChange={(ev) =>
                        setBreedTargets((prev) => ({
                          ...prev,
                          [col.colony_id]: Math.max(0, Math.min(10000, Math.trunc(Number(ev.target.value) || 0))),
                        }))
                      }
                    />
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busy}
                      onClick={() => onColonyOp("set_colony_breed_target", col.colony_id, null, breedTarget)}
                    >
                      {uiText(lang, "Set", "Đặt")}
                    </button>
                  </label>
                  <button
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${col.stone_substitute ? "ttd-btn-active" : ""}`}
                    disabled={busy}
                    onClick={() =>
                      onColonyOp("set_colony_stone_substitute", col.colony_id, null, null, !col.stone_substitute)
                    }
                  >
                    <img src="/assets/icons/hud/res_linh_thach.png" alt="" aria-hidden="true" width={11} height={11} style={{ objectFit: "contain", marginRight: 3 }} />
                    {uiText(lang, "LT Feed", "Dùng LT")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busy || selectedEvolveIds.length === 0}
                    data-testid={`btn-evolve-swarm-${col.colony_id}`}
                    title={
                      selectedEvolveIds.length === 0
                        ? uiText(lang, "Select at least one evolution material above first.", "Chọn ít nhất một nguyên liệu tiến hóa ở trên trước.", "请先在上方选择至少一种进化材料。")
                        : undefined
                    }
                    onClick={() => onColonyOp("evolve_swarm", col.colony_id, null, null, null, selectedEvolveIds)}
                  >
                    {uiText(lang, "Evolve Swarm", "Tiến hóa", "虫群进化")}
                  </button>
                  {armedAction === `cull:${col.colony_id}` && canCull ? (
                    <>
                      <label style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                        <span>{uiText(lang, "Keep:", "Giữ lại:")}</span>
                        <input
                          type="number"
                          min={1}
                          max={maxKeep}
                          value={clampedKeep}
                          className="ttd-input"
                          style={{ flex: "none", width: 58 }}
                          aria-label={uiText(lang, "Keep count", "Số giữ lại")}
                          onChange={(ev) => {
                            const parsed = Number(ev.target.value);
                            const safe = Number.isFinite(parsed)
                              ? Math.max(1, Math.min(maxKeep, Math.trunc(parsed)))
                              : 1;
                            setCullKeep((prev) => ({ ...prev, [col.colony_id]: safe }));
                          }}
                        />
                        <span>
                          {uiText(
                            lang,
                            `(remove ${removeCount})`,
                            `(loại ${removeCount})`,
                          )}
                        </span>
                      </label>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact ttd-btn-commit"
                        disabled={busy || removeCount <= 0 || clampedKeep < 1}
                        data-testid={`btn-confirm-cull-${col.colony_id}`}
                        onClick={() => {
                          if (removeCount <= 0 || clampedKeep < 1) return;
                          setArmedAction(null);
                          // v1 `insect_colony_keeper.gd:651`: keep count must stay within 1..pop-1 (use Disband for 0).
                          onColonyOp("cull_colony", col.colony_id, null, clampedKeep);
                        }}
                      >
                        {uiText(lang, "Confirm Cull", "Xác nhận loại")}
                      </button>
                      <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setArmedAction(null)}>
                        {uiText(lang, "Cancel", "Hủy")}
                      </button>
                    </>
                  ) : (
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busy || !canCull}
                      title={
                        !canCull
                          ? uiText(lang, "At least 1 insect must remain when culling — use Disband to remove the colony.", "Phải giữ lại ít nhất 1 cá thể — hãy dùng Giải tán để bỏ bầy.", "裁减至少需保留 1 只 — 如需清空请解散。")
                          : undefined
                      }
                      onClick={() => setArmedAction(`cull:${col.colony_id}`)}
                    >
                      {uiText(lang, "Cull", "Loại bớt")}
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
                        {uiText(lang, "Confirm Disband", "Xác nhận giải tán")}
                      </button>
                      <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setArmedAction(null)}>
                        {uiText(lang, "Cancel", "Hủy")}
                      </button>
                    </>
                  ) : (
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busy}
                      onClick={() => setArmedAction(`disband:${col.colony_id}`)}
                    >
                      {uiText(lang, "Disband", "Giải tán")}
                    </button>
                  )}
                </div>
              </article>
            );
          })}
        </div>
      )}
    </section>
  );
}
