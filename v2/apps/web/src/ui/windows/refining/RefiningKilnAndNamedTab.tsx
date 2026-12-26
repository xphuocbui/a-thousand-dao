/**
 * Named Forge (Danh Bảo) & Multi-Step Kiln Control tab for Refining (`refining/`).
 */

import { useEffect, useState } from "react";
import type { ItemCardDto, RefiningDetailView, TalismanItemDto } from "@ttd/bridge-types";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  FILTER_ROW_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  humanizeSlug,
  resolveItemIcon,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  MULTI_JOB_KINDS,
  REFINING_DIAGRAM_ICON,
  REFINING_SOCKET_STYLE,
  VALID_ARTIFACT_BASES,
} from "./refining_helpers.js";
import {
  buildRefiningMultiCommand,
  clampMultiJobTier,
  getAllowedMultiJobTiers,
} from "./refining_logic.js";

export { buildRefiningMultiCommand };

export interface RefiningKilnAndNamedTabProps {
  readonly data: RefiningDetailView;
  readonly ownedTalismans?: readonly TalismanItemDto[];
  readonly isJobPaused?: boolean;
  readonly selectedMaterials: readonly string[];
  readonly selectedMaterialCounts?: Readonly<Record<string, number>>;
  readonly itemById?: ReadonlyMap<string, ItemCardDto>;
  readonly onRemoveMaterial: (id: string) => void;
  readonly onAdjustMaterial?: (id: string, delta: number) => void;
  readonly onPickMaterial: () => void;
  readonly customName: string;
  readonly onCustomNameCommit: (val: string) => void;
  readonly busyCmd: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "alchemy" | "refining" | "craft_masterwork",
    sfxCue?: "craft_forge" | "craft_pill",
  ) => Promise<void>;
}

let namedBlueprintsPromise: Promise<ReadonlyArray<{ readonly id: string; readonly name: string }>> | null = null;

/** Filters named blueprint JSON entries, excluding unique and Grade-4+ implicit unique relics (`RC15-8B-P1-03`). */
export function filterNamedBlueprintEntries(
  entries: readonly unknown[],
): ReadonlyArray<{ readonly id: string; readonly name: string }> {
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
    }));
}

function loadNamedBlueprints(): Promise<ReadonlyArray<{ readonly id: string; readonly name: string }>> {
  if (namedBlueprintsPromise !== null) return namedBlueprintsPromise;
  namedBlueprintsPromise = fetch("/assets/data/items_named.json")
    .then(async (res) => {
      if (!res.ok) {
        namedBlueprintsPromise = null;
        return [];
      }
      const json = (await res.json()) as { named?: unknown; items?: unknown };
      const raw = json.named ?? json.items ?? json;
      const entries = Array.isArray(raw)
        ? raw
        : typeof raw === "object" && raw !== null
          ? Object.values(raw as Record<string, unknown>)
          : [];
      return filterNamedBlueprintEntries(entries);
    })
    .catch(() => {
      namedBlueprintsPromise = null;
      return [];
    });
  return namedBlueprintsPromise;
}

