/**
 * Insect Colonies tab for the Song-Ming Beasts & Colonies window.
 *
 * Uses all 8 verified `/assets/icons/insects/*.png` artwork icons (real painted
 * insect portraits), swarm population bars, mode controls, LT substitute
 * toggle, evolve/hatch/cull/disband actions.
 */

import { useState } from "react";
import type { InsectColonyDto, ItemCardDto } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  formatNum,
  humanizeSlug,
  stableAssetHash,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { PANEL_CARD_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";

const COLONY_MODES = ["breed", "dormant", "harvest", "guard", "combat"] as const;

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
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onColonyOp: (
    op: string,
    colonyId: string,
    targetId?: string | null,
    valueI32?: number | null,
    valueBool?: boolean | null,
  ) => void;
}

/** Insect Colonies tab with painted insect art and swarm management controls. */
export function InsectsTab({
  colonies,
  broodItems,
  lang,
  busy,
  onColonyOp,
}: InsectsTabProps) {
  const [selectedBroodId, setSelectedBroodId] = useState<string>("");
  const activeBroodId = selectedBroodId.length > 0 ? selectedBroodId : (broodItems[0]?.id ?? "");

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
                {br.name} ({br.id})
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

      {colonies.length === 0 ? (
        <div style={NOTICE_STYLE} data-testid="colonies-empty">
          {uiText(lang, "No insect colonies established.", "Chưa nuôi dưỡng trùng bầy nào.")}
        </div>
      ) : (
        <div style={LIST_STACK_STYLE}>
          {colonies.map((col) => {
            const swarmPct = Math.max(8, Math.min(100, (col.population / 500) * 100));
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
                      {humanizeSlug(col.species)} · {formatNum(col.population, 0)} {uiText(lang, "swarm", "cá thể")}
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
                    onClick={() =>
                      onColonyOp(
                        "set_colony_deploy",
                        col.colony_id,
                        null,
                        col.deployed ? 0 : Math.max(1, col.population),
                        !col.deployed,
                      )
                    }
                  >
                    {col.deployed ? uiText(lang, "Deployed", "Đang xuất trận") : uiText(lang, "Deploy", "Xuất trận")}
                  </button>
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
                    disabled={busy}
                    onClick={() => onColonyOp("evolve_swarm", col.colony_id)}
                  >
                    {uiText(lang, "Evolve Swarm", "Tiến hóa")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busy}
                    onClick={() => onColonyOp("cull_colony", col.colony_id, null, 10)}
                  >
                    {uiText(lang, "Cull", "Loại bớt")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busy}
                    onClick={() => onColonyOp("disband_colony", col.colony_id)}
                  >
                    {uiText(lang, "Disband", "Giải tán")}
                  </button>
                </div>
              </article>
            );
          })}
        </div>
      )}
    </section>
  );
}
