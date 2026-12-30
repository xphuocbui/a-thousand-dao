/**
 * Borderless v1 Character Window Header Strip (`character_window.gd` `_build_header`):
 * - Lifespan readout with cinnabar warning tint, `"Nearing Limit"` warning badge, and breakdown tooltip.
 * - Combat rating with `~` provisional marker and rated-fights tooltip.
 * - Social status badge (`Dao Companion of X` / `Vowed Widow` / `Vowed Celibate` / `Widowed` / `Solitary`) + tooltip.
 * - Realm · Stage + Sect EntityLink.
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`.
 */

import type { CharacterView } from "@ttd/bridge-types";
import { EntityLink, formatNum, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  formatCharRealm,
  formatCombatRating,
  formatStageLabel,
  realmIconUrl,
  trChar,
} from "./character_helpers.js";
import {
  computeLifespanHeaderInfo,
  isProvisionalCombatRating,
  resolveSocialStatusBadge,
} from "./character_header_helpers.js";
import { computeFlooredLifespanMetrics } from "./character_display_helpers.js";

export interface CharacterHeaderStripProps {
  readonly data: CharacterView;
  readonly lang: UiLang;
}

/** Renders the top status strip directly on warm aged parchment matching v1 `_build_header`. */
export function CharacterHeaderStrip({ data, lang }: CharacterHeaderStripProps) {
  const lifeInfo = computeLifespanHeaderInfo(data);
  const lifeFloor = computeFlooredLifespanMetrics(data.age, data.lifespan_max);
  const ratingInfo = formatCombatRating(data.combat_rating, lang, 0);
  const hasNumericRating =
    data.combat_rating !== null && Number.isFinite(data.combat_rating) && data.combat_rating > 0;
  const provisional = isProvisionalCombatRating(data);
  const ratingDisplay = hasNumericRating
    ? `${trChar(lang, "Power", "Chiến lực", "战力")} ${provisional ? "~" : ""}${ratingInfo.text}`
    : ratingInfo.text;
  const socialStatus = resolveSocialStatusBadge(data, lang);

  const lifespanTipProps = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: `ui:char:lifespan:${data.person_id}`,
    inlineFallback: {
      key: `ui:char:lifespan:${data.person_id}`,
      title: trChar(lang, "Lifespan (Thọ Nguyên)", "Thọ Nguyên", "寿元"),
      subtitle: `${formatNum(lifeFloor.ageFloor, 0)} / ${formatNum(lifeFloor.maxFloor, 0)} (${lifeInfo.remainingPct}%)`,
      body_markup: lifeInfo.warn
        ? trChar(
            lang,
            "Nearing natural lifespan limit. When age reaches lifespan, this life ends unless you break through or extend longevity.",
            "Sắp chạm giới hạn thọ nguyên. Khi tuổi đạt mức thọ nguyên, kiếp này sẽ kết thúc nếu không đột phá hoặc duyên thọ.",
            "大限将至。若未能突破境界或延寿，寿尽之时此生将终。",
          )
        : trChar(
            lang,
            "When age reaches lifespan, this life ends.",
            "Khi tuổi đạt đến thọ nguyên, kiếp này sẽ kết thúc.",
            "年岁抵达寿元上限时，此生终结。",
          ),
      breakdown: lifeInfo.breakdown,
      wiki_slug: null,
    },
  });

  const powerTipBody = ratingInfo.clamped
    ? trChar(
        lang,
        `Displayed power clamped from raw value ${formatNum(data.combat_rating ?? 0, 1)}.`,
        `Chiến lực hiển thị được giới hạn từ giá trị gốc ${formatNum(data.combat_rating ?? 0, 1)}.`,
        `显示战力由原始值 ${formatNum(data.combat_rating ?? 0, 1)} 截断。`,
      )
    : provisional
      ? trChar(
          lang,
          "Provisional combat rating (~) estimated before enough rated fights settle your standing.",
          "Chiến lực ước lượng tạm thời (~) trước khi có đủ trận xếp hạng để định chuẩn.",
          "暂估战力（~），待经历足够定级斗法后趋于稳定。",
        )
      : trChar(
          lang,
          "Combat rating derived from rated fights and compiled pure-duel performance.",
          "Chiến lực tính từ các trận xếp hạng và sức chiến đấu thực tế.",
          "由定级斗法与纯斗法表现推演而成的战力评级。",
        );

  const powerTipProps = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: `ui:char:rating:${data.person_id}`,
    inlineFallback: buildInlineTooltip(
      `ui:char:rating:${data.person_id}`,
      trChar(lang, "Combat Rating", "Chiến lực", "战力评级"),
      powerTipBody,
      ratingDisplay,
    ),
  });

  const socialBg =
    socialStatus.tone === "gilt"
      ? "var(--ttd-danger-mid-bg)"
      : socialStatus.tone === "jade"
        ? "var(--ttd-danger-low-bg)"
        : "var(--ttd-parchment-tab)";
  const socialFg =
    socialStatus.tone === "gilt"
      ? "var(--ttd-ink-gilt)"
      : socialStatus.tone === "jade"
        ? "var(--ttd-delta-pos)"
        : "var(--ttd-ink-dark)";

  return (
    <div
      data-testid="character-header-strip"
      style={{
        display: "flex",
        flexWrap: "wrap",
        alignItems: "center",
        gap: "4px 14px",
        padding: "2px 6px",
        fontSize: "var(--ttd-text-small)",
        color: "var(--ttd-ink-dark)",
        fontVariantNumeric: "tabular-nums",
      }}
    >
      <span
        tabIndex={0}
        data-testid="char-header-lifespan"
        data-warn={lifeInfo.warn ? "true" : "false"}
        {...lifespanTipProps}
        style={{
          display: "inline-flex",
          alignItems: "center",
          gap: 5,
          color: lifeInfo.warn ? "var(--ttd-delta-neg)" : "var(--ttd-ink-dark)",
          fontWeight: lifeInfo.warn ? 700 : 400,
        }}
      >
        <img src="/assets/icons/hud/res_lifespan.png" alt="" width={16} height={16} decoding="sync" style={{ objectFit: "contain" }} />
        <span>
          {trChar(lang, "Age", "Tuổi", "年龄")} {formatNum(lifeFloor.ageFloor, 0)} / {formatNum(lifeFloor.maxFloor, 0)}{" "}
          <span style={{ color: lifeInfo.warn ? "var(--ttd-delta-neg)" : "var(--ttd-ink-muted)" }}>
            ({trChar(
              lang,
              `${lifeInfo.remainingYears}y left`,
              `còn ${lifeInfo.remainingYears} năm`,
              `余 ${lifeInfo.remainingYears} 年`,
            )})
          </span>
        </span>
        {lifeInfo.warn && (
          <span
            data-testid="char-header-lifespan-warn"
            style={{
              display: "inline-flex",
              alignItems: "center",
              gap: 3,
              padding: "1px 6px",
              borderRadius: 2,
              border: "1px solid var(--ttd-delta-neg)",
              backgroundColor: "var(--ttd-danger-high-bg)",
              color: "var(--ttd-delta-neg)",
              fontSize: "var(--ttd-text-xs)",
              fontWeight: 700,
            }}
          >
            <img src="/assets/icons/ui/badge_warn_brass.png" alt="" width={12} height={12} style={{ objectFit: "contain" }} />
            {trChar(lang, "Nearing Limit", "Gần cạn thọ", "寿元将尽")}
          </span>
        )}
      </span>

      <span
        tabIndex={0}
        data-testid="char-header-rating"
        data-provisional={provisional ? "true" : "false"}
        style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 600 }}
        {...powerTipProps}
      >
        <img src="/assets/icons/hud/res_rating.png" alt="" width={16} height={16} decoding="sync" style={{ objectFit: "contain" }} />
        {ratingDisplay}
      </span>

      <span
        tabIndex={0}
        data-testid="char-header-social-status"
        {...createTooltipTriggerProps<HTMLSpanElement>({
          entityKey: `ui:char:social:${data.person_id}`,
          inlineFallback: buildInlineTooltip(
            `ui:char:social:${data.person_id}`,
            socialStatus.label,
            socialStatus.fact !== null ? `${socialStatus.detail} · ${socialStatus.fact}` : socialStatus.detail,
            socialStatus.status,
          ),
        })}
        style={{
          display: "inline-flex",
          alignItems: "center",
          gap: 4,
          padding: "1px 7px",
          borderRadius: 2,
          border: "1px solid var(--ttd-sepia-line)",
          backgroundColor: socialBg,
          color: socialFg,
          fontSize: "var(--ttd-text-xs)",
          fontWeight: 700,
        }}
      >
        <img src={socialStatus.icon} alt="" width={13} height={13} decoding="sync" style={{ objectFit: "contain" }} />
        {socialStatus.label}
      </span>

      <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 600 }}>
        <img src={realmIconUrl(data.realm_index)} alt="" width={16} height={16} decoding="sync" style={{ objectFit: "contain" }} />
        {formatCharRealm(data.realm_index, lang)} · {formatStageLabel(data.stage, lang)}
      </span>

      <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
        <img src="/assets/icons/hud/res_sect.png" alt="" width={16} height={16} decoding="sync" style={{ objectFit: "contain" }} />
        {data.sect_id !== null && /^s\d+$/i.test(data.sect_id) ? (
          <>
            <EntityLink entityKey={data.sect_id} label={data.sect_name ?? data.sect_id} targetKind="sect" />
            {typeof data.sect_contribution === "number" && Number.isFinite(data.sect_contribution) && (
              <span
                data-testid="char-header-sect-contribution"
                style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}
              >
                ({trChar(lang, "Contrib", "Cống hiến", "贡献")} {formatNum(data.sect_contribution, 0)})
              </span>
            )}
          </>
        ) : (
          trChar(lang, "Loose Cultivator", "Tán tu", "散修")
        )}
      </span>
    </div>
  );
}
