/**
 * Overview tab matching v1 `02_character.png`:
 * - Left column: realm-framed painted portrait, dark Rosewood name plate, 2×3 THIÊN PHÚ grid.
 * - Right column: CULTIVATION cream box + Tu vi bar, TRAITS row, side-by-side LINH CĂN & VITALS.
 *
 * Strictly zero raw `#hex` literals — uses warm parchment tokens from `rosewood.css`.
 */

import { useEffect, useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import {
  formatNum,
  isDocumentColorblind,
  resolveElementIcon,
  type UiLang,
} from "../../components/index.js";
import { computeBacklashPreviewPct } from "./character_logic.js";
import {
  ELEMENT_ROOT_SPECS,
  PARCHMENT_SUBHEAD_STYLE,
  PARCHMENT_TILE_STYLE,
  TALENT_SPECS,
  VITAL_ICON_URLS,
  computeLevelCostFromSpec,
  findStatTotal,
  formatCharRealm,
  formatStageLabel,
  getCachedRealmLadderSpecs,
  iconSocketStyle,
  loadRealmLadderSpecs,
  qualityGrade,
  realmIconUrl,
  trChar,
  type RealmLadderSpec,
} from "./character_helpers.js";
import { BrassDivider, CharacterPortraitFrame } from "./CharacterPortraitFrame.js";

export interface CharacterOverviewTabProps {
  readonly data: CharacterView;
  readonly lang: UiLang;
}

/** Exact v1 `02_character.png` two-column Overview layout rendered on warm cream parchment. */
export function CharacterOverviewTab({ data, lang }: CharacterOverviewTabProps) {
  const [realmSpecs, setRealmSpecs] = useState<readonly RealmLadderSpec[] | null>(() =>
    getCachedRealmLadderSpecs(),
  );

  useEffect(() => {
    if (realmSpecs !== null) return undefined;
    let cancelled = false;
    void loadRealmLadderSpecs().then((loaded) => {
      if (!cancelled) setRealmSpecs(loaded);
    });
    return () => {
      cancelled = true;
    };
  }, [realmSpecs]);

  const realmLabel = formatCharRealm(data.realm_index, lang);
  const stageText = formatStageLabel(data.stage, lang);
  const cultSpeedBonus = findStatTotal(data, "cultivation_speed_pct") ?? 0;

  // Prefer authoritative CharacterView stat rows when present; fall back to exact v1 ladder curve
  // loaded from cultivation_realms.json — never fabricate 39 * 1.45^n or 400 / 56 / 68 guesses.
  const viewLayerReq = findStatTotal(data, "tu_vi_req");
  const viewRate = findStatTotal(data, "tu_vi_rate_season");
  const ladderLayerReq = computeLevelCostFromSpec(realmSpecs, data.realm_index, data.level);
  const layerReq = viewLayerReq !== null && viewLayerReq > 0 ? viewLayerReq : ladderLayerReq;
  const specForRealm =
    realmSpecs !== null && realmSpecs.length > 0
      ? realmSpecs[Math.max(0, Math.min(realmSpecs.length - 1, Math.trunc(data.realm_index)))]
      : undefined;
  const seasonRate =
    viewRate !== null && viewRate > 0
      ? viewRate
      : specForRealm !== undefined && specForRealm.base_rate > 0
        ? specForRealm.base_rate * (1 + cultSpeedBonus / 100)
        : null;
  const tuViPct =
    layerReq !== null && layerReq > 0 ? Math.max(0, Math.min(100, (data.tu_vi / layerReq) * 100)) : 0;
  const remaining = layerReq !== null ? Math.max(0, layerReq - data.tu_vi) : null;
  const seasonsLeft =
    remaining !== null && seasonRate !== null && seasonRate > 0
      ? remaining <= 0
        ? 0
        : Math.ceil(remaining / seasonRate)
      : null;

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

  // Read live linh_can_<el> purities from CharacterView.stats; fall back to Cong Phap tags if absent.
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

  const fmtModSub = (pct: number | null): string =>
    pct !== null && Math.abs(pct) > 0.01 ? `${pct > 0 ? "+" : ""}${formatNum(pct, 1)}%` : "";

  const vitalCells = [
    {
      id: "health",
      label: trChar(lang, "Health", "Khí huyết", "气血"),
      value:
        liveHpMax !== null && liveHpMax > 0
          ? liveHpCur !== null
            ? `${formatNum(liveHpCur, 0)} / ${formatNum(liveHpMax, 0)}`
            : formatNum(liveHpMax, 0)
          : "—",
      sub: liveHpMax !== null && liveHpMax > 0 ? fmtModSub(hpPctMod) : fmtModSub(hpPctMod) || trChar(lang, "Live sheet", "Theo chiến lực", "见战盘"),
      subColor: "var(--ttd-ink-muted)",
    },
    {
      id: "linh_luc",
      label: trChar(lang, "Spiritual Power", "Linh lực", "灵力"),
      value: liveLinhLuc !== null && liveLinhLuc > 0 ? formatNum(liveLinhLuc, 0) : "—",
      sub: fmtModSub(linhLucPctMod),
      subColor: "var(--ttd-ink-muted)",
    },
    {
      id: "than_thuc",
      label: trChar(lang, "Divine Sense", "Thần thức", "神识"),
      value: liveThanThuc !== null && liveThanThuc > 0 ? formatNum(liveThanThuc, 0) : "—",
      sub: fmtModSub(thanThucPctMod),
      subColor: "var(--ttd-ink-muted)",
    },
    {
      id: "vitality",
      label: trChar(lang, "Lifespan", "Thọ nguyên", "寿元余量"),
      value: `${vitalityPct}%`,
      sub: trChar(lang, "remaining", "còn lại", "余寿"),
      subColor: "var(--ttd-ink-muted)",
    },
    {
      id: "dan_doc",
      label: trChar(lang, "Toxicity", "Đan độc", "丹毒"),
      value: formatNum(data.dan_doc, 0),
      sub: (() => {
        const hasImmunity =
          data.traits.some((tr) => tr.id.toLowerCase().includes("dan_doc_no_penalty")) ||
          data.stats.some((st) => st.key.toLowerCase() === "dan_doc_no_penalty" && st.total > 0);
        if (hasImmunity) {
          return trChar(lang, "Exempt (dan_doc_no_penalty)", "Miễn nhiễm (0% phạt)", "免疫（无修炼惩罚）");
        }
        const pct = Math.round(Math.min(100, (data.dan_doc / 200) * 100));
        return trChar(
          lang,
          `${pct}% cult. penalty`,
          `${pct}% giảm tốc độ tu`,
          `修炼速度-${pct}%`,
        );
      })(),
      subColor: data.dan_doc > 0 ? "var(--ttd-delta-neg)" : "var(--ttd-ink-muted)",
    },
    {
      id: "tam_ma",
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

  return (
    <div
      style={{
        display: "grid",
        gridTemplateColumns: "152px minmax(0, 1fr)",
        gap: 7,
        alignItems: "start",
      }}
      data-testid="character-overview-tab"
    >
      {/* LEFT COLUMN: Realm Portrait + Dark Rosewood Name Plate + THIÊN PHÚ 2x3 Grid */}
      <div style={{ display: "flex", flexDirection: "column", gap: 6, minWidth: 0 }}>
        <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
          <CharacterPortraitFrame data={data} />
          <div
            style={{
              padding: "3px 6px",
              borderRadius: 2,
              backgroundColor: "var(--ttd-tab-active-bg)",
              border: "1px solid var(--ttd-brass-bright)",
              color: "var(--ttd-gold-tab)",
              fontFamily: "var(--ttd-font-body)",
              fontSize: "var(--ttd-text-compact)",
              fontWeight: 700,
              textAlign: "center",
              overflow: "hidden",
              textOverflow: "ellipsis",
              whiteSpace: "nowrap",
            }}
            title={data.nickname !== null ? `${data.name} “${data.nickname}”` : data.name}
            data-testid="character-name"
          >
            {data.name}
          </div>
        </div>

        <section style={{ ...PANEL_CARD_STYLE, padding: "4px 5px", gap: 3 }}>
          <div style={PARCHMENT_SUBHEAD_STYLE}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)" }}>
              <img
                src="/assets/icons/ui/badge_star_dao.png"
                alt=""
                width={13}
                height={13}
                style={{ objectFit: "contain" }}
              />
              {trChar(lang, "THIÊN PHÚ", "THIÊN PHÚ", "天赋")}
            </span>
          </div>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 3 }}>
            {TALENT_SPECS.map((spec) => {
              const rawVal = findStatTotal(data, spec.key);
              const displayVal = rawVal !== null && rawVal > 0 ? Math.round(rawVal) : null;
              const grade = displayVal !== null ? qualityGrade(displayVal, lang) : null;
              const specLabel =
                lang === "vi" ? spec.viLabel : lang === "zh_CN" ? spec.zhLabel : spec.enLabel;
              return (
                <div
                  key={spec.key}
                  style={{ ...PARCHMENT_TILE_STYLE, flexDirection: "column", gap: 1, padding: "2px 3px" }}
                  title={
                    displayVal !== null
                      ? `${specLabel} (${spec.glossEn}): ${displayVal} (${grade?.label ?? ""})`
                      : trChar(lang, `${spec.glossEn}: awaiting full sheet sync`, `${spec.viLabel}: chờ đồng bộ chỉ số`, `${spec.zhLabel}：等待数据同步`)
                  }
                >
                  <div style={{ display: "flex", alignItems: "center", gap: 3, minWidth: 0 }}>
                    <span style={iconSocketStyle(15)}>
                      <img src={spec.icon} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                    </span>
                    <span
                      style={{
                        fontSize: "var(--ttd-text-xs)",
                        fontWeight: 700,
                        color: "var(--ttd-ink-dark)",
                        whiteSpace: "nowrap",
                      }}
                    >
                      {specLabel}
                    </span>
                  </div>
                  <div style={{ display: "flex", alignItems: "baseline", justifyContent: "space-between", width: "100%", paddingLeft: 1 }}>
                    <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, fontVariantNumeric: "tabular-nums", color: "var(--ttd-ink-dark)" }}>
                      {displayVal !== null ? displayVal : "—"}
                    </span>
                    {grade !== null && (
                      <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: grade.colorVar }}>
                        {grade.label}
                      </span>
                    )}
                  </div>
                </div>
              );
            })}
          </div>
        </section>
      </div>

      {/* RIGHT COLUMN: CULTIVATION + TRAITS + (LINH CĂN | VITALS) */}
      <div style={{ display: "flex", flexDirection: "column", gap: 6, minWidth: 0 }}>
        {/* 1. CULTIVATION */}
        <section style={{ ...PANEL_CARD_STYLE, padding: "7px 9px", gap: 5 }}>
          <div style={PARCHMENT_SUBHEAD_STYLE}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/hud/res_cultivation.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
              {trChar(lang, "CULTIVATION", "TU LUYỆN", "修炼")}
            </span>
            <span style={{ fontSize: "var(--ttd-text-xs)", fontFamily: "var(--ttd-font-body)", fontWeight: 600, color: "var(--ttd-ink-muted)", textTransform: "none", letterSpacing: 0 }}>
              Lv.{data.level}
            </span>
          </div>

          <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
            <span style={iconSocketStyle(32)}>
              <img src={realmIconUrl(data.realm_index)} alt="" width={28} height={28} style={{ objectFit: "contain" }} />
            </span>
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: "var(--ttd-text-small)", fontWeight: 700, color: "var(--ttd-ink-dark)", lineHeight: 1.2 }}>
                {realmLabel} · {stageText} · {trChar(lang, "Layer", "Tầng", "层")} {Math.max(1, data.level)}
              </div>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                {data.sect_name ?? trChar(lang, "Loose Cultivator", "Tán tu", "散修")} ·{" "}
                {trChar(lang, "age", "tuổi", "岁")} {formatNum(data.age, 0)} / {formatNum(data.lifespan_max, 0)}
                {data.location_name !== null ? ` · ${data.location_name}` : ""}
              </div>
            </div>
          </div>

          <div
            style={{
              width: "100%",
              height: 9,
              borderRadius: 2,
              border: "1px solid var(--ttd-sepia-line)",
              backgroundColor: "var(--ttd-lacquer-deep)",
              overflow: "hidden",
            }}
            role="progressbar"
            aria-valuenow={Math.round(tuViPct)}
            aria-valuemin={0}
            aria-valuemax={100}
          >
            <div
              style={{
                width: `${tuViPct}%`,
                height: "100%",
                backgroundColor: "var(--ttd-cult-bar-fill)",
                transition: "width 0.2s ease",
              }}
            />
          </div>

          <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>
            <img src="/assets/icons/hud/res_cultivation.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
            <span>
              <strong>{trChar(lang, "Tu vi", "Tu vi", "修为")}</strong>{" "}
              {layerReq !== null
                ? `${formatNum(data.tu_vi, 1)} / ${formatNum(layerReq, 1)} (${Math.round(tuViPct)}%)`
                : formatNum(data.tu_vi, 1)}
            </span>
            {seasonRate !== null && (
              <span style={{ color: "var(--ttd-delta-pos)", fontWeight: 700 }}>
                · +{formatNum(seasonRate, 2)} {trChar(lang, "a season", "mỗi mùa", "每季")}
              </span>
            )}
            {seasonsLeft !== null && (
              <span style={{ color: "var(--ttd-ink-muted)" }}>
                · {seasonsLeft === 0
                  ? trChar(lang, "ready for breakthrough", "sẵn sàng đột phá", "可尝试突破")
                  : trChar(lang, `next level in ~${seasonsLeft} seasons`, `còn ~${seasonsLeft} mùa`, `约 ${seasonsLeft} 季后进阶`)}
              </span>
            )}
          </div>
        </section>

        {/* 2. TRAITS */}
        <section style={{ ...PANEL_CARD_STYLE, padding: "5px 8px", flexDirection: "row", flexWrap: "wrap", alignItems: "center", gap: 6 }}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", fontWeight: 700, letterSpacing: "0.04em", color: "var(--ttd-ink-dark)" }}>
            <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
            {trChar(lang, "TRAITS", "ĐẶC TÍNH", "特质")}
          </span>
          {data.traits.length === 0 ? (
            <span style={{ fontSize: "var(--ttd-text-xs)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
              · {trChar(lang, "none yet: deeds and fate give traits as your life goes on", "chưa có: hành trạng và cơ duyên sẽ ban đặc tính theo thời gian", "暂无：历经红尘机缘后渐得特质")}
            </span>
          ) : (
            <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
              {data.traits.map((tr) => (
                <span
                  key={`${tr.category}-${tr.id}`}
                  style={{
                    padding: "1px 6px",
                    borderRadius: 3,
                    border: "1px solid var(--ttd-sepia-line)",
                    backgroundColor: "var(--ttd-parchment-card)",
                    color: "var(--ttd-ink-dark)",
                    fontSize: "var(--ttd-text-xs)",
                    fontWeight: 600,
                  }}
                  title={tr.category}
                >
                  {tr.name}
                </span>
              ))}
            </div>
          )}
        </section>

        {/* 3. Side-by-side LINH CĂN + VITALS */}
        <div
          style={{
            display: "grid",
            gridTemplateColumns: "minmax(0, 1.06fr) minmax(0, 0.94fr)",
            gap: 6,
            alignItems: "stretch",
          }}
        >
          {/* Left: LINH CĂN */}
          <section style={{ ...PANEL_CARD_STYLE, padding: "6px 7px", gap: 5 }}>
            <div style={PARCHMENT_SUBHEAD_STYLE}>
              <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-compact)" }}>
                <img src={resolveElementIcon("kim", isDocumentColorblind())} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                {trChar(lang, "LINH CĂN", "LINH CĂN", "灵根")}
              </span>
              {hasLiveRoots && activeRoots.length > 0 && (
                <span style={{ fontSize: "var(--ttd-text-xs)", fontFamily: "var(--ttd-font-body)", fontWeight: 600, color: "var(--ttd-ink-muted)", textTransform: "none", letterSpacing: 0 }}>
                  {activeRoots.length} {trChar(lang, activeRoots.length === 1 ? "root" : "roots", "căn", "灵根")}
                </span>
              )}
            </div>
            <BrassDivider />
            <div style={{ display: "flex", flexDirection: "column", gap: 6, flex: 1, justifyContent: "center" }}>
              {ELEMENT_ROOT_SPECS.map((el) => {
                const livePurity = findStatTotal(data, `linh_can_${el.key}`);
                const matched = hasLiveRoots
                  ? (livePurity ?? 0) > 0
                  : activeElementText.includes(el.key) ||
                    activeElementText.includes(el.enHint) ||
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
                    style={{
                      display: "grid",
                      gridTemplateColumns: "16px 30px minmax(0, 1fr) 58px",
                      alignItems: "center",
                      gap: 4,
                      fontSize: "var(--ttd-text-xs)",
                    }}
                    title={
                      displayPurity !== null
                        ? `${elLabel}: ${displayPurity} (${rootGrade?.label ?? ""})`
                        : undefined
                    }
                  >
                    <img src={resolveElementIcon(el.key, isDocumentColorblind())} alt="" width={16} height={16} style={{ objectFit: "contain", opacity: matched ? 1 : 0.45 }} />
                    <span style={{ color: matched ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)", fontWeight: matched ? 700 : 500 }}>
                      {elLabel}
                    </span>
                    <div
                      style={{
                        height: 9,
                        borderRadius: 2,
                        border: "1px solid var(--ttd-sepia-line)",
                        backgroundColor: "var(--ttd-lacquer-bg)",
                        overflow: "hidden",
                      }}
                    >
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
                        fontSize: "var(--ttd-text-xs)",
                        color: matched ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)",
                        fontVariantNumeric: "tabular-nums",
                        whiteSpace: "nowrap",
                      }}
                    >
                      {displayPurity !== null ? (
                        <>
                          <strong>{displayPurity}</strong>{" "}
                          <span style={{ color: rootGrade?.colorVar ?? "var(--ttd-ink-muted)", fontWeight: 600 }}>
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
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
              {hasLiveRoots
                ? activeRoots.length > 0
                  ? trChar(
                      lang,
                      "Purity from innate root + Đạo Đồ roads.",
                      "Độ tinh thuần từ căn cơ & Đạo Đồ.",
                      "纯度源自先天灵根与道图。",
                    )
                  : trChar(lang, "No elemental spirit roots detected.", "Chưa phát hiện linh căn.", "未检测到灵根。")
                : trChar(lang, "Cong Phap resonance highlights active roots.", "Cộng hưởng Công pháp làm sáng linh căn.", "功法共鸣标示灵根。")}
            </div>
          </section>

          {/* Right: VITALS 2-column icon grid */}
          <section style={{ ...PANEL_CARD_STYLE, padding: "6px 7px", gap: 5 }}>
            <div style={PARCHMENT_SUBHEAD_STYLE}>
              <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-compact)" }}>
                <img src="/assets/icons/hud/res_lifespan.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                {trChar(lang, "VITALS", "SINH MỆNH", "生命体征")}
              </span>
            </div>
            <BrassDivider />
            <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 4, flex: 1 }}>
              {vitalCells.map((vc) => (
                <div key={vc.id} style={PARCHMENT_TILE_STYLE}>
                  <span style={iconSocketStyle(20)}>
                    <img
                      src={VITAL_ICON_URLS[vc.id] ?? "/assets/icons/hud/res_lifespan.png"}
                      alt=""
                      width={17}
                      height={17}
                      style={{ objectFit: "contain" }}
                    />
                  </span>
                  <div style={{ minWidth: 0, display: "flex", flexDirection: "column", gap: 1 }}>
                    <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-dark)", lineHeight: 1.15 }}>
                      {vc.label}
                    </span>
                    <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums", lineHeight: 1.15 }}>
                      {vc.value}
                    </span>
                    {vc.sub.length > 0 && (
                      <span style={{ fontSize: "var(--ttd-text-xs)", color: vc.subColor, lineHeight: 1.1 }}>
                        {vc.sub}
                      </span>
                    )}
                  </div>
                </div>
              ))}
            </div>
          </section>
        </div>
      </div>
    </div>
  );
}
