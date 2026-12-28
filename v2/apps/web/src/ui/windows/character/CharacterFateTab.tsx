/**
 * `Fate & life` tab for the Character Window matching v1 `character_window.gd:8241-8600`:
 * - Left column `FATE`: Origin, Background, Birth Mode (`Thiên Định` vs `Tự Định`),
 *   Destiny Perk cards (dark-rosewood plaque + `40×40` medallion + effect lines),
 *   Protagonist Edge (`gate_bonus_pp`, `co_duyen_left`), Tribulation tempered buffs, and Renown.
 *   (Zero static italic placeholder notes.)
 * - Right column `LIFESPAN`: Jade → Gold → Cinnabar meridian gradient bar via CSS tokens,
 *   lifespan `BreakdownTable`, aligned 3-tier danger pill, and real realm longevity caps (`120..2000y`).
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl` literals, zero `as any`, zero raw `checkmarks`.
 */

import { useEffect, useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import { formatNum, getWindowL10n, humanizeSlug, type UiLang } from "../../components/index.js";
import { BreakdownTable } from "../../tooltip/BreakdownTable.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  findStatTotal,
  formatCharRealm,
  getCachedRealmLadderSpecs,
  getRealmLongevityCap,
  loadRealmLadderSpecs,
  realmIconUrl,
  trChar,
  type RealmLadderSpec,
} from "./character_helpers.js";
import {
  CHAR_GROUND_STYLE,
  CHAR_INSET_STYLE,
  CHAR_SUBHEAD_STYLE,
  CHAR_TILE_STYLE,
  charGaugeTroughStyle,
  charRealmCrestSocketStyle,
} from "./character_styles.js";
import { BrassDivider } from "./CharacterPortraitFrame.js";
import { resolveTraitIconUrl } from "./character_trait_catalog.js";

export interface FatePerkDto {
  readonly id: string;
  readonly name: string;
  readonly text?: string;
  readonly lines?: readonly string[];
  readonly icon?: string;
}

export interface TribulationBuffDto {
  readonly step_id?: string;
  readonly label: string;
  readonly mods?: readonly string[];
}

export interface CharacterFateExtension {
  readonly fate?: {
    readonly origin?: string | null;
    readonly background?: string | null;
    readonly birth_mode?: string | null;
    readonly perks?: readonly FatePerkDto[];
    readonly edge_on?: boolean;
    readonly gate_bonus_pp?: number;
    readonly co_duyen_left?: number;
    readonly co_duyen_limit?: number;
    readonly renown?: string | number | null;
  };
  readonly tribulation_buffs?: readonly TribulationBuffDto[];
}

const ORIGIN_TRAIT_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  clan_heir: ["Cultivation Clan Heir", "Hậu Duệ Thế Gia", "修真世家子弟"],
  sect_raised: ["Sect-Raised Disciple", "Đệ Tử Môn Phái", "宗门抚养弟子"],
  village_born: ["Mountain Village Born", "Xuất Thân Sơn Thôn", "山村出身"],
  street_orphan: ["Street Orphan", "Cô Nhi Lưu Lạc", "街头孤儿"],
  mortal_noble: ["Mortal Noble House", "Vương Tộc Phàm Trần", "凡俗贵族"],
  scholar_family: ["Scholarly Lineage", "Thư Hương Thế Gia", "书香门第"],
  merchant_child: ["Merchant Caravan Scion", "Thương Gia Đệ Tử", "商贾子弟"],
  temple_raised: ["Temple Foundling", "Cổ Tự Nuôi Dưỡng", "古寺抚养"],
  wild_raised: ["Wilderness Survivor", "Trưởng Thành Hoang Dã", "荒野孤修"],
  war_orphan: ["War Orphan", "Cô Nhi Chiến Loạn", "战乱遗孤"],
  servant_born: ["Manor Servant", "Gia Bộc Xuất Thân", "仆役出身"],
  hermit_taught: ["Hermit's Apprentice", "Ẩn Sĩ Thụ Nghiệp", "隐士门徒"],
};

