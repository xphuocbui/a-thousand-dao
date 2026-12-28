/**
 * Story Chain cards (`StoryCard`) and `RegionalRumorLeadsPanel` for Quests (`quests_window.gd:1213-1635`).
 * Strictly zero raw color literals, zero untyped casts.
 */

import { formatNum, humanizeSlug, navigateToWindow, uiText, type UiLang } from "../../components/index.js";
import type { QuestRumorLeadDto, QuestStoryDto } from "./quest_types_helpers.js";

export function StoryCard({ story, lang }: { readonly story: QuestStoryDto; readonly lang: UiLang }) {
  const hasPlace = Boolean(story.target_place_id && /^l\d+$/i.test(story.target_place_id));
  return (
    <article className="ttd-quest-card" data-testid={`quest-story-card-${story.story_id}`}>
      <div className="ttd-quest-card-watermark" aria-hidden="true" />
      <div style={{ display: "flex", gap: 9, alignItems: "flex-start", position: "relative" }}>
        <span className="ttd-quest-socket">
          <img src="/assets/icons/ui/win_news.png" alt="" aria-hidden="true" width={28} height={28} decoding="sync" />
        </span>
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
            <strong style={{ color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-small)" }}>{story.title}</strong>
            <div style={{ display: "inline-flex", gap: 4, flexWrap: "wrap" }}>
              {story.stage && <span className="ttd-quest-pill">{uiText(lang, "Stage", "Giai đoạn", "阶段")} {story.stage}</span>}
              {story.status && <span className="ttd-quest-pill">{humanizeSlug(story.status)}</span>}
            </div>
          </div>

          <div className="ttd-quest-stage-well">
            {story.last_event && (
              <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
                <strong>{uiText(lang, "Last event:", "Diễn biến cuối:", "最新事件：")}</strong> {story.last_event}
              </div>
            )}
            <div style={{ display: "flex", flexWrap: "wrap", gap: 8, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
              {typeof story.budget_left === "number" && (
                <span>{uiText(lang, "Budget left", "Ngân sách còn", "剩余预算")}: <strong>{formatNum(story.budget_left, 0)} LT</strong></span>
              )}
              {typeof story.items_left === "number" && (
                <span>{uiText(lang, "Items left", "Vật phẩm còn", "剩余道具")}: <strong>{story.items_left}</strong></span>
              )}
              {typeof story.timeout_left === "number" && (
                <span style={{ color: story.timeout_left <= 2 ? "var(--ttd-delta-neg)" : "var(--ttd-ink-gilt)", fontWeight: 700 }}>
                  {uiText(lang, "Timeout left", "Thời hạn còn", "剩余期限")}: {story.timeout_left} {uiText(lang, "seasons", "mùa", "季")}
                </span>
              )}
            </div>
          </div>

          {hasPlace && (
            <div>
              <button
                type="button"
                className="ttd-wood-btn"
                onClick={() => navigateToWindow("places", story.target_place_id!)}
              >
                <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
                {uiText(lang, "Locate", "Vị trí", "定位")}
              </button>
            </div>
          )}
        </div>
      </div>
    </article>
  );
}

export function RegionalRumorLeadsPanel({
  leads,
  lang,
}: {
  readonly leads: readonly QuestRumorLeadDto[];
  readonly lang: UiLang;
}) {
  if (leads.length === 0) return null;
  return (
    <section
      className="ttd-v1-inset ttd-quests-inset"
      data-testid="quests-regional-rumor-leads"
      style={{ marginTop: 8, display: "flex", flexDirection: "column", gap: 6 }}
    >
      <div className="ttd-quests-sec-hdr" style={{ marginBottom: 2 }}>
        <img src="/assets/icons/ui/bubble_explore.png" alt="" aria-hidden="true" width={16} height={16} decoding="sync" />
        <span className="ttd-quests-sec-title">
          {uiText(lang, `Regional Rumor Leads (${leads.length})`, `Manh Mối Tin Đồn Vùng (${leads.length})`, `各州传闻线索 (${leads.length})`)}
        </span>
        <span className="ttd-quests-sec-filigree" aria-hidden="true" />
      </div>
      <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(220px, 1fr))", gap: 6 }}>
        {leads.map((lead) => (
          <div
            key={lead.id}
            style={{
              padding: "6px 8px", borderRadius: 2, border: "1px solid var(--ttd-sepia-line)",
              backgroundColor: "var(--ttd-parchment-card)", display: "flex", flexDirection: "column", gap: 3,
            }}
          >
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 4 }}>
              <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}>{lead.title}</strong>
              {lead.source && <span className="ttd-quest-pill">{humanizeSlug(lead.source)}</span>}
            </div>
            {lead.summary && <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{lead.summary}</div>}
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)" }}>
              <span style={{ color: "var(--ttd-ink-gilt)" }}>{lead.region_name ?? "—"}</span>
              {lead.place_id && (
                <button
                  type="button"
                  className="ttd-tooltip-link"
                  style={{ color: "var(--ttd-ink-link)", fontSize: "var(--ttd-text-xs)" }}
                  onClick={() => navigateToWindow("places", lead.place_id!)}
                >
                  {uiText(lang, "Locate ›", "Xem vị trí ›", "定位 ›")}
                </button>
              )}
            </div>
          </div>
        ))}
      </div>
    </section>
  );
}
