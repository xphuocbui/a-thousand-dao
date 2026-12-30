/**
 * Read-only diplomacy summary for anyone who cannot act for the sect (`T-066`).
 *
 * Replaces the per-relation Ally / Truce / Rally buttons, which an onlooker can never press,
 * with relation counts and the relations that matter. Neutral relations stay behind one toggle.
 */

import { useState } from "react";
import type { SectWarDto } from "@ttd/bridge-types";
import { EntityLink, diplomacyColorVar, formatNum, type UiLang } from "../../components/index.js";
import {
  classifyRelation,
  relationLabel,
  summarizeOutsiderDiplomacy,
  type OutsiderRelationKind,
} from "./sect_contracts.js";
import { trSect } from "./sect_helpers.js";

const COUNT_KINDS: readonly OutsiderRelationKind[] = ["war", "truce", "ally", "vassal", "rival", "neutral"];

export interface SectDiplomacySummaryProps {
  readonly diplomacy: readonly SectWarDto[];
  readonly sectName: string;
  readonly isMember: boolean;
  readonly lang: UiLang;
}

/** Explains who may act, then shows relation counts and a button-free relation list. */
export function SectDiplomacySummary({ diplomacy, sectName, isMember, lang }: SectDiplomacySummaryProps) {
  const [showAll, setShowAll] = useState(false);
  const { counts, notable } = summarizeOutsiderDiplomacy(diplomacy);
  const rows = showAll ? [...notable, ...diplomacy.filter((d) => classifyRelation(d) === "neutral")] : notable;

  return (
    <div data-testid="sect-diplomacy-summary" style={{ display: "flex", flexDirection: "column", gap: 6 }}>
      <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }} data-testid="sect-diplomacy-summary-note">
        {isMember
          ? trSect(lang, "Inner Disciples may rally the war banner. Elders and the Sect Head decide alliances and truces.", "Nội Môn Đệ Tử được cổ vũ chiến kỳ. Trưởng Lão và Tông Chủ quyết định kết minh, hưu chiến.", "内门弟子可鼓舞战旗，结盟与停战由长老及宗主定夺。")
          : trSect(lang, `Only members of ${sectName} can act on its diplomacy.`, `Chỉ đệ tử ${sectName} mới được can dự ngoại giao của tông môn.`, `唯有${sectName}弟子方可参与其外交。`)}
      </div>

      <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }} data-testid="sect-diplomacy-counts">
        {COUNT_KINDS.filter((k) => counts[k] > 0).map((kind) => (
          <span
            key={kind}
            data-relation={kind}
            style={{ display: "inline-flex", alignItems: "baseline", gap: 5, padding: "3px 9px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-well)", fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}
          >
            <strong style={{ fontVariantNumeric: "tabular-nums", color: kind === "neutral" ? "var(--ttd-ink-muted)" : diplomacyColorVar(kind) }}>{counts[kind]}</strong>
            {relationLabel(kind, lang)}
          </span>
        ))}
      </div>

      {rows.length === 0 && (
        <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }} data-testid="sect-diplomacy-quiet">
          {trSect(lang, "No wars, alliances or vassals. It is at peace with every sect it deals with.", "Không có chiến sự, đồng minh hay phụ thuộc. Tông môn đang yên ổn với các tông khác.", "无战事、同盟或附庸，与各宗相安无事。")}
        </div>
      )}
      {rows.length > 0 && (
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(250px, 1fr))", gap: 4, maxHeight: 260, overflowY: "auto" }} data-testid="sect-diplomacy-summary-rows">
          {rows.map((rel) => {
            const kind = classifyRelation(rel);
            return (
              <div
                key={rel.sect_id}
                data-testid={`sect-relation-${rel.sect_id}`}
                style={{ display: "flex", alignItems: "baseline", gap: 6, padding: "4px 7px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-recess)", fontSize: "var(--ttd-text-compact)" }}
              >
                <span style={{ flex: 1, minWidth: 0 }}>
                  <EntityLink entityKey={rel.sect_id} label={rel.sect_name} targetKind="sect" />
                </span>
                <span style={{ color: kind === "neutral" ? "var(--ttd-ink-muted)" : diplomacyColorVar(kind), fontWeight: 600, whiteSpace: "nowrap" }}>
                  {relationLabel(kind, lang)}
                  {kind === "truce" && typeof rel.truce_seasons_left === "number" && rel.truce_seasons_left > 0
                    ? trSect(lang, ` (${rel.truce_seasons_left} seasons)`, ` (${rel.truce_seasons_left} mùa)`, `（${rel.truce_seasons_left} 季）`)
                    : ""}
                </span>
                <span style={{ fontVariantNumeric: "tabular-nums", color: "var(--ttd-ink-muted)", minWidth: 28, textAlign: "right" }}>{formatNum(rel.relation_score, 0)}</span>
              </div>
            );
          })}
        </div>
      )}
      {counts.neutral > 0 && (
        <button type="button" className="ttd-tooltip-link" aria-expanded={showAll} data-testid="btn-sect-diplomacy-toggle" onClick={() => setShowAll((v) => !v)} style={{ alignSelf: "flex-start", fontSize: "var(--ttd-text-compact)" }}>
          {showAll
            ? trSect(lang, "Hide neutral sects", "Ẩn các tông trung lập", "隐藏中立宗门")
            : trSect(lang, `Show ${counts.neutral} neutral sects`, `Hiện ${counts.neutral} tông trung lập`, `显示 ${counts.neutral} 个中立宗门`)}
        </button>
      )}
    </div>
  );
}