/** Renders the Named Forge commissioning bench and multi-step kiln controls. */
export function RefiningKilnAndNamedTab({
  data,
  ownedTalismans = [],
  isJobPaused = false,
  selectedMaterials,
  selectedMaterialCounts,
  itemById,
  onRemoveMaterial,
  onAdjustMaterial,
  onPickMaterial,
  customName,
  onCustomNameCommit,
  busyCmd,
  lang,
  onRunAction,
}: RefiningKilnAndNamedTabProps) {
  const [selectedBase, setSelectedBase] = useState<string>(VALID_ARTIFACT_BASES[0] ?? "phi_kiem");
  const [selectedBlueprint, setSelectedBlueprint] = useState<string>("");
  const [namedBlueprints, setNamedBlueprints] = useState<ReadonlyArray<{ readonly id: string; readonly name: string }>>([]);
  const [selectedSealArtId, setSelectedSealArtId] = useState<string>("");
  const [selectedTier, setSelectedTier] = useState<number>(1);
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
    void loadNamedBlueprints().then((list) => {
      if (!cancelled) setNamedBlueprints(list);
    });
    return () => {
      cancelled = true;
    };
  }, []);

  return (
    <section style={SECTION_STYLE} data-testid="refining-kiln-panel">
      <h3 style={SECTION_TITLE_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src={REFINING_DIAGRAM_ICON} alt="" aria-hidden="true" width={18} height={18} />
          {uiText(lang, "Named Forge & Multi-Step Kiln", "Danh Bảo & Lò Nhiều Bước")}
        </span>
        <span style={PILL_BADGE_STYLE}>
          {data.active_multi_job ?? uiText(lang, "No Active Session", "Chưa mở lò")}
        </span>
      </h3>

      <div
        style={{
          display: "flex",
          gap: 10,
          flexWrap: "wrap",
          alignItems: "center",
          padding: 10,
          borderRadius: 4,
          border: "1px solid var(--ttd-parchment-border)",
          backgroundColor: "var(--ttd-parchment-light)",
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
            aria-label={uiText(lang, "Named blueprint template", "Đồ phổ danh bảo")}
            data-testid="refining-named-blueprint-select"
            onChange={(ev) => setSelectedBlueprint(ev.currentTarget.value)}
          >
            <option value="">{uiText(lang, "Custom Forge (no named blueprint)", "Rèn tùy biến (không dùng danh bảo)")}</option>
            {namedBlueprints.map((bp) => (
              <option key={bp.id} value={bp.id}>
                {bp.name}{knownNamedSet.has(bp.id) ? " ✓" : ""}
              </option>
            ))}
          </select>
          {!isNamedSelected && (
            <UncontrolledTextInput
              id="refining-named-artifact-input"
              className="ttd-input"
              ariaLabel={uiText(lang, "Named artifact inscription", "Danh hiệu pháp bảo")}
              placeholder={uiText(lang, "Optional inscription text...", "Chữ khắc tùy chọn...")}
              onCommit={onCustomNameCommit}
            />
          )}
          <div style={FILTER_ROW_STYLE}>
            {!isNamedSelected && (
              <select
                className="ttd-input"
                style={{ flex: "none", width: 132 }}
                value={selectedBase}
                aria-label={uiText(lang, "Artifact base design", "Mẫu pháp bảo gốc")}
                data-testid="refining-kiln-base-select"
                onChange={(ev) => setSelectedBase(ev.target.value)}
              >
                {VALID_ARTIFACT_BASES.map((baseId) => (
                  <option key={baseId} value={baseId}>
                    {humanizeSlug(baseId)}
                  </option>
                ))}
              </select>
            )}
            <select
              className="ttd-input"
              style={{ flex: "none", width: 64 }}
              value={selectedTier}
              aria-label={uiText(lang, "Forge tier", "Bậc rèn")}
              onChange={(ev) => setSelectedTier(Math.max(1, Math.min(5, Number(ev.target.value) || 1)))}
            >
              {[1, 2, 3, 4, 5].map((t) => (
                <option key={t} value={t}>
                  T{t}
                </option>
              ))}
            </select>
            <button type="button" className="ttd-btn ttd-btn-compact" onClick={onPickMaterial}>
              {uiText(
                lang,
                `Slot Materials (${selectedMaterials.length})`,
                `Chọn Nguyên Liệu (${selectedMaterials.length})`,
              )}
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={busyCmd || !blueprintKnown}
              data-testid="btn-refining-inscribe-forge"
              title={
                !blueprintKnown
                  ? uiText(lang, "Learn this named blueprint scroll before forging.", "Hãy học đồ phổ danh bảo này trước khi rèn.", "请先学习该名器图谱后再开炉。")
                  : undefined
              }
              onClick={() =>
                void onRunAction(
                  () =>
                    dispatchWindowCommand({
                      kind: "refining_op",
                      op: isNamedSelected ? "named_forge" : "custom_forge",
                      item_id: null,
                      recipe_id: isNamedSelected ? selectedBlueprint : selectedBase,
                      tier: selectedTier,
                      material_ids: [...selectedMaterials],
                      extra_key: !isNamedSelected && cleanInscription.length > 0 ? cleanInscription : null,
                    }),
                  "craft_masterwork",
                  "craft_forge",
                )
              }
            >
              {isNamedSelected
                ? uiText(lang, "Inscribe Named Forge", "Khai Lò Danh Bảo")
                : uiText(lang, "Run Custom Forge", "Rèn Tùy Biến")}
            </button>
          </div>
        </div>
      </div>

      {groupedMaterials.length > 0 && (
        <div style={FILTER_ROW_STYLE}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Loaded Slots:", "Nguyên liệu đã đặt:")}</span>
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
                  <img src={matIcon} alt="" aria-hidden="true" width={14} height={14} />
                  <span>{matLabel} ×{qty} ✕</span>
                </button>
                {onAdjustMaterial !== undefined && maxQty > 1 && (
                  <>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busyCmd || qty <= 1}
                      aria-label={`Decrease ${matLabel}`}
                      onClick={() => onAdjustMaterial(mid, -1)}
                    >
                      -
                    </button>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busyCmd || qty >= maxQty}
                      aria-label={`Increase ${matLabel}`}
                      onClick={() => onAdjustMaterial(mid, 1)}
                    >
                      +
                    </button>
                  </>
                )}
              </div>
            );
          })}
        </div>
      )}

      <div style={FILTER_ROW_STYLE}>
        <label style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
          <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Job Kind:", "Loại lò:", "多季工序：")}</span>
          <select
            className="ttd-input"
            style={{ flex: "none", width: 148 }}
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
        <label style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
          <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Seal Tier:", "Bậc phong ấn:", "封印品阶：")}</span>
          <select
            className="ttd-input"
            style={{ flex: "none", width: 64 }}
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
        <label style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
          <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Talisman:", "Lá phù:", "底符：")}</span>
          <select
            className="ttd-input"
            style={{ flex: "none", maxWidth: 190 }}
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
          <label style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
            <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Sealed Art:", "Pháp thuật phong ấn:", "封印法术：")}</span>
            <select
              className="ttd-input"
              style={{ flex: "none", maxWidth: 185 }}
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
          const beginBlocked = op === "multi_begin" && hasActiveJob;
          const needsActiveJob = op !== "multi_begin" && !hasActiveJob;
          const stepBlockedPaused = op === "multi_step" && isJobPaused;
          const continueNeedsPaused = op === "multi_continue" && !isJobPaused;
          const label =
            op === "multi_end" && isActiveSealJob
              ? uiText(lang, "Cancel Sealing", "Hủy Phong Ấn", "取消封印")
              : humanizeSlug(op);
          return (
          <button
            key={op}
            type="button"
            className={`ttd-btn ttd-btn-compact ${op === "multi_begin" ? "ttd-btn-commit" : ""}`}
            disabled={busyCmd || beginBlocked || needsActiveJob || stepBlockedPaused || continueNeedsPaused}
            title={
              beginBlocked
                ? uiText(lang, "A multi-step kiln session is already in progress.", "Đang có phiên lò nhiều bước hoạt động.", "当前已有进行中的多季炼制。")
                : needsActiveJob
                  ? uiText(lang, "Start a multi-step kiln session first.", "Hãy mở phiên lò nhiều bước trước.", "请先开启多季炼制工序。")
                  : stepBlockedPaused
                    ? uiText(lang, "Resume the paused job before stepping.", "Hãy tiếp tục công việc đang tạm dừng trước khi bước kế.", "请先恢复暂停的工序。")
                    : continueNeedsPaused
                      ? uiText(lang, "Only available while a multi-step job is paused.", "Chỉ khả dụng khi công việc lò đang tạm dừng.", "仅在多季炼制暂停时可用。")
                      : undefined
            }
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
              void onRunAction(
                () => dispatchWindowCommand(cmd),
                op === "multi_end" && !isActiveSealJob ? "craft_masterwork" : "refining",
                "craft_forge",
              );
            }}
          >
            {label}
          </button>
          );
        })}
      </div>
    </section>
  );
}
