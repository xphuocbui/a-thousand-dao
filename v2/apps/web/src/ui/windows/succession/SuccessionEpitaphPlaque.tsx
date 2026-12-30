/**
 * v1 dark rosewood `EpitaphScroll` memorial plaque for Succession (`V19` SU-01, SU-04).
 *
 * Replaces the wrong `thien_dao_header.png` landscape banner with a carved memorial
 * plaque carrying an embedded `5%` `watermark_bagua.png`, `64x64` memorial crest,
 * lifetime highlights (`age`, `peak_realm_index`, `estate_lt`, `past_lives_count`),
 * and `10px` brass filigree rule.
 */

import type { SuccessionDetailView } from "@ttd/bridge-types";
import {
  WATERMARK_BAGUA_URL,
  formatLt,
  formatNum,
  formatRealm,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  SUCCESSION_MEMORIAL_ICON,
  SUCCESSION_SEAL_JADE,
  SUCCESSION_SEAL_VERMILION,
} from "./succession_helpers.js";

export interface SuccessionEpitaphPlaqueProps {
  readonly data: Pick<
    SuccessionDetailView,
    "post_death" | "person_name" | "death_cause" | "age" | "peak_realm_index" | "estate_lt" | "past_lives_count"
  > & Partial<Pick<SuccessionDetailView, "ascended" | "birth_mode">>;
  readonly lang: UiLang;
}

/** Death causes the simulation records; anything else falls back to a readable slug. */
const DEATH_CAUSES: Readonly<Record<string, readonly [string, string, string]>> = {
  old_age: ["died of old age", "thọ nguyên đã tận", "寿元耗尽"],
  peaceful_retirement: ["retired peacefully", "quy ẩn thanh nhàn", "安然归隐"],
  duel: ["fell in a duel", "bại vong trong quyết đấu", "殁于决斗"],
  coloc_duel: ["fell in a duel", "bại vong trong quyết đấu", "殁于决斗"],
  arc_duel: ["fell in a duel", "bại vong trong quyết đấu", "殁于决斗"],
  forced_duel: ["fell in a forced duel", "bại vong trong trận bị ép đấu", "殁于强行约战"],
  vendetta_ambush: ["ambushed in a vendetta", "bị phục kích báo thù", "遭仇家伏杀"],
  trib_death: ["fell to the Heavenly Tribulation", "vẫn lạc dưới Thiên Kiếp", "殒于天劫"],
  mercy_execute: ["was put to death", "bị xử tử", "遭处决"],
  extreme_execution: ["was put to death", "bị xử tử", "遭处决"],
  avenged_kin: ["was slain to avenge kin", "bị giết để báo thù thân tộc", "为血亲复仇者所杀"],
};

/** Readable cause of death for the plaque line. */
export function formatDeathCause(cause: string, lang: UiLang): string {
  const known = DEATH_CAUSES[cause.trim().toLowerCase()];
  return known !== undefined ? uiText(lang, ...known) : humanizeSlug(cause);
}

/** Dark rosewood MemorialPlaque with embedded Bagua watermark and lifetime summary pills. */
export function SuccessionEpitaphPlaque({ data, lang }: SuccessionEpitaphPlaqueProps) {
  return (
    <header
      data-testid="succession-epitaph-plaque"
      style={{
        position: "relative",
        overflow: "hidden",
        padding: "10px 14px",
        borderRadius: 2,
        border: "2px solid var(--ttd-brass-bright)",
        backgroundColor: "var(--ttd-lacquer-header)",
        color: "var(--ttd-gold-text)",
        display: "flex",
        flexDirection: "column",
        gap: 8,
        flexShrink: 0,
      }}
    >
      <img
        src={WATERMARK_BAGUA_URL}
        alt=""
        aria-hidden="true"
        style={{
          position: "absolute",
          right: 18,
          top: "50%",
          transform: "translateY(-50%)",
          width: 180,
          height: 180,
          objectFit: "contain",
          opacity: 0.06,
          pointerEvents: "none",
        }}
      />

      <div style={{ position: "relative", zIndex: 1, display: "flex", alignItems: "center", gap: 14, flexWrap: "wrap" }}>
        <span
          style={{
            width: 64,
            height: 64,
            flexShrink: 0,
            borderRadius: 3,
            border: "2px solid var(--ttd-brass-bright)",
            backgroundColor: "var(--ttd-lacquer-deep)",
            display: "inline-flex",
            alignItems: "center",
            justifyContent: "center",
          }}
        >
          <img
            src={data.post_death ? SUCCESSION_SEAL_VERMILION : SUCCESSION_SEAL_JADE}
            alt=""
            aria-hidden="true"
            width={44}
            height={44}
            decoding="sync"
            style={{ objectFit: "contain" }}
          />
        </span>

        <div style={{ flex: 1, minWidth: 220, display: "flex", flexDirection: "column", gap: 3 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
            <img src={SUCCESSION_MEMORIAL_ICON} alt="" aria-hidden="true" width={18} height={18} decoding="sync" />
            <h2
              style={{
                margin: 0,
                fontFamily: "var(--ttd-font-heading)",
                fontSize: "var(--ttd-text-title)",
                fontWeight: 700,
                color: "var(--ttd-gold-tab)",
              }}
            >
              {data.post_death
                ? uiText(lang, "Legacy & Succession", "Di Trạch & Truyền Thừa", "遗泽与传承")
                : uiText(lang, "Lineage & Heir Planning", "Gia Tộc & Người Kế Vị", "世系与继承筹划")}
            </h2>
          </div>
          <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-gold-text)" }}>
            <strong>{data.person_name}</strong>
            {data.ascended === true
              ? ` · ${uiText(lang, "ascended to the Upper Realm", "đã phi thăng Thượng Giới", "已飞升上界")}`
              : data.death_cause !== null && ` · ${formatDeathCause(data.death_cause, lang)}`}
            {typeof data.birth_mode === "string" && data.birth_mode.length > 0 && (
              <span data-testid="succession-birth-mode">
                {` · ${data.birth_mode === "tu_dinh"
                  ? uiText(lang, "Self-Made life", "Đời Tự Định", "自定之命")
                  : uiText(lang, "Fated life", "Đời Thiên Định", "天定之命")}`}
              </span>
            )}
          </div>
        </div>

        <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap", fontVariantNumeric: "tabular-nums" }}>
          {(
            [
              [uiText(lang, "Age", "Tuổi thọ", "寿元"), formatNum(Math.floor(data.age), 0)],
              [uiText(lang, "Peak Realm", "Cảnh giới", "最高境界"), formatRealm(data.peak_realm_index, lang)],
              [uiText(lang, "Estate after tax", "Di sản sau thuế", "税后遗产"), formatLt(data.estate_lt)],
              [uiText(lang, "Past Lives", "Tiền kiếp", "前世"), String(data.past_lives_count)],
            ] as const
          ).map(([label, val]) => (
            <div
              key={label}
              style={{
                padding: "4px 10px",
                borderRadius: 2,
                border: "1px solid var(--ttd-brass-line)",
                backgroundColor: "var(--ttd-lacquer-bg)",
                display: "flex",
                flexDirection: "column",
                minWidth: 84,
              }}
            >
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-text)", textTransform: "uppercase" }}>
                {label}
              </span>
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-gold-tab)" }}>{val}</strong>
            </div>
          ))}
        </div>
      </div>

      <hr style={{ ...FILIGREE_RULE_STYLE, position: "relative", zIndex: 1 }} />
    </header>
  );
}