function perkEmblemIcon(perk: FatePerkDto): string {
  if (perk.icon && perk.icon.startsWith("/assets/")) return perk.icon;
  const hay = `${perk.id} ${perk.name} ${perk.text ?? ""} ${(perk.lines ?? []).join(" ")}`.toLowerCase();
  if (hay.includes("breakthrough") || hay.includes("dao_cot")) return "/assets/icons/symbols/sym_breakthrough.png";
  if (hay.includes("dao_tam") || hay.includes("dao heart")) return "/assets/icons/ui/tp_dao_tam.png";
  if (hay.includes("ngo_tinh") || hay.includes("comprehension")) return "/assets/icons/ui/tp_ngo_tinh.png";
  if (hay.includes("khi_van") || hay.includes("fortune") || hay.includes("co_duyen")) return "/assets/icons/ui/tp_khi_van.png";
  if (hay.includes("alchemy") || hay.includes("dan_tam") || hay.includes("pill")) return "/assets/icons/symbols/sym_alchemy.png";
  if (hay.includes("herb") || hay.includes("linh_dien")) return "/assets/icons/symbols/sym_herb.png";
  if (hay.includes("lifespan") || hay.includes("tho_nguyen")) return "/assets/icons/hud/res_lifespan.png";
  return resolveTraitIconUrl(perk.id);
}

