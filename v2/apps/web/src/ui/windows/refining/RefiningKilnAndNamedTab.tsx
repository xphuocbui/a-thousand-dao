/**
 * Named Forge (Danh Bảo) & Multi-Step Kiln Control tab for Refining (`refining/`).
 */

import { useEffect, useState } from "react";
import type { ItemCardDto, RefiningDetailView, TalismanItemDto } from "@ttd/bridge-types";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  FILTER_ROW_STYLE,
  InlineSymbol,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  humanizeSlug,
  resolveItemIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  MULTI_JOB_KINDS,
  REFINING_DIAGRAM_ICON,
  REFINING_SOCKET_STYLE,
  VALID_ARTIFACT_BASES,
  artifactBaseValueRatio,
  formatMultiKilnOpLabel,
  formatRefiningBaseName,
  getCachedArtifactBaseMeta,
  loadArtifactBaseMeta,
} from "./refining_helpers.js";
import {
  blueprintMinDisplayTier,
  buildRefiningMultiCommand,
  clampMultiJobTier,
  getAllowedMultiJobTiers,
} from "./refining_logic.js";
import { formatAccentedSlug } from "../character/character_helpers.js";

import type { RunRefiningAction } from "./craft_outcome.js";
import { forgeBlockReason, forgeCostLt, resolveForgeQuote, summarizeSlottedMaterials } from "./refining_preview_logic.js";

export { buildRefiningMultiCommand };

export interface RefiningKilnAndNamedTabProps {
  readonly data: RefiningDetailView;
  readonly ownedTalismans?: readonly TalismanItemDto[];
  readonly sealingExhaustionSeasons?: number;
  readonly isJobPaused?: boolean;
  readonly selectedMaterials: readonly string[];
  readonly selectedMaterialCounts?: Readonly<Record<string, number>>;
  readonly itemById?: ReadonlyMap<string, ItemCardDto>;
  readonly materialRarityById?: ReadonlyMap<string, number>;
  readonly onRemoveMaterial: (id: string) => void;
  readonly onAdjustMaterial?: (id: string, delta: number) => void;
  readonly onPickMaterial: () => void;
  readonly customName: string;
  readonly onCustomNameCommit: (val: string) => void;
  readonly busyCmd: boolean;
  readonly lang: UiLang;
  readonly onRunAction: RunRefiningAction;
}

let namedBlueprintsPromise: Promise<ReadonlyArray<{ readonly id: string; readonly name: string; readonly grade: number }>> | null = null;

/** Filters named blueprint JSON entries, excluding unique and Grade-4+ implicit unique relics (`RC15-8B-P1-03`). */
export function filterNamedBlueprintEntries(
  entries: readonly unknown[],
): ReadonlyArray<{ readonly id: string; readonly name: string; readonly grade: number }> {
  return entries
    .filter((r): r is { id: string; name?: string; unique?: boolean; grade?: number; sources?: unknown } => {
      if (typeof r !== "object" || r === null) return false;
      const rec = r as { id?: unknown; unique?: unknown; grade?: unknown; sources?: unknown };
      if (typeof rec.id !== "string" || rec.unique === true) return false;
      if (typeof rec.grade === "number" && rec.grade >= 4) return false;
      if (!Array.isArray(rec.sources) || rec.sources.length === 0) return true;
      return rec.sources.includes("craft");
    })
    .map((r) => ({
      id: r.id,
      name: typeof r.name === "string" && r.name.length > 0 ? r.name : humanizeSlug(r.id),
      grade: typeof r.grade === "number" && Number.isFinite(r.grade) ? Math.trunc(r.grade) : 0,
    }));
}

function loadNamedBlueprints(): Promise<ReadonlyArray<{ readonly id: string; readonly name: string; readonly grade: number }>> {
  if (namedBlueprintsPromise !== null) return namedBlueprintsPromise;
  namedBlueprintsPromise = fetch("/assets/data/items_named.json")
    .then(async (res) => {
      if (!res.ok) { namedBlueprintsPromise = null; return []; }
      const json = (await res.json()) as { named?: unknown; items?: unknown };
      const raw = json.named ?? json.items ?? json;
      const entries = Array.isArray(raw) ? raw : typeof raw === "object" && raw !== null ? Object.values(raw as Record<string, unknown>) : [];
      return filterNamedBlueprintEntries(entries);
    })
    .catch(() => { namedBlueprintsPromise = null; return []; });
  return namedBlueprintsPromise;
}

