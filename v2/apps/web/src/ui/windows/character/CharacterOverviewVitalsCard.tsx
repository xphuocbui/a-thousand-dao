/**
 * `VITALS` 2×3 icon grid card with cleanse potency tooltip, recovery seasons hint,
 * and 1-click Quick Heal Pills row (`use_item`) for `CharacterOverviewMidCards`.
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`, zero raw checkmarks.
 */

import { useEffect, useState } from "react";
import type { CharacterView, InventoryView, ItemCardDto } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  dispatchWindowCommand,
  formatNum,
  formatUserCommandError,
  useWindowQuery,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { VITAL_ICON_URLS, findStatTotal, iconSocketStyle, trChar } from "./character_helpers.js";
import { computeBacklashPreviewPct } from "./character_logic.js";
import { CHAR_INSET_STYLE, CHAR_SUBHEAD_STYLE, CHAR_TILE_STYLE, type CharLayoutMode } from "./character_styles.js";
import { BrassDivider } from "./CharacterPortraitFrame.js";

function isQuickHealPill(item: ItemCardDto): boolean {
  if (item.qty <= 0 || item.reserved || item.consigned || item.lost || item.planted) return false;
  const hay = `${item.template_id ?? ""} ${item.name} ${item.stat_labels.join(" ")}`.toLowerCase();
  return (
    hay.includes("hoi_xuan") ||
    hay.includes("huyet_khi") ||
    hay.includes("lieu_nguyen") ||
    hay.includes("thanh_doc") ||
    hay.includes("tuyet_lien") ||
    hay.includes("tinh_tam") ||
    hay.includes("kien_tam") ||
    hay.includes("duong_hon") ||
    hay.includes("heal") ||
    hay.includes("cleanse") ||
    hay.includes("recover") ||
    hay.includes("detox")
  );
}

export interface CharacterOverviewVitalsCardProps {
  readonly data: CharacterView;
  readonly lang: UiLang;
  readonly layoutMode: CharLayoutMode;
  readonly locked?: boolean;
  readonly onRefetch?: () => void;
}

