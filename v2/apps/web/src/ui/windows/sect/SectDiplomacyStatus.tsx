/**
 * Diplomacy status sub-panels extracted from `SectActionDialogs.tsx` (`sect_window.gd:3845-4405`):
 * - War Weariness & Compact Breach gauges
 * - Rival Realm Crest + Strength vs You preview before challenging Sect Head
 * - `ThienXuOutmatchedBanner` (`strength_ratio < 1.15x`)
 */

import {
  PILL_BADGE_STYLE,
  formatNum,
  formatRealm,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { resolveSectRealmCrestUrl } from "./SectRosterSection.js";
import { trSect } from "./sect_helpers.js";

export interface SectPoliticsGaugesProps {
  readonly warWeariness: number;
  readonly compactBreach: number;
  readonly lang: UiLang;
}

/** Renders War Weariness (0..100%) and Northern Star Compact Breach (0..3.0) gauges with tooltips. */
export function SectPoliticsGauges({ warWeariness, compactBreach, lang }: SectPoliticsGaugesProps) {
  const wwPct = Math.max(0, Math.min(100, warWeariness));
  const cbPct = Math.max(0, Math.min(100, (compactBreach / 3) * 100));
  const wwTip = createTooltipTriggerProps<HTMLDivElement>({
    entityKey: "ui:sect:war_weariness",
    inlineFallback: buildInlineTooltip(
      "ui:sect:war_weariness",
      trSect(lang, "War Weariness", "Mệt Mỏi Chiến Tranh", "厌战度"),
      trSect(lang, "High War Weariness depresses disciple morale, treasury income, and prolongs truces.", "Mệt mỏi chiến tranh cao làm giảm sĩ khí đệ tử và nguồn thu quốc khố.", "高厌战度将降低弟子士气并削减国库收入。"),
      `${formatNum(wwPct, 0)}%`,
    ),
  });
  const cbTip = createTooltipTriggerProps<HTMLDivElement>({
    entityKey: "ui:sect:compact_breach",
    inlineFallback: buildInlineTooltip(
      "ui:sect:compact_breach",
      trSect(lang, "Compact Breach", "Vi Phạm Bắc Thần Ước", "违约度"),
      trSect(lang, "At 1.50+ Compact Breach, rivals may petition Thiên Xu Tông for sanctions.", "Đạt từ 1.50 trở lên, các tông đối thủ có thể thỉnh cầu Thiên Xu Tông chế tài.", "违约度达到 1.50 及以上时，敌对宗门可向天枢宗请愿制裁。"),
      formatNum(compactBreach, 2),
    ),
  });

  return (
    <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6, fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
      <div {...wwTip} data-testid="sect-war-weariness-gauge" style={{ padding: "5px 7px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-base)", cursor: "help" }}>
        <div style={{ display: "flex", justifyContent: "space-between", marginBottom: 3 }}>
          <span style={{ color: "var(--ttd-ink-muted)" }}>{trSect(lang, "War Weariness", "Mệt mỏi chiến sự", "厌战度")}</span>
          <strong style={{ color: wwPct >= 50 ? "var(--ttd-cinnabar-light)" : "var(--ttd-ink-dark)" }}>{formatNum(wwPct, 0)}%</strong>
        </div>
        <div className="ttd-kit-bar-trough" style={{ height: 6 }}>
          <div style={{ width: `${wwPct}%`, height: "100%", backgroundColor: wwPct >= 50 ? "var(--ttd-cinnabar-light)" : "var(--ttd-brass-bright)" }} />
        </div>
      </div>

      <div {...cbTip} data-testid="sect-compact-breach-gauge" style={{ padding: "5px 7px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-base)", cursor: "help" }}>
        <div style={{ display: "flex", justifyContent: "space-between", marginBottom: 3 }}>
          <span style={{ color: "var(--ttd-ink-muted)" }}>{trSect(lang, "Compact Breach", "Vi phạm Ước", "违约度")}</span>
          <strong style={{ color: compactBreach >= 1.5 ? "var(--ttd-cinnabar-light)" : "var(--ttd-ink-gilt)" }}>{formatNum(compactBreach, 2)} / 3.00</strong>
        </div>
        <div className="ttd-kit-bar-trough" style={{ height: 6 }}>
          <div style={{ width: `${cbPct}%`, height: "100%", backgroundColor: compactBreach >= 1.5 ? "var(--ttd-cinnabar-light)" : "var(--ttd-jade)" }} />
        </div>
      </div>
    </div>
  );
}

export interface SectRivalStrengthPreviewProps {
  readonly leaderName: string;
  /** Live leader realm; null when the server has none. */
  readonly leaderRealmIndex: number | null;
  /** Server power number from the leader's rating; null when unrated. */
  readonly leaderPower: number | null;
  readonly playerRealmIndex: number;
  readonly playerPower: number | null;
  readonly lang: UiLang;
}

/** Renders Rival Realm Crest + Strength vs You preview card before challenging Sect Head. */
export function SectRivalStrengthPreview({
  leaderName,
  leaderRealmIndex,
  leaderPower,
  playerRealmIndex,
  playerPower,
  lang,
}: SectRivalStrengthPreviewProps) {
  const ratio = leaderPower !== null && leaderPower > 0 && playerPower !== null ? playerPower / leaderPower : null;
  const favorable = ratio !== null && ratio >= 1.05;
  const risky = ratio !== null && ratio < 0.85;
  const powerText = (value: number | null): string =>
    value !== null ? formatNum(value, 0) : trSect(lang, "unrated", "chưa xếp hạng", "未评级");
  return (
    <div
      data-testid="sect-rival-strength-preview"
      style={{
        display: "flex",
        alignItems: "center",
        justifyContent: "space-between",
        flexWrap: "wrap",
        gap: 8,
        padding: "5px 8px",
        borderRadius: 2,
        border: `1px solid ${risky ? "var(--ttd-cinnabar-light)" : "var(--ttd-brass-line)"}`,
        backgroundColor: "var(--ttd-parchment-well)",
        fontSize: "var(--ttd-text-xs)",
        fontVariantNumeric: "tabular-nums",
      }}
    >
      <div style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
        {leaderRealmIndex !== null && <img src={resolveSectRealmCrestUrl(leaderRealmIndex)} alt="" width={18} height={18} style={{ objectFit: "contain" }} />}
        <span>
          <strong>{leaderName}</strong>{leaderRealmIndex !== null ? ` (${formatRealm(leaderRealmIndex, lang)})` : ""} · {trSect(lang, "Power", "Chiến lực", "战力")} {powerText(leaderPower)}
        </span>
      </div>
      <div style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
        <img src={resolveSectRealmCrestUrl(playerRealmIndex)} alt="" width={16} height={16} style={{ objectFit: "contain" }} />
        <span>
          {trSect(lang, "You", "Bạn", "你")}: {powerText(playerPower)}
        </span>
        {ratio !== null && <span
          style={{
            ...PILL_BADGE_STYLE,
            borderColor: favorable ? "var(--ttd-jade)" : risky ? "var(--ttd-cinnabar-light)" : "var(--ttd-brass-bright)",
            color: favorable ? "var(--ttd-jade)" : risky ? "var(--ttd-cinnabar-light)" : "var(--ttd-ink-gilt)",
            fontWeight: 700,
          }}
        >
          {ratio.toFixed(2)}×
        </span>}
      </div>
    </div>
  );
}

/** Displays `ThienXuOutmatchedBanner` when petitioner + keeper combined strength ratio < 1.15x. */
export function ThienXuOutmatchedBanner({ strengthRatio, lang }: { readonly strengthRatio: number; readonly lang: UiLang }) {
  if (strengthRatio >= 1.15) return null;
  return (
    <div
      data-testid="sect-thien-xu-outmatched-banner"
      style={{
        display: "flex",
        alignItems: "center",
        gap: 6,
        padding: "5px 8px",
        borderRadius: 2,
        border: "1px solid var(--ttd-cinnabar-light)",
        backgroundColor: "var(--ttd-delta-bad-bg)",
        fontSize: "var(--ttd-text-xs)",
        color: "var(--ttd-delta-neg)",
      }}
    >
      <img src="/assets/icons/ui/badge_warn_brass.png" alt="" width={15} height={15} style={{ objectFit: "contain", flexShrink: 0 }} />
      <span>
        {trSect(
          lang,
          `Outmatched Warning (${strengthRatio.toFixed(2)}× < 1.15×): Thiên Xu Tông may decline armed intervention while the aggressor holds superior military strength.`,
          `Cảnh báo chênh lực (${strengthRatio.toFixed(2)}× < 1.15×): Thiên Xu Tông có thể từ chối xuất quân khi kẻ xâm lược mạnh hơn rõ rệt.`,
          `战力劣势警告（${strengthRatio.toFixed(2)}× < 1.15×）：敌宗军力占优，天枢宗可能会拒绝武力干预。`,
        )}
      </span>
    </div>
  );
}