export function CharacterFateTab({
  data,
  lang,
}: {
  readonly data: CharacterView;
  readonly lang: UiLang;
}) {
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

  const ext = data as CharacterView & CharacterFateExtension;
  const fate = ext.fate;

  // Origin & Background resolution (preferring live top-level CharacterView fields from Rust)
  const originTrait = data.traits.find((tr) => ORIGIN_TRAIT_LABELS[tr.id.toLowerCase()] !== undefined);
  const originLabel = (() => {
    if (data.origin_label && data.origin_label.trim().length > 0) return data.origin_label.trim();
    if (fate?.origin && fate.origin.trim().length > 0) return fate.origin.trim();
    if (originTrait !== undefined) {
      const tuple = ORIGIN_TRAIT_LABELS[originTrait.id.toLowerCase()];
      if (tuple !== undefined) return trChar(lang, tuple[0], tuple[1], tuple[2]);
    }
    return data.sect_name !== null
      ? trChar(lang, `Sect Disciple (${data.sect_name})`, `Đệ Tử Tông Môn (${data.sect_name})`, `宗门弟子（${data.sect_name}）`)
      : trChar(lang, "Rogue Cultivator (Tán Tu)", "Tán Tu", "散修出身");
  })();

  const backgroundLabel = (() => {
    if (data.background_label && data.background_label.trim().length > 0) return data.background_label.trim();
    if (fate?.background && fate.background.trim().length > 0) return fate.background.trim();
    const calling = data.traits.find((tr) => tr.category.toLowerCase() === "calling" || tr.category.toLowerCase() === "background");
    return calling?.name ?? null;
  })();

  const rawBirthMode = (data.birth_mode ?? fate?.birth_mode ?? "").trim().toLowerCase();
  const isFatedBirth = rawBirthMode !== "tu_dinh" && rawBirthMode !== "self_made" && rawBirthMode !== "custom";
  const birthModeText =
    rawBirthMode.length === 0
      ? trChar(lang, "Unknown", "Chưa rõ", "未知")
      : isFatedBirth
        ? trChar(lang, "Thiên Định (Fated · Achievements On)", "Thiên Định (Mở Thành Tựu)", "天定（成就开启）")
        : trChar(lang, "Tự Định (Self-Made · Casual)", "Tự Định (Tự Do)", "自定（自由模式）");

  // Destiny Perks (Thiên Mệnh)
  const destinyPerks: readonly FatePerkDto[] = (() => {
    if (fate?.perks && fate.perks.length > 0) return fate.perks;
    return data.traits
      .filter((tr) => {
        const c = tr.category.toLowerCase();
        return c === "destiny" || c === "fate" || c === "perk" || c === "thien_menh";
      })
      .map((tr) => ({
        id: tr.id,
        name: tr.name,
        lines: [trChar(lang, "Innate Destiny Blessing (Thiên Mệnh)", "Phước lành Thiên Mệnh khởi sinh", "先天命数祝福（天命）")],
      }));
  })();

  // Protagonist Edge (protagonist at realms < 4)
  const gateBonusPp = fate?.gate_bonus_pp ?? findStatTotal(data, "protagonist_gate_bonus_pp") ?? 0;
  const coDuyenLimit = fate?.co_duyen_limit ?? Math.round(findStatTotal(data, "co_duyen_limit") ?? 0);
  const coDuyenLeft = fate?.co_duyen_left ?? Math.round(findStatTotal(data, "co_duyen_left") ?? 0);
  const showProtagonistEdge =
    data.is_player &&
    data.realm_index < 4 &&
    (fate?.edge_on === true || gateBonusPp > 0 || coDuyenLimit > 0);

  // Tribulation Tempered Buffs
  const tribulationBuffs: readonly TribulationBuffDto[] = (() => {
    if (ext.tribulation_buffs && ext.tribulation_buffs.length > 0) return ext.tribulation_buffs;
    const out: TribulationBuffDto[] = [];
    for (const tr of data.traits) {
      const id = tr.id.toLowerCase();
      if (id.includes("tribulation") || id.includes("thunder_struck") || id.includes("heart_demon_victor")) {
        out.push({ label: tr.name, mods: [humanizeSlug(tr.category)] });
      }
    }
    return out;
  })();

  // Renown (prefer top-level Rust CharacterView.renown)
  const rawRenown =
    (typeof data.renown === "number" && Number.isFinite(data.renown) ? data.renown : null) ??
    fate?.renown ??
    findStatTotal(data, "renown") ??
    findStatTotal(data, "danh_vong");
  const renownText =
    rawRenown !== null && rawRenown !== undefined && String(rawRenown).trim().length > 0
      ? typeof rawRenown === "number"
        ? formatNum(rawRenown, 0)
        : String(rawRenown)
      : "—";

  // Lifespan & meridian gradient
  const lifePct = data.lifespan_max > 0 ? Math.max(0, Math.min(100, (data.age / data.lifespan_max) * 100)) : 0;
  const remYears = Math.max(0, Math.round(data.lifespan_max - data.age));
  const remPct = Math.max(0, Math.round(100 - lifePct));
  const nextRealmIdx = Math.min(4, Math.max(0, data.realm_index + 1));
  const currentCap = getRealmLongevityCap(realmSpecs, data.realm_index);
  const nextCap = getRealmLongevityCap(realmSpecs, nextRealmIdx);
  const capGain = Math.max(0, nextCap - currentCap);
  const lifespanStatRow = data.stats.find((s) => s.key === "lifespan_max" || s.key === "lifespan");

  const tierBg =
    remPct <= 15
      ? "var(--ttd-danger-high-bg)"
      : remPct <= 40
        ? "var(--ttd-danger-mid-bg)"
        : "var(--ttd-danger-low-bg)";
  const tierFg =
    remPct <= 15
      ? "var(--ttd-danger-high-fg)"
      : remPct <= 40
        ? "var(--ttd-danger-mid-fg)"
        : "var(--ttd-danger-low-fg)";

  return (
    <div style={CHAR_GROUND_STYLE} data-testid="character-fate-tab">
      <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) minmax(0, 1fr)", gap: 8, alignItems: "start" }}>
        {/* LEFT COLUMN: FATE (Origin, Background, Birth Mode, Destiny Perks, Protagonist Edge, Tribulation Buffs, Renown) */}
        <section style={CHAR_INSET_STYLE} data-testid="character-fate-section">
          <div style={CHAR_SUBHEAD_STYLE}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/symbols/sym_karma.png" alt="" width={15} height={15} decoding="sync" style={{ objectFit: "contain" }} />
              {trChar(lang, "FATE & DESTINY", "MỆNH SỐ & THIÊN MỆNH", "命数与天命")}
            </span>
          </div>
          <BrassDivider />

          <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
            <div style={{ ...CHAR_TILE_STYLE, alignItems: "center", justifyContent: "space-between", padding: "5px 8px", fontSize: "var(--ttd-text-small)" }} data-testid="fate-origin-row">
              <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 700 }}>
                <img src="/assets/icons/ui/win_places.png" alt="" width={14} height={14} />
                {trChar(lang, "Origin", "Xuất thân", "出身")}
              </span>
              <span style={{ fontSize: "var(--ttd-text-compact)" }}>{originLabel}</span>
            </div>

            {backgroundLabel !== null && (
              <div style={{ ...CHAR_TILE_STYLE, alignItems: "center", justifyContent: "space-between", padding: "5px 8px", fontSize: "var(--ttd-text-small)" }} data-testid="fate-background-row">
                <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 700 }}>
                  <img src="/assets/icons/symbols/sym_chronicle.png" alt="" width={14} height={14} />
                  {trChar(lang, "Background", "Lai lịch", "背景")}
                </span>
                <span style={{ fontSize: "var(--ttd-text-compact)" }}>{backgroundLabel}</span>
              </div>
            )}

            <div style={{ ...CHAR_TILE_STYLE, alignItems: "center", justifyContent: "space-between", padding: "5px 8px", fontSize: "var(--ttd-text-small)" }} data-testid="fate-birth-mode-row">
              <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 700 }}>
                <img src="/assets/icons/symbols/sym_karma.png" alt="" width={14} height={14} />
                {trChar(lang, "Birth Mode", "Khởi sinh", "降生模式")}
              </span>
              <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 600, color: isFatedBirth ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-muted)" }}>
                {birthModeText}
              </span>
            </div>

            {/* Destiny Perk cards (Thiên Mệnh) */}
            {destinyPerks.length === 0 ? (
              <div style={{ ...CHAR_TILE_STYLE, alignItems: "center", justifyContent: "space-between", padding: "5px 8px", fontSize: "var(--ttd-text-small)" }} data-testid="fate-perk-none">
                <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 700 }}>
                  <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={14} height={14} />
                  {trChar(lang, "Thiên Mệnh (Destiny)", "Thiên Mệnh", "天命")}
                </span>
                <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
                  {trChar(lang, "None", "Không", "无")}
                </span>
              </div>
            ) : (
              destinyPerks.map((perk) => (
                <div
                  key={perk.id}
                  tabIndex={0}
                  data-testid={`fate-perk-card-${perk.id}`}
                  {...createTooltipTriggerProps({
                    entityKey: `fate_perk:${perk.id}`,
                    inlineFallback: buildInlineTooltip(
                      `fate_perk:${perk.id}`,
                      perk.name,
                      perk.text ?? (perk.lines ?? []).join(" · "),
                      trChar(lang, "Destiny Perk (Thiên Mệnh)", "Đặc Quyền Thiên Mệnh", "天命词条"),
                    ),
                  })}
                  style={{
                    borderRadius: 4,
                    border: "2px solid var(--ttd-brass-bright)",
                    backgroundColor: "var(--ttd-parchment-light)",
                    overflow: "hidden",
                    boxShadow: "0 2px 4px var(--ttd-shadow)",
                  }}
                >
                  <div
                    style={{
                      display: "flex",
                      alignItems: "center",
                      justifyContent: "space-between",
                      gap: 6,
                      padding: "5px 9px",
                      backgroundColor: "var(--ttd-lacquer-header)",
                      borderBottom: "2px solid var(--ttd-brass-bright)",
                      color: "var(--ttd-gold-tab)",
                    }}
                  >
                    <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 700, fontSize: "var(--ttd-text-small)" }}>
                      <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={14} height={14} />
                      {perk.name}
                    </span>
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-brass-bright)", fontWeight: 600 }}>
                      {trChar(lang, "Thiên Mệnh", "Thiên Mệnh", "天命")}
                    </span>
                  </div>
                  <div style={{ display: "flex", alignItems: "center", gap: 9, padding: "7px 9px" }}>
                    <span
                      style={{
                        width: 44,
                        height: 44,
                        flexShrink: 0,
                        borderRadius: 4,
                        border: "2px solid var(--ttd-brass-bright)",
                        backgroundColor: "var(--ttd-lacquer-deep)",
                        display: "inline-flex",
                        alignItems: "center",
                        justifyContent: "center",
                        overflow: "hidden",
                      }}
                    >
                      <img src={perkEmblemIcon(perk)} alt="" width={36} height={36} style={{ objectFit: "cover", borderRadius: 2 }} />
                    </span>
                    <div style={{ display: "flex", flexDirection: "column", gap: 2, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
                      {(perk.lines && perk.lines.length > 0 ? perk.lines : [perk.text ?? trChar(lang, "Destiny Perk", "Thiên Mệnh", "天命")]).map((line, i) => (
                        <span key={i}>{line}</span>
                      ))}
                    </div>
                  </div>
                </div>
              ))
            )}

            {/* Protagonist Edge */}
            {showProtagonistEdge && (
              <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 3, padding: "6px 8px" }} data-testid="fate-protagonist-edge">
                <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
                  <img src="/assets/icons/symbols/sym_breakthrough.png" alt="" width={13} height={13} />
                  {trChar(lang, "Protagonist Edge (Thiên Mệnh Nhân Vật Chính)", "Ưu Thế Thiên Mệnh", "主角气运加成")}
                </span>
                {gateBonusPp > 0 && (
                  <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-delta-pos)", fontWeight: 700 }}>
                    +{formatNum(gateBonusPp, 1)} pp {trChar(lang, "next pill breakthrough", "cho lần đột phá đan kế", "下次丹药突破成功率")}
                  </div>
                )}
                {coDuyenLimit > 0 && (
                  <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
                    {trChar(lang, "Cơ Duyên left this realm:", "Cơ Duyên còn lại cảnh này:", "本境界剩余机缘：")}{" "}
                    <strong>{coDuyenLeft} / {coDuyenLimit}</strong>
                  </div>
                )}
              </div>
            )}

            {/* Tribulation Tempered Buffs */}
            {tribulationBuffs.length > 0 && (
              <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 3, padding: "6px 8px" }} data-testid="fate-tribulation-buffs">
                <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
                  <img src="/assets/icons/symbols/sym_tribulation.png" alt="" width={13} height={13} />
                  {trChar(lang, "Tribulation Tempered (Thiên Kiếp Tôi Luyện)", "Thiên Kiếp Tôi Luyện", "天劫淬炼")}
                </span>
                {tribulationBuffs.map((tb, idx) => (
                  <div key={tb.step_id ?? idx} style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
                    <strong>{tb.label}</strong>
                    {tb.mods && tb.mods.length > 0 ? ` · ${tb.mods.join(", ")}` : ""}
                  </div>
                ))}
              </div>
            )}

            {/* Renown */}
            <div style={{ ...CHAR_TILE_STYLE, alignItems: "center", justifyContent: "space-between", padding: "5px 8px", fontSize: "var(--ttd-text-small)" }} data-testid="fate-renown-row">
              <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 700 }}>
                <img src="/assets/icons/symbols/sym_reputation.png" alt="" width={14} height={14} />
                {trChar(lang, "Renown (Danh Vọng)", "Danh Vọng", "声望")}
              </span>
              <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
                {renownText}
              </span>
            </div>
          </div>
        </section>

        {/* RIGHT COLUMN: LIFESPAN & LONGEVITY LADDER */}
        <section style={CHAR_INSET_STYLE}>
          <div style={CHAR_SUBHEAD_STYLE}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/hud/res_lifespan.png" alt="" width={15} height={15} decoding="sync" style={{ objectFit: "contain" }} />
              {trChar(lang, "LIFESPAN", "THỌ NGUYÊN", "寿元")}
            </span>
            <span
              data-testid="fate-lifespan-pill"
              style={{
                padding: "1px 7px",
                borderRadius: 2,
                border: "1px solid var(--ttd-sepia-line)",
                backgroundColor: tierBg,
                color: tierFg,
                fontFamily: "var(--ttd-font-body)",
                fontSize: "var(--ttd-text-xs)",
                fontWeight: 700,
                textTransform: "none",
                letterSpacing: 0,
              }}
            >
              {remPct}% {trChar(lang, "left", "còn", "余")}
            </span>
          </div>
          <BrassDivider />

          <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
            <span style={charRealmCrestSocketStyle(46)}>
              <img src={realmIconUrl(data.realm_index)} alt="" width={34} height={34} decoding="sync" style={{ objectFit: "contain" }} />
            </span>
            <div style={{ minWidth: 0 }}>
              <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", fontWeight: 700, color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>
                {formatNum(data.age, 0)} / {formatNum(data.lifespan_max, 0)} {trChar(lang, "years", "năm", "年")}
              </div>
              <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
                {remYears} {trChar(lang, "years remaining", "năm còn lại", "年剩余")}
              </div>
            </div>
          </div>

          {/* v1 Meridian Gradient (jade -> gold -> cinnabar via CSS tokens) */}
          <div style={charGaugeTroughStyle(14)} role="progressbar" aria-valuenow={Math.round(lifePct)} aria-valuemin={0} aria-valuemax={100}>
            <div
              data-testid="fate-lifespan-fill"
              style={{
                width: `${lifePct}%`,
                height: "100%",
                backgroundImage:
                  "linear-gradient(90deg, var(--ttd-el-moc-gauge) 0%, var(--ttd-brass-bright) 62%, var(--ttd-el-hoa-gauge) 100%)",
                transition: "width 0.2s ease",
              }}
            />
          </div>

          {lifespanStatRow !== undefined && lifespanStatRow.breakdown.steps.length > 0 && (
            <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 4, padding: "6px 8px" }}>
              <BreakdownTable breakdown={lifespanStatRow.breakdown} l10n={getWindowL10n()} />
            </div>
          )}

          <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 4, padding: "7px 9px" }}>
            <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-gilt)", textTransform: "uppercase", letterSpacing: "0.04em" }}>
              {trChar(lang, "Next Realm Longevity Milestone", "Mốc thọ nguyên cảnh giới kế", "下一境界寿元里程碑")}
            </span>
            <div style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-small)", fontWeight: 600 }}>
              <img src={realmIconUrl(nextRealmIdx)} alt="" width={20} height={20} decoding="sync" style={{ objectFit: "contain" }} />
              <span>
                {data.realm_index >= 4
                  ? trChar(lang, `Peak mortal realm reached (${currentCap}y base cap)`, `Đã đạt đỉnh phàm cảnh (${currentCap} năm)`, `已达凡境巅峰（基础寿元 ${currentCap} 年）`)
                  : `${formatCharRealm(nextRealmIdx, lang)} · ${currentCap}y → ${nextCap}y (+${capGain}y)`}
              </span>
            </div>
          </div>

          <div style={{ display: "grid", gridTemplateColumns: "repeat(5, minmax(0, 1fr))", gap: 4, marginTop: 2 }}>
            {[0, 1, 2, 3, 4].map((idx) => {
              const current = idx === data.realm_index;
              const passed = idx < data.realm_index;
              const capYears = getRealmLongevityCap(realmSpecs, idx);
              return (
                <div
                  key={idx}
                  style={{
                    display: "flex",
                    flexDirection: "column",
                    alignItems: "center",
                    gap: 3,
                    padding: "5px 2px",
                    borderRadius: 2,
                    border: current ? "1.5px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                    backgroundColor: current ? "var(--ttd-lacquer-bg)" : passed ? "var(--ttd-delta-pos-bg)" : "var(--ttd-parchment-base)",
                    color: current ? "var(--ttd-gold-tab)" : "var(--ttd-ink-dark)",
                    fontSize: "var(--ttd-text-xs)",
                    textAlign: "center",
                  }}
                >
                  <img src={realmIconUrl(idx)} alt="" width={22} height={22} decoding="sync" style={{ objectFit: "contain", opacity: passed || current ? 1 : 0.45 }} />
                  <span style={{ fontWeight: current ? 700 : 500, lineHeight: 1.1 }}>{formatCharRealm(idx, lang)}</span>
                  <span style={{ fontSize: "var(--ttd-text-xs)", opacity: 0.85, fontVariantNumeric: "tabular-nums" }}>{capYears}y</span>
                </div>
              );
            })}
          </div>
        </section>
      </div>
    </div>
  );
}
