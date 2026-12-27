/**
 * Bordered v1 News & Chronicle card (`W21-12-02`).
 *
 * Keeps `resolveNewsCategoryIcon(row.category)` as the primary `36px` emblem even
 * for Chronicles (moving `seal_jade.png` to a crisp `14px` corner seal), enforces
 * `>= 14px` + `decoding="sync"` on all inline icons, and wires `createTooltipTriggerProps`
 * onto every entity jump chip for pointer, keyboard focus, and `Q`/`F2` inspection.
 */

import type { MouseEvent } from "react";
import type { NewsRowDto } from "@ttd/bridge-types";
import {
  RichMarkupText,
  formatSeason,
  inferWindowKindForEntity,
  navigateToWindow,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  formatNewsCategoryLabel,
  formatNewsEntityFallbackLabel,
  isNewsworthyCategory,
  resolveEntityChipIcon,
  resolveNewsCategoryIcon,
  resolveSeasonIcon,
} from "./news_helpers.js";

export type ExtendedNewsRowDto = NewsRowDto & {
  readonly entity_labels?: Readonly<Record<string, string>>;
};

export interface NewsRowCardProps {
  readonly row: ExtendedNewsRowDto;
  readonly lang: UiLang;
  readonly isChronicle?: boolean;
  readonly isUnread?: boolean;
}

export function NewsRowCard({
  row,
  lang,
  isChronicle = false,
  isUnread = false,
}: NewsRowCardProps) {
  const highlighted = isChronicle || isNewsworthyCategory(row.category);
  const catIcon = resolveNewsCategoryIcon(row.category);
  const seasonIcon = resolveSeasonIcon(row.season);

  const uniqueEntities: string[] = [];
  const seen = new Set<string>();
  for (const eid of row.entity_ids) {
    const clean = eid.trim();
    if (clean.length === 0 || seen.has(clean)) continue;
    seen.add(clean);
    uniqueEntities.push(clean);
    if (uniqueEntities.length >= 6) break;
  }

  const handleChipClick = (ev: MouseEvent<HTMLButtonElement>, eid: string): void => {
    ev.stopPropagation();
    const targetKind = inferWindowKindForEntity(eid);
    const cleaned = eid.replace(/^(person|sect|prov|place|market|mk):/i, "").trim();
    navigateToWindow(targetKind, cleaned);
  };

  return (
    <article
      className={`ttd-news-card${highlighted ? " ttd-news-card-major" : ""}`}
      data-testid={`news-row-${row.id}`}
    >
      <span className="ttd-news-socket" aria-hidden="true">
        <img src={catIcon} alt="" width={36} height={36} decoding="sync" style={{ objectFit: "contain" }} />
        {isChronicle && (
          <img
            src="/assets/ui/ornaments/seal_jade.png"
            alt=""
            width={14}
            height={14}
            decoding="sync"
            className="ttd-news-socket-seal"
          />
        )}
      </span>

      <div className="ttd-news-card-body">
        <div className="ttd-news-card-top">
          <span className="ttd-news-date">
            <img src={seasonIcon} alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
            {uiText(lang, `Year ${row.year}`, `Năm ${row.year}`, `第${row.year}年`)} · {formatSeason(row.season, lang)}
          </span>

          <div className="ttd-news-badges">
            {isUnread && (
              <span className="ttd-news-pill-new">
                {uiText(lang, "NEW", "MỚI", "新")}
              </span>
            )}
            <span className={highlighted ? "ttd-news-pill-major" : "ttd-news-pill-acq"}>
              <img
                src={highlighted ? "/assets/icons/ui/badge_star_dao.png" : "/assets/icons/ui/bubble_people.png"}
                alt=""
                aria-hidden="true"
                width={14}
                height={14}
                decoding="sync"
                style={{ objectFit: "contain" }}
              />
              {highlighted
                ? uiText(lang, "Newsworthy", "Đáng chú ý", "要闻")
                : uiText(lang, "Acquaintances", "Người quen", "相识")}
            </span>
            <span className="ttd-news-pill-cat">
              <img src={catIcon} alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
              {formatNewsCategoryLabel(row.category, lang)}
            </span>
          </div>
        </div>

        <div>
          <RichMarkupText markup={row.text_markup} />
        </div>

        {uniqueEntities.length > 0 && (
          <div className="ttd-news-chips" data-testid={`news-chips-${row.id}`}>
            {uniqueEntities.map((eid) => {
              const label = formatNewsEntityFallbackLabel(eid, row.entity_labels?.[eid], lang);
              const chipTip = createTooltipTriggerProps<HTMLButtonElement>({
                entityKey: eid,
                inlineFallback: buildInlineTooltip(
                  eid,
                  label,
                  uiText(lang, "Click to inspect in detail.", "Nhấn để xem chi tiết.", "点击查看详情。"),
                ),
              });
              return (
                <button
                  key={`${row.id}-${eid}`}
                  type="button"
                  className="ttd-news-chip"
                  data-entity-key={eid}
                  onClick={(ev) => handleChipClick(ev, eid)}
                  {...chipTip}
                >
                  <img
                    src={resolveEntityChipIcon(eid)}
                    alt=""
                    aria-hidden="true"
                    width={14}
                    height={14}
                    decoding="sync"
                    style={{ objectFit: "contain" }}
                  />
                  <span>{label}</span>
                  <span aria-hidden="true">›</span>
                </button>
              );
            })}
          </div>
        )}
      </div>
    </article>
  );
}