/** Renders the Named Forge commissioning bench and multi-step kiln controls. */
export function RefiningKilnAndNamedTab({
  data, ownedTalismans = [], sealingExhaustionSeasons = 0, isJobPaused = false,
  selectedMaterials, selectedMaterialCounts, itemById, materialRarityById, onRemoveMaterial,
  onAdjustMaterial, onPickMaterial, customName, onCustomNameCommit, busyCmd, lang, onRunAction,
}: RefiningKilnAndNamedTabProps) {
  const [selectedBase, setSelectedBase] = useState<string>(VALID_ARTIFACT_BASES[0] ?? "phi_kiem");
  const [selectedBlueprint, setSelectedBlueprint] = useState<string>("");
  const [namedBlueprints, setNamedBlueprints] = useState<ReadonlyArray<{ readonly id: string; readonly name: string; readonly grade: number }>>([]);
  const [selectedSealArtId, setSelectedSealArtId] = useState<string>("");
  const [selectedVariantElem, setSelectedVariantElem] = useState<string>("");
  const [selectedTier, setSelectedTier] = useState<number>(1);
  const activeBlueprint = namedBlueprints.find((b) => b.id === selectedBlueprint) ?? null;
  const minForgeTier = activeBlueprint !== null ? blueprintMinDisplayTier(activeBlueprint.grade) : 1;
  useEffect(() => {
    if (selectedTier < minForgeTier) setSelectedTier(minForgeTier);
  }, [minForgeTier, selectedTier]);
  const variantElems = data.qualified_variant_elems ?? [];
  const [selectedTalismanId, setSelectedTalismanId] = useState<string>("");
  const [jobKind, setJobKind] = useState<string>(MULTI_JOB_KINDS[0] ?? "seal_phu_bao");
  const [multiTier, setMultiTier] = useState<number>(() =>
    clampMultiJobTier(MULTI_JOB_KINDS[0] ?? "seal_phu_bao", 3),
  );
  const allowedMultiTiers = getAllowedMultiJobTiers(jobKind);
  const cleanInscription = customName.trim();
  const isNamedSelected = selectedBlueprint.length > 0;
  const sealableArts = data.sealable_arts ?? [];
  const activeTalismanId =
    selectedTalismanId.length > 0 && ownedTalismans.some((t) => t.item_id === selectedTalismanId)
      ? selectedTalismanId
      : "";
  const activeSealArtId =
    selectedSealArtId.length > 0 && sealableArts.some((a) => a.id === selectedSealArtId)
      ? selectedSealArtId
      : "";
  const isActiveSealJob =
    data.active_multi_job !== null &&
    (data.active_multi_job.toLowerCase().includes("seal") ||
      data.active_multi_job.toLowerCase().includes("phu_bao"));
  const knownNamedSet = new Set(
    data.recipes.filter((r) => r.category === "named_forge" && r.known).map((r) => r.recipe_id),
  );
  const blueprintKnown = !isNamedSelected || knownNamedSet.has(selectedBlueprint);
  const forgeTier = Math.max(minForgeTier, selectedTier);
  const targetRecipe = data.recipes.find((r) => r.recipe_id === (isNamedSelected ? selectedBlueprint : selectedBase)) ?? null;
  // A named blueprint is quoted only at its own tier; raised tiers are priced by the server on commit.
  const quotedRecipe = targetRecipe !== null && (!isNamedSelected || targetRecipe.tier === forgeTier) ? targetRecipe : null;
  const forgeQuote = resolveForgeQuote({
    recipe: quotedRecipe, selectedTier: forgeTier, tierQuotes: isNamedSelected ? [] : data.forge_tier_quotes ?? [], balanceLt: data.player_balance,
    baseValueRatio: artifactBaseValueRatio(selectedBase, getCachedArtifactBaseMeta()), kilnFeeLt: data.venue_quote?.kiln_active === true ? data.venue_quote.kiln_fee_lt : 0,
  });
  const slottedUnits = selectedMaterials.map((id) => itemById?.get(id)).filter((x): x is ItemCardDto => x !== undefined);
  const forgeBlock = quotedRecipe !== null
    ? forgeBlockReason({
        recipe: quotedRecipe,
        quote: forgeQuote,
        slotted: summarizeSlottedMaterials(slottedUnits, forgeQuote.minRarity ?? 1, materialRarityById),
        slottedCount: selectedMaterials.length,
        costLt: forgeCostLt(forgeQuote, false),
        balanceLt: data.player_balance,
        canAutoFill: false,
        lang,
      })
    : !blueprintKnown
      ? uiText(lang, "Learn this named blueprint scroll before forging.", "Hãy học đồ phổ danh bảo này trước khi rèn.", "请先学习该名器图谱后再开炉。")
      : selectedMaterials.length === 0
        ? uiText(lang, "Slot at least 1 structural material.", "Cần đặt ít nhất 1 nguyên liệu cấu trúc.", "请至少置入1件主材。")
        : null;
  const groupedMaterials = selectedMaterialCounts
    ? Object.entries(selectedMaterialCounts).filter(([, qty]) => qty > 0)
    : Array.from(
        selectedMaterials.reduce((m, id) => m.set(id, (m.get(id) ?? 0) + 1), new Map<string, number>()),
      );

  useEffect(() => {
    setMultiTier((prev) => clampMultiJobTier(jobKind, prev));
  }, [jobKind]);

  useEffect(() => {
    let cancelled = false;
    // The base values are read from their cache, so they must be in before this state change re-renders.
    void Promise.all([loadNamedBlueprints(), loadArtifactBaseMeta()]).then(([list]) => { if (!cancelled) setNamedBlueprints(list); });
    return () => { cancelled = true; };
  }, []);

  return (
    <section style={SECTION_STYLE} data-testid="refining-kiln-panel">
      <h3 style={SECTION_TITLE_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src={REFINING_DIAGRAM_ICON} alt="" aria-hidden="true" width={18} height={18} decoding="sync" />
          {uiText(lang, "Named Forge & Multi-Step Kiln", "Danh Bảo & Lò Nhiều Bước", "名器炼制与多季炼炉")}
        </span>
        <span style={PILL_BADGE_STYLE}>
          {data.active_multi_job ?? uiText(lang, "No Active Session", "Chưa mở lò", "无进行中工序")}
        </span>
      </h3>
      <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />

      <div
        style={{
          display: "flex",
          gap: 10,
          flexWrap: "wrap",
          alignItems: "center",
          padding: 10,
          borderRadius: 2,
          border: "1px solid var(--ttd-parchment-border)",
          backgroundColor: "var(--ttd-parchment-base)",
        }}
      >
        <div style={{ ...REFINING_SOCKET_STYLE, width: 52, height: 52, borderColor: "var(--ttd-brass-bright)" }}>
          <img
            src={resolveItemIcon(selectedMaterials[0] ?? "artifact_phi_kiem", "artifact")}
            alt=""
            aria-hidden="true"
            width={44}
            height={44}
            style={{ objectFit: "contain" }}
          />
        </div>
        <div style={{ flex: 1, minWidth: 200, display: "flex", flexDirection: "column", gap: 6 }}>
          <select
            className="ttd-input"
            value={selectedBlueprint}
            aria-label={uiText(lang, "Named blueprint template", "Đồ phổ danh bảo", "名器图谱模板")}
            data-testid="refining-named-blueprint-select"
            onChange={(ev) => setSelectedBlueprint(ev.currentTarget.value)}
          >
            <option value="">{uiText(lang, "Custom Forge (no named blueprint)", "Rèn tùy biến (không dùng danh bảo)", "自定义炼器（不用名器图谱）")}</option>
            {namedBlueprints.map((bp) => (
              <option key={bp.id} value={bp.id}>
                {bp.name}{knownNamedSet.has(bp.id) ? ` (${uiText(lang, "Known", "Đã học", "已掌握")})` : ""}
              </option>
            ))}
          </select>
          {!isNamedSelected && (
            <UncontrolledTextInput
              id="refining-named-artifact-input"
              className="ttd-input"
              ariaLabel={uiText(lang, "Named artifact inscription", "Danh hiệu pháp bảo", "法宝铭文")}
              placeholder={uiText(lang, "Optional inscription text...", "Chữ khắc tùy chọn...", "可选铭文...")}
              onCommit={onCustomNameCommit}
            />
          )}
          <div style={FILTER_ROW_STYLE}>
            {!isNamedSelected && (
              <select
                className="ttd-input"
                style={{ flex: "none", width: 132 }}
                value={selectedBase}
                aria-label={uiText(lang, "Artifact base design", "Mẫu pháp bảo gốc", "法宝器型")}
                data-testid="refining-kiln-base-select"
                onChange={(ev) => setSelectedBase(ev.target.value)}
              >
                {VALID_ARTIFACT_BASES.map((baseId) => (
                  <option key={baseId} value={baseId}>
                    {formatRefiningBaseName(baseId)}
                  </option>
                ))}
              </select>
            )}
            <select
              className="ttd-input"
              style={{ flex: "none", width: 64 }}
              value={Math.max(minForgeTier, selectedTier)}
              aria-label={uiText(lang, "Forge tier", "Bậc rèn", "炼制品阶")}
              data-testid="refining-kiln-tier-select"
              onChange={(ev) => setSelectedTier(Math.max(minForgeTier, Math.min(5, Number(ev.target.value) || minForgeTier)))}
            >
              {[1, 2, 3, 4, 5].map((t) => (
                <option key={t} value={t} disabled={t < minForgeTier}>
                  T{t - 1}
                </option>
              ))}
            </select>
            {!isNamedSelected && variantElems.length > 0 && (
              <select
                className="ttd-input"
                style={{ flex: "0 1 auto", width: "auto", minWidth: 0, maxWidth: 140 }}
                value={selectedVariantElem}
                aria-label={uiText(lang, "Variant Convergence", "Linh Căn Biến Dị", "变异灵根")}
                data-testid="refining-kiln-variant-select"
                onChange={(ev) => setSelectedVariantElem(ev.target.value)}
              >
                <option value="">{uiText(lang, "No Variant", "Thường", "无变异")}</option>
                {variantElems.map((elem) => (
                  <option key={elem} value={elem}>{formatAccentedSlug(elem)}</option>
                ))}
              </select>
            )}
            <button type="button" className="ttd-btn ttd-btn-compact" onClick={onPickMaterial}>
              {uiText(
                lang,
                `Slot Materials (${selectedMaterials.length})`,
                `Chọn Nguyên Liệu (${selectedMaterials.length})`,
                `置入材料 (${selectedMaterials.length})`,
              )}
            </button>
            <span
              style={{ display: "inline-flex" }}
              {...createTooltipTriggerProps<HTMLSpanElement>({
                entityKey: "ui:refining:kiln:inscribe",
                inlineFallback: buildInlineTooltip(
                  "ui:refining:kiln:inscribe",
                  isNamedSelected
                    ? uiText(lang, "Inscribe Named Forge", "Khai Lò Danh Bảo", "开炉炼制名器")
                    : uiText(lang, "Run Custom Forge", "Rèn Tùy Biến", "自定义炼器"),
                  forgeBlock ?? uiText(lang, "Ignite the furnace with currently slotted materials.", "Khai lò với các nguyên liệu đã đặt.", "以当前置入的材料开炉炼制。"),
                ),
              })}
            >
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busyCmd || forgeBlock !== null}
                data-testid="btn-refining-inscribe-forge"
                onClick={() =>
                  void onRunAction({
                    commands: [{
                      kind: "refining_op",
                      op: isNamedSelected ? "named_forge" : "custom_forge",
                      item_id: null,
                      recipe_id: isNamedSelected ? selectedBlueprint : selectedBase,
                      tier: forgeTier,
                      material_ids: [...selectedMaterials],
                      extra_key: !isNamedSelected && cleanInscription.length > 0 ? cleanInscription : null,
                      variant_elem: !isNamedSelected && selectedVariantElem.length > 0 ? selectedVariantElem : null,
                    }],
                    fxCue: "craft_masterwork",
                    sfxCue: "craft_forge",
                    targetName: targetRecipe?.name ?? activeBlueprint?.name ?? formatRefiningBaseName(selectedBase),
                    repeatable: true,
                  })
                }
              >
                {isNamedSelected
                  ? uiText(lang, "Inscribe Named Forge", "Khai Lò Danh Bảo", "开炉炼制名器")
                  : uiText(lang, "Run Custom Forge", "Rèn Tùy Biến", "自定义炼器")}
              </button>
            </span>
          </div>
          {forgeBlock !== null && (
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }} data-testid="refining-kiln-forge-block">{forgeBlock}</span>
          )}
        </div>
      </div>

      {groupedMaterials.length > 0 && (
        <div style={FILTER_ROW_STYLE}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Loaded Slots:", "Nguyên liệu đã đặt:", "已置入槽位：")}</span>
          {groupedMaterials.map(([mid, qty]) => {
            const mat = itemById?.get(mid);
            const maxQty = Math.max(1, Math.floor(mat?.qty ?? qty));
            const matLabel = mat?.name ?? humanizeSlug(mid);
            const matIcon = resolveItemIcon(mat?.template_id ?? mid, mat?.kind ?? "material", mat?.element ?? null, mat?.rarity ?? null);
            return (
              <div key={mid} style={{ display: "inline-flex", alignItems: "center", gap: 3 }}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  style={{ display: "inline-flex", alignItems: "center", gap: 4, padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }}
                  onClick={() => onRemoveMaterial(mid)}
                >
                  <img src={matIcon} alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
                  <span>{matLabel} ×{qty}</span>
                  <InlineSymbol id="cross_no" size={14} />
                </button>
                {onAdjustMaterial !== undefined && maxQty > 1 && (
                  <>
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busyCmd || qty <= 1} aria-label={`Decrease ${matLabel}`} onClick={() => onAdjustMaterial(mid, -1)}>-</button>
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busyCmd || qty >= maxQty} aria-label={`Increase ${matLabel}`} onClick={() => onAdjustMaterial(mid, 1)}>+</button>
                  </>
                )}
              </div>
            );
          })}
        </div>
      )}

      <div
        data-testid="refining-multi-kiln-section"
        style={{
          borderTop: "1.5px solid var(--ttd-brass-line)",
          paddingTop: 10,
          marginTop: 6,
          display: "flex",
          flexDirection: "column",
          gap: 8,
        }}
      >
        <h4
          style={{
            margin: 0,
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-small)",
            fontWeight: 700,
            color: "var(--ttd-ink-gilt)",
          }}
        >
          {uiText(lang, "Multi-Season Kiln & Seal Phù Bảo", "Lò Nhiều Mùa & Phong Ấn Phù Bảo", "多季炼炉与封印符宝")}
        </h4>
        <div style={{ ...FILTER_ROW_STYLE, display: "flex", flexWrap: "wrap", alignItems: "center", gap: 10 }}>
        <label style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)", minWidth: 0, flexShrink: 0 }}>
          <span style={{ color: "var(--ttd-ink-muted)", whiteSpace: "nowrap", flexShrink: 0 }}>{uiText(lang, "Job Kind:", "Loại lò:", "多季工序：")}</span>
          <select
            className="ttd-input"
            style={{ flex: "none", width: 148, minWidth: 0 }}
            value={jobKind}
            data-testid="refining-multi-job-kind"
            onChange={(ev) => {
              const nextKind = ev.target.value;
              setJobKind(nextKind);
              setMultiTier((prev) => clampMultiJobTier(nextKind, prev));
            }}
          >
            {MULTI_JOB_KINDS.map((kind) => (
              <option key={kind} value={kind}>
                {kind === "seal_phu_bao"
                  ? uiText(lang, "Seal Phù Bảo", "Phong Ấn Phù Bảo", "封印符宝")
                  : humanizeSlug(kind)}
              </option>
            ))}
          </select>
        </label>
        <label style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)", minWidth: 0, flexShrink: 0 }}>
          <span style={{ color: "var(--ttd-ink-muted)", whiteSpace: "nowrap", flexShrink: 0 }}>{uiText(lang, "Seal Tier:", "Bậc phong ấn:", "封印品阶：")}</span>
          <select
            className="ttd-input"
            style={{ flex: "none", width: 64, minWidth: 0 }}
            value={multiTier}
            aria-label={uiText(lang, "Multi-job tier", "Bậc lò nhiều bước", "多季工序品阶")}
            data-testid="refining-multi-tier-select"
            onChange={(ev) => setMultiTier(clampMultiJobTier(jobKind, Number(ev.target.value)))}
          >
            {allowedMultiTiers.map((t) => (
              <option key={t} value={t}>
                T{t}
              </option>
            ))}
          </select>
        </label>
        <label style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)", minWidth: 0, maxWidth: "100%", flex: "0 1 auto" }}>
          <span style={{ color: "var(--ttd-ink-muted)", whiteSpace: "nowrap", flexShrink: 0 }}>{uiText(lang, "Talisman:", "Lá phù:", "底符：")}</span>
          <select
            className="ttd-input"
            style={{ flex: "0 1 auto", width: "auto", minWidth: 0, maxWidth: 190 }}
            value={activeTalismanId}
            data-testid="refining-multi-talisman-select"
            onChange={(ev) => setSelectedTalismanId(ev.target.value)}
          >
            <option value="">
              {uiText(lang, "Art-only / Auto-pick", "Chỉ phong ấn pháp thuật / Tự chọn", "仅封印法术 / 自动选择")}
            </option>
            {ownedTalismans.map((tal) => (
              <option key={tal.item_id} value={tal.item_id}>
                {tal.name}
              </option>
            ))}
          </select>
        </label>
        {jobKind === "seal_phu_bao" && (
          <label style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)", minWidth: 0, maxWidth: "100%", flex: "0 1 auto" }}>
            <span style={{ color: "var(--ttd-ink-muted)", whiteSpace: "nowrap", flexShrink: 0 }}>{uiText(lang, "Sealed Art:", "Pháp thuật phong ấn:", "封印法术：")}</span>
            <select
              className="ttd-input"
              style={{ flex: "0 1 auto", width: "auto", minWidth: 0, maxWidth: 185 }}
              value={activeSealArtId}
              data-testid="refining-multi-seal-art-select"
              onChange={(ev) => setSelectedSealArtId(ev.target.value)}
            >
              <option value="">
                {sealableArts.length === 0
                  ? uiText(lang, "No known sealable arts", "Chưa học pháp thuật có thể phong ấn", "尚无已学可封印法术")
                  : uiText(lang, "Auto-select known art", "Tự chọn pháp thuật đã học", "自动选择已学法术")}
              </option>
              {sealableArts.map((a) => (
                <option key={a.id} value={a.id}>
                  {a.name}
                </option>
              ))}
            </select>
          </label>
        )}
        {(["multi_begin", "multi_step", "multi_continue", "multi_end"] as const).map((op) => {
          const hasActiveJob = data.active_multi_job !== null;
          const sealExhausted = op === "multi_begin" && jobKind === "seal_phu_bao" && sealingExhaustionSeasons > 0;
          const beginBlocked = op === "multi_begin" && (hasActiveJob || sealExhausted);
          const needsActiveJob = op !== "multi_begin" && !hasActiveJob;
          const stepBlockedPaused = op === "multi_step" && isJobPaused;
          const continueNeedsPaused = op === "multi_continue" && !isJobPaused;
          const label = formatMultiKilnOpLabel(op, isActiveSealJob, lang);
          return (
            <span
              key={op}
              style={{ display: "inline-flex" }}
              {...createTooltipTriggerProps<HTMLSpanElement>({
                entityKey: `ui:refining:multi:${op}`,
                inlineFallback: buildInlineTooltip(
                  `ui:refining:multi:${op}`,
                  label,
                  sealExhausted
                    ? uiText(lang, `Sealing exhaustion: ${sealingExhaustionSeasons} season(s) remaining.`, `Suy kiệt phong ấn: còn ${sealingExhaustionSeasons} mùa.`, `封印疲惫：剩余 ${sealingExhaustionSeasons} 季。`)
                    : beginBlocked
                      ? uiText(lang, "A multi-step kiln session is already in progress.", "Đang có phiên lò nhiều bước hoạt động.", "当前已有进行中的多季炼制。")
                      : needsActiveJob
                        ? uiText(lang, "Start a multi-step kiln session first.", "Hãy mở phiên lò nhiều bước trước.", "请先开启多季炼制工序。")
                        : stepBlockedPaused
                          ? uiText(lang, "Resume the paused job before stepping.", "Hãy tiếp tục công việc đang tạm dừng trước khi bước kế.", "请先恢复暂停的工序。")
                          : continueNeedsPaused
                            ? uiText(lang, "Only available while a multi-step job is paused.", "Chỉ khả dụng khi công việc lò đang tạm dừng.", "仅在多季炼制暂停时可用。")
                            : uiText(lang, `Execute ${label}.`, `Thực hiện ${label}.`, `执行${label}。`),
                ),
              })}
            >
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${op === "multi_begin" ? "ttd-btn-commit" : ""}`}
                disabled={busyCmd || beginBlocked || needsActiveJob || stepBlockedPaused || continueNeedsPaused}
                data-testid={op === "multi_end" && isActiveSealJob ? "btn-refining-cancel-sealing" : `btn-refining-${op}`}
                onClick={() => {
                  const cmd = buildRefiningMultiCommand({
                    op,
                    activeJob: data.active_multi_job,
                    jobKind,
                    selectedTalismanId: activeTalismanId,
                    selectedTier: multiTier,
                    selectedMaterials,
                    sealArtKey: jobKind === "seal_phu_bao" && activeSealArtId.length > 0 ? activeSealArtId : null,
                  });
                  void onRunAction({
                    commands: [cmd],
                    fxCue: op === "multi_end" && !isActiveSealJob ? "craft_masterwork" : "refining",
                    sfxCue: "craft_forge",
                    targetName: uiText(lang, "Phù Bảo", "Phù Bảo", "符宝"),
                  });
                }}
              >
                {label}
              </button>
            </span>
          );
        })}
        </div>
      </div>
    </section>
  );
}
