/**
 * Middle cards of `CharacterOverviewTab` matching v1 `06_character.png` (`V07`):
 * - `TRAITS` inset (`badge_star_dao.png` + `10px` `BrassDivider`, full 2-row box at `>= 1500px`,
 *   `44×44` medallion chips when non-empty; single slim row only in compact `<1500px`).
 * - `LINH CĂN · <TIER> · X<SPEED>` inset (`seal_way_keystoned.png` + `10px` `BrassDivider`,
 *   `20px` element icons, `52px` label col, `14px` gauges w/ `#4E5A68` slate-steel `Kim`,
 *   zero footer sentence).
 * - `VITALS` inset (`res_lifespan.png` + `10px` `BrassDivider`, 2×3 `minHeight: 50` recessed tiles,
 *   `24×24` sockets, `18px` `#2B2118` espresso values, aligned `Vitality` / `Pill toxicity` copy).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties via `character_styles.ts`.
 */

import { useEffect } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import {
  formatNum,
  isDocumentColorblind,
  resolveElementIcon,
  warmImageUrls,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  ELEMENT_ROOT_SPECS,
  VITAL_ICON_URLS,
  describeSpiritRootTier,
  findStatTotal,
  formatAccentedSlug,
  iconSocketStyle,
  qualityGrade,
  trChar,
} from "./character_helpers.js";
import { computeBacklashPreviewPct } from "./character_logic.js";
import {
  CHAR_INSET_STYLE,
  CHAR_SUBHEAD_STYLE,
  CHAR_TILE_STYLE,
  charGaugeTroughStyle,
  type CharLayoutMode,
} from "./character_styles.js";
import { BrassDivider } from "./CharacterPortraitFrame.js";

export interface CharacterOverviewMidCardsProps {
  readonly data: CharacterView;
  readonly lang: UiLang;
  readonly layoutMode: CharLayoutMode;
}

