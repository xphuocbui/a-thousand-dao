/**
 * Achievements, Origin Unlock Gallery, and Past-Lives Chronicle sub-tabs for Codex (`codex/`).
 */

import type { CodexStateView } from "@ttd/bridge-types";
import {
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatNum,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../../components/index.js";
import {
  CODEX_EARNED_ICON,
  CODEX_MEMORIAL_ICON,
  resolveOriginBanner,
} from "./codex_helpers.js";

export function CodexOriginsTab({
  data,
  lang,
}: {
  readonly data: CodexStateView;
  readonly lang: UiLang;
}) {
  return (
    <>
      <section style={SECTION_STYLE}>
        <h3 style={SECTION_TITLE_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img src={CODEX_EARNED_ICON} alt="" aria-hidden="true" width={16} height={16} />
            {uiText(lang, "Achievements Showcase", "Thành Tựu")}
          </span>
          <span style={SUBTLE_LABEL_STYLE}>{data.achievements.length} / 50</span>
        </h3>
        <div className="ttd-kit-bar-trough" style={{ height: 9 }}>
          <div
            style={{
              height: "100%",
              width: `${Math.min(100, (data.achievements.length / 50) * 100).toFixed(1)}%`,
              backgroundColor: "var(--ttd-brass-bright)",
              borderRadius: 2,
            }}
          />
        </div>
        {data.achievements.length === 0 ? (
          <div style={NOTICE_STYLE}>
            {uiText(lang, "No achievements unlocked yet.", "Chưa mở khóa thành tựu.")}
          </div>
        ) : (
          <div
            style={{
              display: "grid",
              gridTemplateColumns: "repeat(auto-fill, minmax(175px, 1fr))",
              gap: 6,
            }}
          >
            {data.achievements.map((ach) => (
              <div
                key={ach}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 6,
                  padding: "5px 7px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-brass-bright)",
                  backgroundColor: "var(--ttd-parchment-light)",
                  color: "var(--ttd-ink-dark)",
                  fontSize: "var(--ttd-text-xs)",
                  fontWeight: 600,
                }}
              >
                <img src={CODEX_EARNED_ICON} alt="" aria-hidden="true" width={16} height={16} style={{ flexShrink: 0 }} />
                <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{ach}</span>
              </div>
            ))}
          </div>
        )}
      </section>

      <section style={SECTION_STYLE}>
        <h3 style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "Unlocked Origins Gallery", "Xuất Thân Đã Mở")}</span>
          <span style={SUBTLE_LABEL_STYLE}>{data.unlocked_origins.length}</span>
        </h3>
        <div
          style={{
            display: "grid",
            gridTemplateColumns: "repeat(auto-fill, minmax(180px, 1fr))",
            gap: 8,
          }}
        >
          {data.unlocked_origins.map((orig, idx) => (
            <div
              key={orig}
              style={{
                borderRadius: 4,
                overflow: "hidden",
                border: "1px solid var(--ttd-sepia-line)",
                backgroundColor: "var(--ttd-parchment-light)",
              }}
            >
              <img
                src={resolveOriginBanner(orig, idx)}
                alt={humanizeSlug(orig)}
                style={{ width: "100%", height: 50, objectFit: "cover", display: "block" }}
              />
              <div
                style={{
                  padding: "5px 8px",
                  fontSize: "var(--ttd-text-compact)",
                  fontWeight: 600,
                  color: "var(--ttd-ink-gilt)",
                }}
              >
                {humanizeSlug(orig)}
              </div>
            </div>
          ))}
        </div>
      </section>
    </>
  );
}

export function CodexLivesTab({
  data,
  lang,
}: {
  readonly data: CodexStateView;
  readonly lang: UiLang;
}) {
  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src={CODEX_MEMORIAL_ICON} alt="" aria-hidden="true" width={16} height={16} />
          {uiText(lang, "Past-Lives Chronicle", "Sử Ký Tiền Kiếp")}
        </span>
        <span style={SUBTLE_LABEL_STYLE}>{data.past_lives.length}</span>
      </h3>
      {data.past_lives.length === 0 ? (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "This is your first recorded life.", "Đây là kiếp đầu tiên được ghi chép.")}
        </div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
          {data.past_lives.map((life) => (
            <article
              key={`life-${life.life_number}`}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 9,
                padding: "7px 9px",
                border: "1px solid var(--ttd-parchment-border)",
                borderRadius: 4,
                backgroundColor: "var(--ttd-parchment-light)",
                fontSize: "var(--ttd-text-compact)",
              }}
            >
              <img src={CODEX_MEMORIAL_ICON} alt="" aria-hidden="true" width={24} height={24} style={{ flexShrink: 0 }} />
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ display: "flex", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
                  <strong style={{ color: "var(--ttd-ink-gilt)" }}>
                    #{life.life_number} {life.name}
                  </strong>
                  <span style={PILL_BADGE_STYLE}>{life.peak_realm}</span>
                </div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  {humanizeSlug(life.origin_id)} · {formatNum(life.years_lived, 0)}{" "}
                  {uiText(lang, "yr", "năm")} · {life.ending}
                </div>
              </div>
            </article>
          ))}
        </div>
      )}
    </section>
  );
}
