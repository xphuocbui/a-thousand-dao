/**
 * `Fate & life` tab for the Character Window matching v1 `character_window.gd` (`V07 CHAR-P0-06`):
 * - 2-column grid:
 *   - Left: `FATE & RECORD` summary grounded strictly in live data (zero empty `—` rows or DTO leaks).
 *   - Right: `LIFESPAN` with semantic solid fill keyed to remaining % (jade > 40%, amber 15-40%,
 *     cinnabar <= 15%), aligned 3-tier danger pill, and real realm longevity caps (`120..2000y`)
 *     loaded from `cultivation_realms.json`.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties via `character_styles.ts`.
 */

import { useEffect, useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import { formatNum, type UiLang } from "../../components/index.js";
import {
  formatCharRealm,
  formatStageLabel,
  getCachedRealmLadderSpecs,
  getRealmLongevityCap,
  isCongPhapSlotFilled,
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

  const lifePct = data.lifespan_max > 0 ? Math.max(0, Math.min(100, (data.age / data.lifespan_max) * 100)) : 0;
  const remYears = Math.max(0, Math.round(data.lifespan_max - data.age));
  const remPct = Math.max(0, Math.round(100 - lifePct));
  const nextRealmIdx = Math.min(4, Math.max(0, data.realm_index + 1));
  const currentCap = getRealmLongevityCap(realmSpecs, data.realm_index);
  const nextCap = getRealmLongevityCap(realmSpecs, nextRealmIdx);
  const capGain = Math.max(0, nextCap - currentCap);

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
  const barFill =
    remPct <= 15
      ? "var(--ttd-el-hoa-gauge)"
      : remPct <= 40
        ? "var(--ttd-brass-bright)"
        : "var(--ttd-el-moc-gauge)";

  const recordRows = [
    {
      id: "realm",
      label: trChar(lang, "Realm & Stage", "Cảnh giới", "境界"),
      value: `${formatCharRealm(data.realm_index, lang)} · ${formatStageLabel(data.stage, lang)}`,
    },
    {
      id: "status",
      label: trChar(lang, "Status", "Trạng thái", "状态"),
      value: data.alive ? trChar(lang, "Living", "Còn sống", "在世") : trChar(lang, "Deceased", "Đã mất", "已故"),
    },
    {
      id: "affiliation",
      label: trChar(lang, "Affiliation", "Môn phái", "所属宗门"),
      value: data.sect_name ?? trChar(lang, "Loose Cultivator", "Tán tu", "散修"),
    },
    {
      id: "manuals",
      label: trChar(lang, "Cultivated Manuals", "Công pháp đang tu", "主修功法"),
      value: `${data.cong_phap.filter(isCongPhapSlotFilled).length} / ${data.cong_phap.length}`,
    },
    {
      id: "traits",
      label: trChar(lang, "Traits", "Đặc tính", "特质"),
      value: `${data.traits.length}`,
    },
    {
      id: "ties",
      label: trChar(lang, "Recorded Ties", "Nhân duyên", "人际羁绊"),
      value: `${data.ties.length}`,
    },
  ] as const;

  return (
    <div style={CHAR_GROUND_STYLE} data-testid="character-fate-tab">
      <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) minmax(0, 1fr)", gap: 8, alignItems: "start" }}>
        {/* LEFT COLUMN: FATE & RECORD */}
        <section style={CHAR_INSET_STYLE}>
          <div style={CHAR_SUBHEAD_STYLE}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={15} height={15} decoding="sync" style={{ objectFit: "contain" }} />
              {trChar(lang, "FATE & RECORD", "MỆNH SỐ & HỒ SƠ", "命数与档案")}
            </span>
          </div>
          <BrassDivider />
          <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
            {recordRows.map((row) => (
              <div
                key={row.id}
                style={{
                  ...CHAR_TILE_STYLE,
                  alignItems: "center",
                  justifyContent: "space-between",
                  padding: "5px 8px",
                  fontSize: "var(--ttd-text-small)",
                }}
              >
                <span style={{ fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
                  {row.label}
                </span>
                <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>
                  {row.value}
                </span>
              </div>
            ))}
          </div>
          <div style={{ fontSize: "var(--ttd-text-xs)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trChar(
              lang,
              "Deeper omens, birth blessings, and heavenly tribulation marks will be inscribed here as deeds unfold.",
              "Điềm mệnh, chúc phúc khởi sinh và ấn ký thiên kiếp sẽ được khắc ghi khi hành trạng mở ra.",
              "降生机缘、天命祝福与天劫道痕将随修行逐步载入。",
            )}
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

          <div style={charGaugeTroughStyle(14)} role="progressbar" aria-valuenow={Math.round(lifePct)} aria-valuemin={0} aria-valuemax={100}>
            <div
              data-testid="fate-lifespan-fill"
              style={{
                width: `${lifePct}%`,
                height: "100%",
                backgroundColor: barFill,
                transition: "width 0.2s ease",
              }}
            />
          </div>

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
