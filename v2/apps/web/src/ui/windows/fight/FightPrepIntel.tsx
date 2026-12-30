/** Enemy Intel and Odds Preview cards of the Fight Preparation overlay. */

import type { FightPlaybackView } from "@ttd/bridge-types";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { elementIconUrl, prettySlug, realmIconUrl, realmLabel } from "./fight_dashboard_data.js";
import { trFight } from "./fight_l10n.js";

/** Pure odds estimate (`10%..92%`) from side A vs side B realm & HP caps for pre-fight preview. */
export function estimatePreFightOddsPct(playback: FightPlaybackView | null): number {
  if (playback === null) return 50;
  const aScore = playback.side_a.hp_max * (1 + playback.side_a.realm_index * 0.45) + playback.side_a.qi_max * 1.4;
  const bScore = playback.side_b.hp_max * (1 + playback.side_b.realm_index * 0.45) + playback.side_b.qi_max * 1.4;
  const ratio = aScore / Math.max(1, aScore + bScore);
  return Math.max(10, Math.min(92, Math.round(ratio * 100)));
}

/** Shows the foe on screen and a rough win estimate against them. */
export function FightPrepIntel({ playback, lang }: {
  readonly playback: FightPlaybackView | null;
  readonly lang: SupportedUiLocale;
}) {
  const foe = playback?.side_b ?? null;
  const oddsPct = estimatePreFightOddsPct(playback);
  return (
    <>
      <section data-testid="prep-enemy-intel" style={{ padding: 10, borderRadius: 3, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-recess)", display: "flex", flexDirection: "column", gap: 6 }}>
        <strong style={{ color: "var(--ttd-brass-bright)", textTransform: "uppercase", fontSize: "var(--ttd-text-xs)" }}>
          {trFight(lang, "Enemy Intel", "Tình Báo Đối Thủ", "敌方情报")}
        </strong>
        {foe !== null ? (
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
            <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
              <img src={realmIconUrl(foe.realm_index)} alt="" width={24} height={24} />
              <div>
                <strong>{foe.name}</strong>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                  {realmLabel(foe.realm_index, lang)} · {prettySlug(foe.element)}
                </div>
              </div>
            </div>
            <div style={{ textAlign: "right", fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
              <div>HP {Math.round(foe.hp_max).toLocaleString()}</div>
              <div>Qi {Math.round(foe.qi_max).toLocaleString()}</div>
            </div>
          </div>
        ) : (
          <span style={{ color: "var(--ttd-bone-muted)" }}>{trFight(lang, "Opponent scouted upon launch.", "Sẽ trinh sát đối thủ khi bắt đầu.", "开战时侦察对手。")}</span>
        )}
        {foe !== null && (
          <div style={{ display: "flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)" }}>
            <img src={elementIconUrl(foe.element)} alt="" width={14} height={14} />
            <span>{trFight(lang, `Primary Element: ${prettySlug(foe.element)}`, `Ngũ Hành Chính: ${prettySlug(foe.element)}`, `主属性：${prettySlug(foe.element)}`)}</span>
          </div>
        )}
      </section>

      <section data-testid="prep-odds-preview" style={{ padding: 10, borderRadius: 3, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-recess)", display: "flex", flexDirection: "column", gap: 5 }}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
          <strong style={{ color: "var(--ttd-brass-bright)", textTransform: "uppercase", fontSize: "var(--ttd-text-xs)" }}>
            {trFight(lang, "Odds Preview", "Dự Đoán Tỷ Lệ Thắng", "胜率预估")}
          </strong>
          <strong style={{ color: oddsPct >= 60 ? "var(--ttd-jade)" : oddsPct >= 40 ? "var(--ttd-amber-wood)" : "var(--ttd-cinnabar-light)" }}>
            {oddsPct}%
          </strong>
        </div>
        <div className="ttd-kit-bar-trough" style={{ height: 10 }}>
          <div style={{ height: "100%", width: `${oddsPct}%`, backgroundColor: oddsPct >= 60 ? "var(--ttd-jade)" : oddsPct >= 40 ? "var(--ttd-brass-bright)" : "var(--ttd-cinnabar)" }} />
        </div>
      </section>
    </>
  );
}
