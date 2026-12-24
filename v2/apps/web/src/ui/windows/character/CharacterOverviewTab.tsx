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
  uiText,
  type UiLang,
} from "../../components/index.js";
import {
  ELEMENT_ROOT_SPECS,
  PARCHMENT_SUBHEAD_STYLE,
  PARCHMENT_TILE_STYLE,
  TALENT_SPECS,
  VITAL_ICON_URLS,
  findStatTotal,
  formatStageLabel,
  iconSocketStyle,
  qualityGrade,
  realmIconUrl,
} from "./character_helpers.js";
import {
  getCachedPortraitManifest,
  loadPortraitManifest,
  realmFrameOrnamentUrl,
  resolveCharacterPortraitUrl,
  type PortraitManifest,
} from "./portrait_resolver.js";

function CharacterPortraitFrame({ data }: { readonly data: CharacterView }) {
  const [manifest, setManifest] = useState<PortraitManifest | null>(() =>
    getCachedPortraitManifest(),
  );
  const [failedUrl, setFailedUrl] = useState<string | null>(null);

  useEffect(() => {
    if (manifest !== null) return undefined;
    let cancelled = false;
    void loadPortraitManifest().then((loaded) => {
      if (!cancelled && loaded !== null) setManifest(loaded);
    });
    return () => {
      cancelled = true;
    };
  }, [manifest]);

  const portraitUrl = resolveCharacterPortraitUrl(data, manifest);
  const showImg = portraitUrl !== null && portraitUrl !== failedUrl;
  const monogram = (data.name.trim()[0] ?? "道").toUpperCase();

  return (
    <div
      style={{
        position: "relative",
        width: "100%",
        aspectRatio: "4 / 5",
        maxHeight: 142,
        borderRadius: 3,
        overflow: "hidden",
        border: "2px solid var(--ttd-sepia-line)",
        backgroundColor: "var(--ttd-lacquer-deep)",
        boxShadow: "0 3px 8px var(--ttd-shadow)",
      }}
      data-testid="character-portrait"
    >
      {showImg ? (
        <img
          src={portraitUrl}
          alt={data.name}
          onError={() => setFailedUrl(portraitUrl)}
          style={{
            width: "100%",
            height: "100%",
            objectFit: "cover",
            objectPosition: "50% 18%",
            display: "block",
          }}
        />
      ) : (
        <div
          style={{
            width: "100%",
            height: "100%",
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            color: "var(--ttd-gold-text)",
            fontFamily: "var(--ttd-font-heading)",
            fontSize: 32,
            fontWeight: 700,
          }}
          aria-hidden="true"
        >
          {monogram}
        </div>
      )}
      <img
        src={realmFrameOrnamentUrl(data.realm_index)}
        alt=""
        aria-hidden="true"
        style={{
          position: "absolute",
          inset: 0,
          width: "100%",
          height: "100%",
          objectFit: "fill",
          pointerEvents: "none",
          opacity: 0.9,
        }}
      />
    </div>
  );
}

function BrassDivider() {
  return (
    <img
      src="/assets/ui/ornaments/divider_brass_filigree.png"
      alt=""
      aria-hidden="true"
      style={{ width: "100%", height: 6, objectFit: "contain", opacity: 0.72, display: "block" }}
    />
  );
}

export interface CharacterOverviewTabProps {
  readonly data: CharacterView;
  readonly lang: UiLang;
}