/** v1-parity `TRAITS` box + side-by-side `LINH CĂN` and `VITALS` section cards. */
export function CharacterOverviewMidCards({
  data,
  lang,
  layoutMode,
}: CharacterOverviewMidCardsProps) {
  const isCompact = layoutMode === "compact";
  const isMid = layoutMode === "mid";
  const rootBarH = isCompact ? 10 : isMid ? 12 : 14;
  const traitChipPx = isCompact ? 32 : isMid ? 38 : 44;

  useEffect(() => {
    void warmImageUrls([
      "/assets/icons/ui/badge_star_dao.png",
      "/assets/icons/ui/seal_way_keystoned.png",
      "/assets/icons/hud/res_lifespan.png",
      ...ELEMENT_ROOT_SPECS.map((el) => el.icon),
      ...Object.values(VITAL_ICON_URLS),
    ]);
  }, []);

  const liveHpCur = findStatTotal(data, "hp_cur") ?? findStatTotal(data, "khi_huyet_cur");
  const liveHpMax = findStatTotal(data, "khi_huyet_max") ?? findStatTotal(data, "hp_max");
  const hpPctMod = findStatTotal(data, "khi_huyet_pct") ?? findStatTotal(data, "health_pct");
  const liveLinhLuc = findStatTotal(data, "linh_luc_max") ?? findStatTotal(data, "linh_luc");
  const linhLucPctMod = findStatTotal(data, "linh_luc_pct") ?? findStatTotal(data, "linh_luc_max_pct");
  const liveThanThuc = findStatTotal(data, "than_thuc_max") ?? findStatTotal(data, "than_thuc");
  const thanThucPctMod = findStatTotal(data, "than_thuc_pct");
  const vitalityPct =
    data.lifespan_max > 0
      ? Math.max(0, Math.min(100, Math.round(((data.lifespan_max - data.age) / data.lifespan_max) * 100)))
      : 100;

  const hasLiveRoots = ELEMENT_ROOT_SPECS.some(
    (el) => findStatTotal(data, `linh_can_${el.key}`) !== null,
  );
  const activeRoots = ELEMENT_ROOT_SPECS.filter(
    (el) => (findStatTotal(data, `linh_can_${el.key}`) ?? 0) > 0,
  );
  const activeElementText = data.cong_phap
    .flatMap((cp) => cp.elements)
    .join(" ")
    .toLowerCase();

  const rootCountForTitle = hasLiveRoots
    ? activeRoots.length
    : ELEMENT_ROOT_SPECS.filter(
        (el) =>
          activeElementText.includes(el.key) ||
          activeElementText.includes(el.enHint.toLowerCase()) ||
          activeElementText.includes(el.label.toLowerCase()),
      ).length;
  const rootTier = describeSpiritRootTier(rootCountForTitle, lang);
  const rootsHeading =
    rootCountForTitle > 0
      ? `${trChar(lang, "LINH CĂN", "LINH CĂN", "灵根")} · ${rootTier.label} · ×${rootTier.speedMult.toFixed(2)}`
      : trChar(lang, "LINH CĂN", "LINH CĂN", "灵根");

  const fmtModSub = (pct: number | null): string =>
    pct !== null && Math.abs(pct) > 0.01 ? `${pct > 0 ? "+" : ""}${formatNum(pct, 1)}%` : "";

  const vitalCells = [
    {
      id: "health",
      statKey: "khi_huyet_max",
      gloss: trChar(lang, "Maximum combat life pool", "Giới hạn khí huyết chiến đấu", "斗法气血上限"),
      label: trChar(lang, "Health", "Khí huyết", "气血"),
      value:
        liveHpMax !== null && liveHpMax > 0
          ? liveHpCur !== null
            ? `${formatNum(liveHpCur, 0)} / ${formatNum(liveHpMax, 0)}`
            : formatNum(liveHpMax, 0)
          : "—",
      sub: fmtModSub(hpPctMod),
      subColor: "var(--ttd-ink-muted)",
    },
    {
      id: "linh_luc",
      statKey: "linh_luc_max",
      gloss: trChar(lang, "Spiritual energy fueling arts", "Linh lực vận hành pháp thuật", "催动术法之灵力"),
      label: trChar(lang, "Spiritual Power", "Linh lực", "灵力"),
      value: liveLinhLuc !== null && liveLinhLuc > 0 ? formatNum(liveLinhLuc, 0) : "—",
      sub: fmtModSub(linhLucPctMod),
      subColor: "var(--ttd-ink-muted)",
    },
    {
      id: "than_thuc",
      statKey: "than_thuc_max",
      gloss: trChar(lang, "Spirit sense for perception & control", "Thần thức cảm tri & ngự vật", "神识感知与御物"),
      label: trChar(lang, "Divine Sense", "Thần thức", "神识"),
      value: liveThanThuc !== null && liveThanThuc > 0 ? formatNum(liveThanThuc, 0) : "—",
      sub: fmtModSub(thanThucPctMod),
      subColor: "var(--ttd-ink-muted)",
    },
    {
      id: "vitality",
      statKey: null,
      gloss: trChar(lang, "Share of remaining lifespan", "Tỷ lệ thọ nguyên còn lại", "剩余寿元比例"),
      label: trChar(lang, "Vitality", "Sinh cơ", "生机"),
      value: `${vitalityPct}%`,
      sub: "",
      subColor: "var(--ttd-ink-muted)",
    },
    {
      id: "dan_doc",
      statKey: "dan_doc",
      gloss: trChar(lang, "Accumulated pill residue slowing cultivation", "Đan độc tích tụ làm chậm tu luyện", "丹毒积聚减缓修炼"),
      label: trChar(lang, "Pill toxicity", "Đan độc", "丹毒"),
      value: formatNum(data.dan_doc, 0),
      sub: (() => {
        const hasImmunity =
          data.traits.some((tr) => tr.id.toLowerCase().includes("dan_doc_no_penalty")) ||
          data.stats.some((st) => st.key.toLowerCase() === "dan_doc_no_penalty" && st.total > 0);
        if (hasImmunity) {
          return trChar(lang, "Exempt (dan_doc_no_penalty)", "Miễn nhiễm (0% phạt)", "免疫（无修炼惩罚）");
        }
        const pct = Math.round(Math.min(100, (data.dan_doc / 200) * 100));
        return trChar(lang, `${pct}% pill penalty`, `${pct}% phạt đan`, `丹毒惩罚${pct}%`);
      })(),
      subColor: data.dan_doc > 0 ? "var(--ttd-delta-neg)" : "var(--ttd-ink-muted)",
    },
    {
      id: "tam_ma",
      statKey: "tam_ma",
      gloss: trChar(lang, "Inner demon risk triggering breakthrough backlash", "Tâm ma gây phản phệ khi đột phá", "心魔易致突破反噬"),
      label: trChar(lang, "Heart demon", "Tâm ma", "心魔"),
      value: formatNum(data.tam_ma, 0),
      sub: (() => {
        const daoTam = findStatTotal(data, "dao_tam") ?? 0;
        const qiDevPct = findStatTotal(data, "qi_deviation_pct") ?? 0;
        const net = computeBacklashPreviewPct(data.tam_ma, daoTam, qiDevPct);
        return trChar(lang, `backlash ${net}%`, `phản phệ ${net}%`, `反噬${net}%`);
      })(),
      subColor: data.tam_ma > 0 ? "var(--ttd-delta-neg)" : "var(--ttd-ink-muted)",
    },
  ];

  const traitsEmptyNote = trChar(
    lang,
    "None yet: deeds and fate give traits as your life goes on.",
    "Chưa có: hành trạng và cơ duyên sẽ ban đặc tính theo thời gian.",
    "暂无：历经红尘机缘后渐得特质。",
  );

  return (
    <>
      {/* 2. TRAITS — full 2-row box at >=1500px; compact slim bar only <1500px */}
      {isCompact && data.traits.length === 0 ? (
        <section
          style={{
            ...CHAR_INSET_STYLE,
            padding: "4px 8px",
            flexDirection: "row",
            alignItems: "center",
            gap: 6,
          }}
        >
          <span
            style={{
              display: "inline-flex",
              alignItems: "center",
              gap: 4,
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-compact)",
              fontWeight: 700,
              letterSpacing: "0.05em",
              color: "var(--ttd-ink-dark)",
            }}
          >
            <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
            {trChar(lang, "TRAITS", "ĐẶC TÍNH", "特质")}
          </span>
          <span style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            · {traitsEmptyNote}
          </span>
        </section>
      ) : (
        <section style={{ ...CHAR_INSET_STYLE, padding: "3px 9px", gap: 2 }}>
          <div style={CHAR_SUBHEAD_STYLE}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
              {trChar(lang, "TRAITS", "ĐẶC TÍNH", "特质")}
            </span>
          </div>
          <BrassDivider height={6} />
          {data.traits.length === 0 ? (
            <div style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)", padding: 0, lineHeight: 1.2 }}>
              {traitsEmptyNote}
            </div>
          ) : (
            <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }}>
              {data.traits.map((tr) => {
                const firstChar = tr.name.trim()[0];
                const monogram = firstChar !== undefined ? firstChar.toUpperCase() : null;
                return (
                  <div
                    key={`${tr.category}-${tr.id}`}
                    tabIndex={0}
                    {...createTooltipTriggerProps({
                      entityKey: `trait:${tr.id}`,
                      inlineFallback: buildInlineTooltip(
                        `trait:${tr.id}`,
                        tr.name,
                        tr.category,
                        trChar(lang, "Trait", "Đặc tính", "特质"),
                      ),
                    })}
                    style={{
                      position: "relative",
                      width: traitChipPx,
                      height: traitChipPx,
                      borderRadius: "50%",
                      border: "2px solid var(--ttd-brass-bright)",
                      backgroundColor: "var(--ttd-lacquer-bg)",
                      color: "var(--ttd-gold-text)",
                      display: "inline-flex",
                      alignItems: "center",
                      justifyContent: "center",
                      fontFamily: "var(--ttd-font-heading)",
                      fontSize: "var(--ttd-text-large)",
                      fontWeight: 700,
                      boxShadow: "0 1px 2px var(--ttd-shadow)",
                    }}
                  >
                    {monogram !== null ? (
                      monogram
                    ) : (
                      <img
                        src="/assets/icons/ui/badge_star_dao.png"
                        alt=""
                        aria-hidden="true"
                        width={Math.round(traitChipPx * 0.55)}
                        height={Math.round(traitChipPx * 0.55)}
                        decoding="sync"
                        style={{ objectFit: "contain" }}
                      />
                    )}
                  </div>
                );
              })}
            </div>
          )}
        </section>
      )}

      {/* 3. Side-by-side LINH CĂN + VITALS */}
      <div
        style={{
          display: "grid",
          gridTemplateColumns: "minmax(0, 1.05fr) minmax(0, 0.95fr)",
          gap: 6,
          alignItems: "stretch",
        }}
      >
        {/* Left: LINH CĂN */}
        <section style={{ ...CHAR_INSET_STYLE, padding: "3px 9px", gap: 2 }}>
          <div style={CHAR_SUBHEAD_STYLE}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
              <img src="/assets/icons/ui/seal_way_keystoned.png" alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
              {rootsHeading}
            </span>
          </div>
          <BrassDivider height={6} />
          <div style={{ display: "flex", flexDirection: "column", gap: 3, flex: 1, justifyContent: "center" }}>
            {ELEMENT_ROOT_SPECS.map((el) => {
              const livePurity = findStatTotal(data, `linh_can_${el.key}`);
              const matched = hasLiveRoots
                ? (livePurity ?? 0) > 0
                : activeElementText.includes(el.key) ||
                  activeElementText.includes(el.enHint.toLowerCase()) ||
                  activeElementText.includes(el.label.toLowerCase());
              const displayPurity =
                livePurity !== null && livePurity > 0 ? Math.round(livePurity) : null;
              const rootGrade = displayPurity !== null ? qualityGrade(displayPurity, lang) : null;
              const elLabel = lang === "zh_CN" ? el.zhLabel : el.label;
              const affBonus = findStatTotal(data, "element_affinity_pct");
              const fillPct =
                displayPurity !== null
                  ? Math.max(4, Math.min(100, displayPurity))
                  : matched
                    ? Math.max(28, Math.min(92, 48 + (affBonus ?? 0)))
                    : 0;
              return (
                <div
                  key={el.key}
                  tabIndex={0}
                  style={{
                    display: "grid",
                    gridTemplateColumns: `${isCompact ? 16 : 20}px ${isCompact ? 38 : 52}px minmax(0, 1fr) 74px`,
                    alignItems: "center",
                    gap: isCompact ? 4 : 6,
                    fontSize: isCompact ? "var(--ttd-text-compact)" : "var(--ttd-text-small)",
                  }}
                  {...createTooltipTriggerProps({
                    entityKey: `ui:char:root:${el.key}`,
                    inlineFallback: {
                      key: `ui:char:root:${el.key}`,
                      title: `${elLabel} (${el.enHint})`,
                      subtitle: trChar(lang, "Spirit Root", "Linh Căn", "灵根"),
                      body_markup:
                        displayPurity !== null
                          ? `${trChar(lang, "Purity", "Độ tinh thuần", "纯度")}: ${displayPurity} (${rootGrade?.label ?? ""})`
                          : matched
                            ? trChar(lang, "Attuned spiritual root", "Linh căn tương hợp", "灵根相合")
                            : trChar(lang, "Absent innate root", "Chưa có linh căn hệ này", "无此灵根"),
                      breakdown: data.stats.find((s) => s.key === `linh_can_${el.key}`)?.breakdown ?? null,
                      wiki_slug: null,
                    },
                  })}
                >
                  <img
                    src={resolveElementIcon(el.key, isDocumentColorblind())}
                    alt=""
                    width={isCompact ? 16 : 20}
                    height={isCompact ? 16 : 20}
                    decoding="sync"
                    style={{ objectFit: "contain", opacity: matched ? 1 : 0.45 }}
                  />
                  <span style={{ color: matched ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)", fontWeight: matched ? 700 : 500, opacity: matched ? 1 : 0.6 }}>
                    {elLabel}
                  </span>
                  <div style={charGaugeTroughStyle(rootBarH)}>
                    {fillPct > 0 && (
                      <div
                        style={{
                          width: `${fillPct}%`,
                          height: "100%",
                          backgroundColor: el.barColorVar,
                        }}
                      />
                    )}
                  </div>
                  <span
                    style={{
                      textAlign: "right",
                      fontSize: isCompact ? "var(--ttd-text-compact)" : "var(--ttd-text-small)",
                      color: matched ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)",
                      fontVariantNumeric: "tabular-nums",
                      whiteSpace: "nowrap",
                    }}
                  >
                    {displayPurity !== null ? (
                      <>
                        <strong>{displayPurity}</strong>{" "}
                        <span style={{ color: rootGrade?.colorVar ?? "var(--ttd-ink-gilt)", fontWeight: 700 }}>
                          {rootGrade?.label}
                        </span>
                      </>
                    ) : matched ? (
                      trChar(lang, "Att.", "Hợp", "合")
                    ) : (
                      "—"
                    )}
                  </span>
                </div>
              );
            })}
          </div>
          {data.qualified_variant_elems.length > 0 && (
            <div
              style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 4, paddingTop: 2 }}
              data-testid="character-variant-roots"
            >
              <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-muted)" }}>
                {trChar(lang, "Variant:", "Biến dị:", "变异灵根:")}
              </span>
              {data.qualified_variant_elems.map((elem) => (
                <span
                  key={elem}
                  style={{
                    display: "inline-flex",
                    alignItems: "center",
                    gap: 3,
                    padding: "1px 6px",
                    borderRadius: 2,
                    border: "1px solid var(--ttd-sepia-line)",
                    backgroundColor: "var(--ttd-parchment-base)",
                    color: "var(--ttd-ink-dark)",
                    fontSize: "var(--ttd-text-compact)",
                    fontWeight: 600,
                  }}
                >
                  <img src={resolveElementIcon(elem, isDocumentColorblind())} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                  {formatAccentedSlug(elem)}
                </span>
              ))}
            </div>
          )}
        </section>

        {/* Right: VITALS 2×3 icon grid */}
        <section style={{ ...CHAR_INSET_STYLE, padding: "3px 9px", gap: 2 }}>
          <div style={CHAR_SUBHEAD_STYLE}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/hud/res_lifespan.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
              {trChar(lang, "VITALS", "SINH MỆNH", "生命体征")}
            </span>
          </div>
          <BrassDivider height={6} />
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 3, flex: 1 }}>
            {vitalCells.map((vc) => {
              const statRow = vc.statKey !== null ? data.stats.find((s) => s.key === vc.statKey) : undefined;
              return (
                <div
                  key={vc.id}
                  tabIndex={0}
                  style={{
                    ...CHAR_TILE_STYLE,
                    minHeight: isCompact ? 34 : 38,
                    padding: isCompact ? "3px 5px" : "3px 6px",
                    alignItems: "center",
                    gap: 5,
                  }}
                  {...createTooltipTriggerProps({
                    entityKey: `ui:char:vital:${vc.id}`,
                    inlineFallback: {
                      key: `ui:char:vital:${vc.id}`,
                      title: vc.label,
                      subtitle: vc.value + (vc.sub.length > 0 ? ` · ${vc.sub}` : ""),
                      body_markup: vc.gloss,
                      breakdown: statRow?.breakdown ?? null,
                      wiki_slug: null,
                    },
                  })}
                >
                  <span style={iconSocketStyle(isCompact ? 20 : 22)}>
                    <img
                      src={VITAL_ICON_URLS[vc.id] ?? "/assets/icons/hud/res_lifespan.png"}
                      alt=""
                      width={isCompact ? 16 : 18}
                      height={isCompact ? 16 : 18}
                      decoding="sync"
                      style={{ objectFit: "contain" }}
                    />
                  </span>
                  <div style={{ minWidth: 0, display: "flex", flexDirection: "column", gap: 0 }}>
                    <span style={{ fontSize: isCompact ? "var(--ttd-text-xs)" : "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-dark)", lineHeight: 1.1 }}>
                      {vc.label}
                    </span>
                    <div style={{ display: "flex", flexWrap: "wrap", alignItems: "baseline", gap: "0 5px" }}>
                      <span
                        style={{
                          fontSize: isCompact ? "var(--ttd-text-small)" : "var(--ttd-text-body)",
                          fontWeight: 700,
                          color: "var(--ttd-ink-dark)",
                          fontVariantNumeric: "tabular-nums",
                          lineHeight: 1.1,
                        }}
                      >
                        {vc.value}
                      </span>
                      {vc.sub.length > 0 && (
                        <span style={{ fontSize: "var(--ttd-text-xs)", color: vc.subColor, lineHeight: 1.08, whiteSpace: "nowrap" }}>
                          {vc.sub}
                        </span>
                      )}
                    </div>
                  </div>
                </div>
              );
            })}
          </div>
        </section>
      </div>
    </>
  );
}