/** 2×3 Vitals card with cleanse potency floor tooltip, recovery seasons hint, and 1-click Quick Heal pills. */
export function CharacterOverviewVitalsCard({
  data,
  lang,
  layoutMode,
  locked = false,
  onRefetch,
}: CharacterOverviewVitalsCardProps) {
  const isCompact = layoutMode === "compact";
  const [healBusyId, setHealBusyId] = useState<string | null>(null);
  const [healStatus, setHealStatus] = useState<WindowCommandResult | null>(null);

  useEffect(() => {
    setHealBusyId(null);
    setHealStatus(null);
  }, [data.person_id]);

  const pillQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    `vitals_quick_heal:${data.person_id}`,
    { kind: "inventory", filter: null, category: "pill", offset: 0, limit: 80 },
    data.is_player,
  );

  const liveHpMax =
    (typeof data.hp_max === "number" && Number.isFinite(data.hp_max) && data.hp_max > 0 ? data.hp_max : null) ??
    findStatTotal(data, "khi_huyet_max") ??
    findStatTotal(data, "hp_max");
  const liveHpCur =
    (typeof data.hp_cur === "number" && Number.isFinite(data.hp_cur) ? data.hp_cur : null) ??
    findStatTotal(data, "hp_cur") ??
    findStatTotal(data, "khi_huyet_cur") ??
    (liveHpMax !== null && typeof data.hp_ratio === "number" && Number.isFinite(data.hp_ratio)
      ? Math.max(0, Math.round(liveHpMax * Math.max(0, Math.min(1, data.hp_ratio))))
      : null);
  const hpPctMod = findStatTotal(data, "khi_huyet_pct") ?? findStatTotal(data, "health_pct");
  const liveLinhLuc = findStatTotal(data, "linh_luc_max") ?? findStatTotal(data, "linh_luc");
  const linhLucPctMod = findStatTotal(data, "linh_luc_pct") ?? findStatTotal(data, "linh_luc_max_pct");
  const liveThanThuc = findStatTotal(data, "than_thuc_max") ?? findStatTotal(data, "than_thuc");
  const thanThucPctMod = findStatTotal(data, "than_thuc_pct");
  const vitalityPct =
    data.lifespan_max > 0
      ? Math.max(0, Math.min(100, Math.round(((data.lifespan_max - data.age) / data.lifespan_max) * 100)))
      : 100;

  const missingHp = liveHpMax !== null && liveHpCur !== null ? Math.max(0, liveHpMax - liveHpCur) : 0;
  const hpRecoverySeasons =
    missingHp > 0 && liveHpMax !== null && liveHpMax > 0
      ? Math.max(1, Math.ceil(missingHp / Math.max(1, liveHpMax * 0.25)))
      : 0;
  const danDocDecayPerSeason = Math.max(2, 4 + (findStatTotal(data, "linh_can_thuy") ?? 0) * 0.05);
  const danDocRecoverySeasons = data.dan_doc > 0 ? Math.ceil(data.dan_doc / danDocDecayPerSeason) : 0;
  const cleansePotencyFloor = Math.round((findStatTotal(data, "cleanse_potency_floor") ?? 0.35) * 100);

  const quickHealPills = (() => {
    const ext = data as CharacterView & {
      readonly quick_heal_pills?: readonly { readonly item_id: string; readonly name: string; readonly qty: number }[];
    };
    if (Array.isArray(ext.quick_heal_pills) && ext.quick_heal_pills.length > 0) {
      return ext.quick_heal_pills;
    }
    return (pillQuery.data?.items ?? [])
      .filter(isQuickHealPill)
      .slice(0, 6)
      .map((it) => ({ item_id: it.id, name: it.name, qty: Math.max(1, Math.round(it.qty)) }));
  })();

  const handleQuickHeal = async (itemId: string): Promise<void> => {
    if (locked || healBusyId !== null || !data.is_player) return;
    setHealBusyId(itemId);
    setHealStatus(null);
    const res = await dispatchWindowCommand({ kind: "use_item", item_id: itemId, target_id: null });
    setHealBusyId(null);
    setHealStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) {
      pillQuery.refetch();
      onRefetch?.();
    }
  };

  const fmtModSub = (pct: number | null): string =>
    pct !== null && Math.abs(pct) > 0.01 ? `${pct > 0 ? "+" : ""}${formatNum(pct, 1)}%` : "";

  const vitalCells = [
    {
      id: "health",
      statKey: "khi_huyet_max",
      gloss:
        hpRecoverySeasons > 0
          ? trChar(
              lang,
              `Maximum combat life pool · Natural recovery in ~${hpRecoverySeasons} ${hpRecoverySeasons === 1 ? "season" : "seasons"}.`,
              `Giới hạn khí huyết chiến đấu · Hồi phục tự nhiên sau khoảng ${hpRecoverySeasons} mùa.`,
              `斗法气血上限 · 自然恢复约需 ${hpRecoverySeasons} 季。`,
            )
          : trChar(lang, "Maximum combat life pool · Full vitality.", "Giới hạn khí huyết chiến đấu · Đang sung mãn.", "斗法气血上限 · 气血充盈。"),
      label: trChar(lang, "Health", "Khí huyết", "气血"),
      value:
        liveHpMax !== null && liveHpMax > 0
          ? liveHpCur !== null
            ? `${formatNum(liveHpCur, 0)} / ${formatNum(liveHpMax, 0)}`
            : formatNum(liveHpMax, 0)
          : "—",
      sub:
        hpRecoverySeasons > 0
          ? trChar(lang, `~${hpRecoverySeasons}s heal`, `~${hpRecoverySeasons} mùa hồi`, `约${hpRecoverySeasons}季复原`)
          : fmtModSub(hpPctMod),
      subColor: hpRecoverySeasons > 0 ? "var(--ttd-delta-warn)" : "var(--ttd-ink-muted)",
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
      gloss: trChar(
        lang,
        `Accumulated pill residue slowing cultivation · Cleanse potency floor ${cleansePotencyFloor}% · Decays ~${formatNum(danDocDecayPerSeason, 1)}/season${danDocRecoverySeasons > 0 ? ` (~${danDocRecoverySeasons} seasons to clear)` : ""}.`,
        `Đan độc tích tụ làm chậm tu luyện · Sàn giải độc ${cleansePotencyFloor}% · Tiêu giảm ~${formatNum(danDocDecayPerSeason, 1)}/mùa${danDocRecoverySeasons > 0 ? ` (~${danDocRecoverySeasons} mùa sạch)` : ""}.`,
        `丹毒积聚减缓修炼 · 涤毒保底效能 ${cleansePotencyFloor}% · 每季自然消散约 ${formatNum(danDocDecayPerSeason, 1)}${danDocRecoverySeasons > 0 ? `（约 ${danDocRecoverySeasons} 季清零）` : ""}。`,
      ),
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

  return (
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
              data-testid={`vital-tile-${vc.id}`}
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
                  <span style={{ fontSize: isCompact ? "var(--ttd-text-small)" : "var(--ttd-text-body)", fontWeight: 700, color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums", lineHeight: 1.1 }}>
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

      {data.is_player && quickHealPills.length > 0 && (
        <div
          data-testid="vitals-quick-heal-row"
          style={{
            display: "flex",
            flexWrap: "wrap",
            alignItems: "center",
            gap: 4,
            paddingTop: 4,
            borderTop: "1px solid var(--ttd-parchment-border)",
          }}
        >
          <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-muted)" }}>
            {trChar(lang, "Quick Heal:", "Dùng nhanh:", "快捷服丹：")}
          </span>
          {quickHealPills.map((qp) => (
            <button
              key={qp.item_id}
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={locked || healBusyId !== null}
              data-testid={`btn-quick-heal-${qp.item_id}`}
              onClick={() => void handleQuickHeal(qp.item_id)}
              style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)" }}
            >
              <img src="/assets/icons/symbols/sym_alchemy.png" alt="" width={12} height={12} style={{ objectFit: "contain" }} />
              <span>{healBusyId === qp.item_id ? "..." : `${qp.name} ×${qp.qty}`}</span>
            </button>
          ))}
        </div>
      )}

      {healStatus !== null && (
        <div style={healStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={healStatus.ok ? "status" : "alert"}>
          {healStatus.ok ? healStatus.message : formatUserCommandError(healStatus, lang)}
        </div>
      )}
    </section>
  );
}