/** Exact v1 `02_character.png` two-column Overview layout rendered on warm cream parchment. */
export function CharacterOverviewTab({ data, lang }: CharacterOverviewTabProps) {
  const stageText = formatStageLabel(data.stage, lang);
  const cultSpeedBonus = findStatTotal(data, "cultivation_speed_pct") ?? 0;
  const baseRate = Math.max(1.0, 6.0 * (1 + cultSpeedBonus / 100));
  const layerReq = Math.max(39, Math.round(39 * Math.pow(1.45, Math.max(0, data.level - 1))));
  const tuViPct = Math.max(0, Math.min(100, (data.tu_vi / layerReq) * 100));
  const remaining = Math.max(0, layerReq - data.tu_vi);
  const seasonsLeft = remaining <= 0 ? 0 : Math.ceil(remaining / baseRate);

  const hpPct = findStatTotal(data, "khi_huyet_pct") ?? 0;
  const estMaxHp = Math.round(400 * (1 + hpPct / 100) * (1 + data.realm_index * 0.75));
  const linhLucPct = findStatTotal(data, "linh_luc_pct") ?? 0;
  const estLinhLuc = Math.round(56 * (1 + linhLucPct / 100) * (1 + data.realm_index * 0.6));
  const thanThucPct = findStatTotal(data, "than_thuc_pct") ?? 0;
  const estThanThuc = Math.round(68 * (1 + thanThucPct / 100) * (1 + data.realm_index * 0.5));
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

  const vitalCells = [
    {
      id: "health",
      label: uiText(lang, "Health", "Khí huyết"),
      value: `${formatNum(estMaxHp, 0)} / ${formatNum(estMaxHp, 0)}`,
      sub: "",
      subColor: "var(--ttd-ink-muted)",
    },
    {
      id: "linh_luc",
      label: uiText(lang, "Linh lực", "Linh lực"),
      value: formatNum(estLinhLuc, 0),
      sub: "",
      subColor: "var(--ttd-ink-muted)",
    },
    {
      id: "than_thuc",
      label: uiText(lang, "Thần thức", "Thần thức"),
      value: formatNum(estThanThuc, 0),
      sub: "",
      subColor: "var(--ttd-ink-muted)",
    },
    {
      id: "vitality",
      label: uiText(lang, "Vitality", "Sinh lực"),
      value: `${vitalityPct}%`,
      sub: "",
      subColor: "var(--ttd-ink-muted)",
    },
    {
      id: "dan_doc",
      label: uiText(lang, "Toxicity", "Đan độc"),
      value: formatNum(data.dan_doc, 0),
      sub: uiText(lang, `${Math.round(Math.min(100, data.dan_doc))}% penalty`, `${Math.round(Math.min(100, data.dan_doc))}% giảm đan`),
      subColor: data.dan_doc > 0 ? "var(--ttd-delta-neg)" : "var(--ttd-ink-muted)",
    },
    {
      id: "tam_ma",
      label: uiText(lang, "Heart demon", "Tâm ma"),
      value: formatNum(data.tam_ma, 0),
      sub: uiText(lang, `backlash ${Math.round(Math.min(100, data.tam_ma))}%`, `phản phệ ${Math.round(Math.min(100, data.tam_ma))}%`),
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
              fontSize: 12,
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
            <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: 11 }}>
              <img
                src="/assets/icons/ui/badge_star_dao.png"
                alt=""
                width={13}
                height={13}
                style={{ objectFit: "contain" }}
              />
              {uiText(lang, "THIÊN PHÚ", "THIÊN PHÚ")}
            </span>
          </div>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 3 }}>
            {TALENT_SPECS.map((spec) => {
              const rawVal = findStatTotal(data, spec.key);
              const displayVal = rawVal !== null && rawVal > 0 ? Math.round(rawVal) : null;
              const grade = displayVal !== null ? qualityGrade(displayVal) : null;
              return (
                <div
                  key={spec.key}
                  style={{ ...PARCHMENT_TILE_STYLE, flexDirection: "column", gap: 1, padding: "2px 3px" }}
                  title={
                    displayVal !== null
                      ? `${spec.viLabel}: ${displayVal} (${grade?.label ?? ""})`
                      : uiText(lang, `${spec.viLabel}: awaiting full sheet sync`, `${spec.viLabel}: chờ đồng bộ chỉ số`)
                  }
                >
                  <div style={{ display: "flex", alignItems: "center", gap: 3, minWidth: 0 }}>
                    <span style={iconSocketStyle(15)}>
                      <img src={spec.icon} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                    </span>
                    <span
                      style={{
                        fontSize: 10,
                        fontWeight: 700,
                        color: "var(--ttd-ink-dark)",
                        whiteSpace: "nowrap",
                      }}
                    >
                      {lang === "vi" ? spec.viLabel : spec.enLabel}
                    </span>
                  </div>
                  <div style={{ display: "flex", alignItems: "baseline", justifyContent: "space-between", width: "100%", paddingLeft: 1 }}>
                    <span style={{ fontSize: 10.5, fontWeight: 700, fontVariantNumeric: "tabular-nums", color: "var(--ttd-ink-dark)" }}>
                      {displayVal !== null ? displayVal : "—"}
                    </span>
                    {grade !== null && (
                      <span style={{ fontSize: 10, fontWeight: 700, color: grade.colorVar }}>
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
              {uiText(lang, "CULTIVATION", "TU LUYỆN")}
            </span>
            <span style={{ fontSize: 10, fontFamily: "var(--ttd-font-body)", fontWeight: 600, color: "var(--ttd-ink-muted)", textTransform: "none", letterSpacing: 0 }}>
              Lv.{data.level}
            </span>
          </div>

          <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
            <span style={iconSocketStyle(32)}>
              <img src={realmIconUrl(data.realm_index)} alt="" width={28} height={28} style={{ objectFit: "contain" }} />
            </span>
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: 13.5, fontWeight: 700, color: "var(--ttd-ink-dark)", lineHeight: 1.2 }}>
                {data.realm_name} · {stageText} · {uiText(lang, "Layer", "Tầng")} {Math.max(1, data.level)}
              </div>
              <div style={{ fontSize: 11, color: "var(--ttd-ink-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                {data.sect_name ?? uiText(lang, "loose cultivator (tán tu)", "tán tu")} ·{" "}
                {uiText(lang, "age", "tuổi")} {formatNum(data.age, 0)} / {formatNum(data.lifespan_max, 0)}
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

          <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 5, fontSize: 11, color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>
            <img src="/assets/icons/hud/res_cultivation.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
            <span>
              <strong>Tu vi</strong> {formatNum(data.tu_vi, 1)} / {formatNum(layerReq, 0)} ({Math.round(tuViPct)}%)
            </span>
            <span style={{ color: "var(--ttd-delta-pos)", fontWeight: 700 }}>
              · +{formatNum(baseRate, 2)} {uiText(lang, "a season here", "mỗi mùa")}
            </span>
            <span style={{ color: "var(--ttd-ink-muted)" }}>
              · {seasonsLeft === 0
                ? uiText(lang, "ready for breakthrough", "sẵn sàng đột phá")
                : uiText(lang, `next level in ~${seasonsLeft} seasons`, `còn ~${seasonsLeft} mùa`)}
            </span>
          </div>
        </section>

        {/* 2. TRAITS */}
        <section style={{ ...PANEL_CARD_STYLE, padding: "5px 8px", flexDirection: "row", flexWrap: "wrap", alignItems: "center", gap: 6 }}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: 11, fontWeight: 700, letterSpacing: "0.04em", color: "var(--ttd-ink-dark)" }}>
            <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
            {uiText(lang, "TRAITS", "ĐẶC TÍNH")}
          </span>
          {data.traits.length === 0 ? (
            <span style={{ fontSize: 10.5, fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
              · {uiText(lang, "none yet: deeds and fate give traits as your life goes on", "chưa có: hành trạng và cơ duyên sẽ ban đặc tính theo thời gian")}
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
                    fontSize: 10.5,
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
              <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: 11.5 }}>
                <img src={resolveElementIcon("kim", isDocumentColorblind())} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                {uiText(lang, "LINH CĂN", "LINH CĂN")}
              </span>
              {hasLiveRoots && activeRoots.length > 0 && (
                <span style={{ fontSize: 10, fontFamily: "var(--ttd-font-body)", fontWeight: 600, color: "var(--ttd-ink-muted)", textTransform: "none", letterSpacing: 0 }}>
                  {activeRoots.length} {uiText(lang, activeRoots.length === 1 ? "root" : "roots", "căn")}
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
                const rootGrade = displayPurity !== null ? qualityGrade(displayPurity) : null;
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
                      fontSize: 10.5,
                    }}
                    title={
                      displayPurity !== null
                        ? `${el.label}: ${displayPurity} (${rootGrade?.label ?? ""})`
                        : undefined
                    }
                  >
                    <img src={resolveElementIcon(el.key, isDocumentColorblind())} alt="" width={16} height={16} style={{ objectFit: "contain", opacity: matched ? 1 : 0.45 }} />
                    <span style={{ color: matched ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)", fontWeight: matched ? 700 : 500 }}>
                      {el.label}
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
                        fontSize: 10,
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
                        uiText(lang, "Att.", "Hợp")
                      ) : (
                        "—"
                      )}
                    </span>
                  </div>
                );
              })}
            </div>
            <div style={{ fontSize: 10, color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
              {hasLiveRoots
                ? activeRoots.length > 0
                  ? uiText(
                      lang,
                      `Purity from innate root + Đạo Đồ roads.`,
                      `Độ tinh thuần từ căn cơ & Đạo Đồ.`,
                    )
                  : uiText(lang, "No elemental spirit roots detected.", "Chưa phát hiện linh căn.")
                : uiText(lang, "Cong Phap resonance highlights active roots.", "Cộng hưởng Công pháp làm sáng linh căn.")}
            </div>
          </section>

          {/* Right: VITALS 2-column icon grid */}
          <section style={{ ...PANEL_CARD_STYLE, padding: "6px 7px", gap: 5 }}>
            <div style={PARCHMENT_SUBHEAD_STYLE}>
              <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: 11.5 }}>
                <img src="/assets/icons/hud/res_lifespan.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                {uiText(lang, "VITALS", "SINH MỆNH")}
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
                    <span style={{ fontSize: 10, fontWeight: 700, color: "var(--ttd-ink-dark)", lineHeight: 1.15 }}>
                      {vc.label}
                    </span>
                    <span style={{ fontSize: 10, fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums", lineHeight: 1.15 }}>
                      {vc.value}
                    </span>
                    {vc.sub.length > 0 && (
                      <span style={{ fontSize: 10, color: vc.subColor, lineHeight: 1.1 }}>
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
