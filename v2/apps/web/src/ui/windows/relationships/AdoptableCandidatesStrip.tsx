/**
 * V1-cloned `Adoptable Candidates` strip for Relationships (`relationships_window.gd:378-484`).
 */

import type { CSSProperties } from "react";
import { EntityLink, formatRealm, uiText, type UiLang } from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { computeSearchDimOpacity, type AdoptableCandidateDto } from "./tie_logic.js";

export interface AdoptableCandidatesStripProps {
  readonly candidates: readonly AdoptableCandidateDto[];
  readonly compact: boolean;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly dimMode: boolean;
  readonly isMatch: (name: string) => boolean;
  readonly onAdopt: (personId: string) => void;
}

const ROLE_PILL_STYLE: CSSProperties = {
  display: "inline-flex", alignItems: "center", gap: 4, padding: "1px 6px", borderRadius: 2,
  border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-lacquer-bg)",
  color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 600,
};

export function AdoptableCandidatesStrip({
  candidates, compact, lang, busy, dimMode, isMatch, onAdopt,
}: AdoptableCandidatesStripProps) {
  if (candidates.length === 0) return null;

  return (
    <section
      className="ttd-v1-inset"
      style={{ padding: "6px 8px", display: "flex", flexDirection: "column", gap: 6 }}
      data-testid="adoptable-candidates-strip"
    >
      <div style={{ display: "flex", alignItems: "center", gap: 7 }}>
        <img src="/assets/icons/ui/tie_kin.png" alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
        <h3 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, color: "var(--ttd-ink-gilt)", letterSpacing: "0.04em" }}>
          {uiText(lang, `ADOPTABLE CANDIDATES (${candidates.length})`, `ỨNG VIÊN NHẬN NGHĨA TỬ (${candidates.length})`, `可收义子候选 (${candidates.length})`)}
        </h3>
        <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, minWidth: 24, width: "auto" }} />
      </div>
      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
        {uiText(
          lang,
          "Eligible disciples and local unparented orphans you can formally adopt as your child (0 seasons).",
          "Đệ tử và cô nhi bản địa đủ điều kiện có thể chính thức nhận làm nghĩa tử (0 mùa).",
          "可正式收为义子的合格弟子或当地孤儿（0 季节）。",
        )}
      </div>
      <div style={{ display: "grid", gridTemplateColumns: compact || candidates.length === 1 ? "1fr" : "repeat(2, minmax(0, 1fr))", gap: 6 }}>
        {candidates.map((cand) => {
          const matched = isMatch(cand.name);
          if (!dimMode && !matched) return null;
          const roleLabel = cand.is_disciple
            ? uiText(lang, "Eligible Disciple", "Đệ tử đủ điều kiện", "合格弟子")
            : uiText(lang, "Unparented Orphan", "Cô nhi không cha mẹ", "无亲孤儿");
          const tip = createTooltipTriggerProps<HTMLButtonElement>({
            entityKey: `ui:rel:adopt_child:${cand.id}`,
            inlineFallback: buildInlineTooltip(
              `ui:rel:adopt_child:${cand.id}`,
              uiText(lang, "Adopt as Child", "Nhận nghĩa tử", "收为义子"),
              uiText(
                lang,
                `Formally adopt ${cand.name} as your child (0 seasons), unlocking child lineage and heir succession.`,
                `Chính thức nhận ${cand.name} làm nghĩa tử (0 mùa), mở khóa huyết mạch kế thừa.`,
                `正式将 ${cand.name} 收为义子（0 季节），开启子嗣传承与继任资格。`,
              ),
            ),
          });
          return (
            <div
              key={cand.id}
              data-testid={`adoptable-candidate-${cand.id}`}
              style={{
                display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8,
                padding: "6px 8px", borderRadius: 2, border: "1px solid var(--ttd-brass-dim)",
                backgroundColor: "var(--ttd-parchment-base)", opacity: computeSearchDimOpacity(matched, dimMode),
              }}
            >
              <div style={{ minWidth: 0, display: "flex", flexDirection: "column", gap: 3 }}>
                <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
                  <EntityLink entityKey={cand.id} label={cand.name} targetKind="character" style={{ fontWeight: 700, fontSize: "var(--ttd-text-small)" }} />
                  <span style={ROLE_PILL_STYLE}>
                    <img src={cand.is_disciple ? "/assets/icons/ui/tie_disciple.png" : "/assets/icons/ui/tie_kin.png"} alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
                    {roleLabel}
                  </span>
                </div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  {formatRealm(cand.realm_index, lang)}
                  {typeof cand.age === "number" && cand.age > 0 ? ` · ${Math.round(cand.age)}y` : ""}
                </div>
              </div>
              <button
                type="button"
                className="ttd-wood-btn"
                disabled={busy}
                data-testid={`btn-adopt-candidate-${cand.id}`}
                style={{ height: 26, padding: "2px 8px", gap: 4, fontSize: "var(--ttd-text-xs)", flexShrink: 0 }}
                onClick={() => onAdopt(cand.id)}
                {...tip}
              >
                <img src="/assets/icons/ui/tie_kin.png" alt="" aria-hidden="true" width={13} height={13} style={{ objectFit: "contain" }} />
                {uiText(lang, "Adopt as Child", "Nhận nghĩa tử", "收为义子")}
              </button>
            </div>
          );
        })}
      </div>
    </section>
  );
}
