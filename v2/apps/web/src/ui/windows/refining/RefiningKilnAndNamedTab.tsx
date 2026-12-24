/**
 * Named Forge (Danh Bảo) & Multi-Step Kiln Control tab for Refining (`refining/`).
 */

import { useState } from "react";
import type { RefiningDetailView } from "@ttd/bridge-types";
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

export interface RefiningKilnAndNamedTabProps {
  readonly data: RefiningDetailView;
  readonly selectedMaterials: readonly string[];
  readonly onRemoveMaterial: (id: string) => void;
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

/** Renders the Named Forge commissioning bench and multi-step kiln controls. */
export function RefiningKilnAndNamedTab({
  data,
  selectedMaterials,
  onRemoveMaterial,
  onPickMaterial,
  customName,
  onCustomNameCommit,
  busyCmd,
  lang,
  onRunAction,
}: RefiningKilnAndNamedTabProps) {
  const [selectedBase, setSelectedBase] = useState<string>(VALID_ARTIFACT_BASES[0] ?? "phi_kiem");
  const [selectedTier, setSelectedTier] = useState<number>(1);
  const [jobKind, setJobKind] = useState<string>(MULTI_JOB_KINDS[0] ?? "seal_phu_bao");
  const cleanNamed = customName.trim();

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
          <UncontrolledTextInput
            id="refining-named-artifact-input"
            className="ttd-input"
            ariaLabel={uiText(lang, "Named artifact inscription", "Danh hiệu pháp bảo")}
            placeholder={uiText(lang, "Inscribe masterwork name...", "Khắc tên danh bảo...")}
            onCommit={onCustomNameCommit}
          />
          <div style={FILTER_ROW_STYLE}>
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
              disabled={busyCmd}
              onClick={() =>
                void onRunAction(
                  () =>
                    dispatchWindowCommand({
                      kind: "refining_op",
                      op: cleanNamed.length > 0 ? "named_forge" : "custom_forge",
                      item_id: null,
                      recipe_id: cleanNamed.length > 0 ? cleanNamed : selectedBase,
                      tier: selectedTier,
                      material_ids: [...selectedMaterials],
                      extra_key: cleanNamed.length > 0 ? cleanNamed : null,
                    }),
                  "craft_masterwork",
                  "craft_forge",
                )
              }
            >
              {cleanNamed.length > 0
                ? uiText(lang, "Inscribe Named Forge", "Khai Lò Danh Bảo")
                : uiText(lang, "Run Custom Forge", "Rèn Tùy Biến")}
            </button>
          </div>
        </div>
      </div>

      {selectedMaterials.length > 0 && (
        <div style={FILTER_ROW_STYLE}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Loaded Slots:", "Nguyên liệu đã đặt:")}</span>
          {selectedMaterials.map((mid) => (
            <button
              key={mid}
              type="button"
              className="ttd-btn ttd-btn-compact"
              style={{ display: "inline-flex", alignItems: "center", gap: 4, padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }}
              onClick={() => onRemoveMaterial(mid)}
            >
              <img src={resolveItemIcon(mid, "material")} alt="" aria-hidden="true" width={14} height={14} />
              <span>{humanizeSlug(mid)} ✕</span>
            </button>
          ))}
        </div>
      )}

      <div style={FILTER_ROW_STYLE}>
        <label style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
          <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Job Kind:", "Loại lò:")}</span>
          <select
            className="ttd-input"
            style={{ flex: "none", width: 148 }}
            value={jobKind}
            data-testid="refining-multi-job-kind"
            onChange={(ev) => setJobKind(ev.target.value)}
          >
            {MULTI_JOB_KINDS.map((kind) => (
              <option key={kind} value={kind}>
                {kind === "seal_phu_bao"
                  ? uiText(lang, "Seal Phù Bảo", "Phong Ấn Phù Bảo")
                  : humanizeSlug(kind)}
              </option>
            ))}
          </select>
        </label>
        {(["multi_begin", "multi_step", "multi_continue", "multi_end"] as const).map((op) => (
          <button
            key={op}
            type="button"
            className={`ttd-btn ttd-btn-compact ${op === "multi_begin" ? "ttd-btn-commit" : ""}`}
            disabled={busyCmd}
            data-testid={`btn-refining-${op}`}
            onClick={() =>
              void onRunAction(
                () =>
                  dispatchWindowCommand({
                    kind: "refining_op",
                    op,
                    item_id: null,
                    recipe_id: op === "multi_begin" ? jobKind : null,
                    tier: selectedTier,
                    material_ids: [...selectedMaterials],
                    extra_key: null,
                  }),
                op === "multi_end" ? "craft_masterwork" : "refining",
                "craft_forge",
              )
            }
          >
            {humanizeSlug(op)}
          </button>
        ))}
      </div>
    </section>
  );
}
