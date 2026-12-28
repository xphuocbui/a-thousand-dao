/**
 * 404 px Rosewood+Parchment Rich Fighter Dossier Hover Card
 * (`src/ui/fight/fighter_card_view.gd:1-799`, `fight_screen.gd:11764-11901`).
 *
 * Displays portrait socket, realm crest, primary Dao Way badge, sect affiliation,
 * power pill, Linh Căn purity chips, HP/Qi/Ward/Body Shield/Soul Integrity/Death Refusal
 * vitals, Live Combat State pills, Block/Evade/Crit/Divine Sense/ATK/Speed strip,
 * Resistances & Soul Res, Techniques list, and Formation label.
 */

import type { FighterLookDto } from "@ttd/bridge-types";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import {
  elementIconUrl,
  prettySlug,
  realmIconUrl,
  realmLabel,
  type FighterTraySummary,
} from "./fight_dashboard_data.js";
import type { SideTelegraphState } from "./fight_hud_telegraphs.js";
import { trFight } from "./fight_l10n.js";

/** Forward-compatible extended fields on `FighterLookDto` for upcoming Rust sync. */
export type ExtendedFighterLookDto = FighterLookDto & {
  readonly sect_name?: string | null;
  readonly primary_way_name?: string | null;
  readonly combat_power?: number | null;
  readonly block_val?: number | null;
  readonly evade_rate?: number | null;
  readonly crit_rate?: number | null;
  readonly divine_sense?: number | null;
  readonly atk_rating?: number | null;
  readonly speed_rating?: number | null;
  readonly soul_res?: number | null;
  readonly resistances?: Readonly<Record<string, number>> | null;
  readonly techniques?: readonly string[] | null;
};

export interface FighterCardViewProps {
  readonly side: "A" | "B";
  readonly look: ExtendedFighterLookDto | null;
  readonly name: string;
  readonly realmIndex: number;
  readonly element: string;
  readonly portraitUrl: string | null;
  readonly tray: FighterTraySummary;
  readonly qiReserveShare: number;
  readonly formationLabel: string;
  readonly observedArts: readonly string[];
  readonly telegraphs?: SideTelegraphState | undefined;
  readonly lang: SupportedUiLocale;
}

/** 404px Rosewood+Parchment live fighter dossier popup shown on fighter header/portrait hover. */
export function FighterCardView({
  side,
  look,
  name,
  realmIndex,
  element,
  portraitUrl,
  tray,
  qiReserveShare,
  formationLabel,
  observedArts,
  telegraphs,
  lang,
}: FighterCardViewProps) {
  const rLabel = realmLabel(realmIndex, lang);
  const roots =
    look?.root_elements && look.root_elements.length > 0 ? look.root_elements : [element];
  const sectName =
    look?.sect_name?.trim() || trFight(lang, "Rogue Cultivator (Tán Tu)", "Tán Tu", "散修");
  const primaryWay = look?.primary_way_name?.trim() || null;
  const powerVal = look?.combat_power ?? null;
  const techniques =
    look?.techniques && look.techniques.length > 0 ? look.techniques : observedArts;
  const resistances = look?.resistances ? Object.entries(look.resistances) : [];
  const soulPct = telegraphs?.soul.visible ? Math.round(telegraphs.soul.ratio * 100) : null;
  const deathRefState = telegraphs?.deathRefusal ?? "none";

  return (
    <aside
      data-testid={`fighter-dossier-card-${side.toLowerCase()}`}
      style={{
        position: "absolute",
        top: "calc(100% + 6px)",
        left: side === "A" ? 0 : undefined,
        right: side === "B" ? 0 : undefined,
        width: 404,
        maxWidth: "92vw",
        zIndex: 48,
        borderRadius: 4,
        border: "2px solid var(--ttd-brass-bright)",
        backgroundColor: "var(--ttd-lacquer-header)",
        boxShadow: "0 10px 28px var(--ttd-backdrop)",
        overflow: "hidden",
        pointerEvents: "none",
      }}
    >
      {/* Carved Rosewood Header */}
      <div
        style={{
          display: "flex",
          alignItems: "center",
          gap: 10,
          padding: "8px 10px",
          borderBottom: "2px solid var(--ttd-brass-bright)",
          color: "var(--ttd-gold-tab)",
        }}
      >
        <div
          style={{
            width: 52,
            height: 52,
            borderRadius: 3,
            overflow: "hidden",
            flexShrink: 0,
            border: "1.5px solid var(--ttd-brass-bright)",
            backgroundColor: "var(--ttd-lacquer-deep)",
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
          }}
        >
          {portraitUrl ? (
            <img
              src={portraitUrl}
              alt={name}
              width={52}
              height={52}
              style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center" }}
            />
          ) : (
            <img src={realmIconUrl(realmIndex)} alt={rLabel} width={34} height={34} style={{ objectFit: "contain" }} />
          )}
        </div>

        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 3 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
            <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", color: "var(--ttd-gold-tab)" }}>
              {name}
            </strong>
            <span
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 3,
                padding: "1px 6px",
                borderRadius: 2,
                border: "1px solid var(--ttd-brass-line)",
                backgroundColor: "var(--ttd-recess)",
                fontSize: "var(--ttd-text-xs)",
              }}
            >
              <img src={realmIconUrl(realmIndex)} alt="" width={12} height={12} />
              {rLabel}
            </span>
          </div>

          <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-text)" }}>
            <span>{sectName}</span>
            {primaryWay !== null && (
              <span style={{ padding: "0 5px", borderRadius: 2, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-lacquer-deep)" }}>
                {primaryWay}
              </span>
            )}
            {powerVal !== null && (
              <span style={{ padding: "0 5px", borderRadius: 2, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-recess)" }}>
                {trFight(lang, "Power", "Chiến Lực", "战力")} {Math.round(powerVal)}
              </span>
            )}
          </div>
        </div>
      </div>

      {/* Xuan Parchment Dossier Body */}
      <div
        style={{
          padding: "8px 10px",
          backgroundColor: "var(--ttd-parchment-base)",
          color: "var(--ttd-ink-dark)",
          fontSize: "var(--ttd-text-xs)",
          display: "flex",
          flexDirection: "column",
          gap: 6,
          fontVariantNumeric: "tabular-nums",
        }}
      >
        {/* Linh Căn purity chips */}
        <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
          <strong style={{ color: "var(--ttd-ink-gilt)" }}>{trFight(lang, "Linh Căn:", "Linh Căn:", "灵根：")}</strong>
          {roots.map((el) => (
            <span
              key={el}
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 3,
                padding: "1px 6px",
                borderRadius: 2,
                border: "1px solid var(--ttd-parchment-border)",
                backgroundColor: "var(--ttd-parchment-card)",
              }}
            >
              <img src={elementIconUrl(el)} alt="" width={12} height={12} />
              {prettySlug(el)}
            </span>
          ))}
        </div>

        {/* Vitals Summary */}
        <div
          style={{
            display: "grid",
            gridTemplateColumns: "1fr 1fr",
            gap: 4,
            padding: "5px 7px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-card)",
          }}
        >
          <div><strong>HP:</strong> {tray.hpCur.toLocaleString()} / {tray.hpMax.toLocaleString()}</div>
          <div>
            <strong>Qi:</strong> {tray.qiCur.toLocaleString()} / {tray.qiMax.toLocaleString()}
            {qiReserveShare > 0 ? ` (${Math.round(qiReserveShare * 100)}% res)` : ""}
          </div>
          <div><strong>{trFight(lang, "Ward:", "Linh Thuẫn:", "灵盾：")}</strong> {tray.wardShieldCur} / {tray.wardShieldMax}</div>
          <div><strong>{trFight(lang, "Body Shield:", "Hộ Thể:", "护体：")}</strong> {tray.bodyShieldCur} / {tray.bodyShieldMax}</div>
          {soulPct !== null && (
            <div><strong>{trFight(lang, "Soul Integrity:", "Thần Thức:", "神识：")}</strong> {soulPct}%</div>
          )}
          <div>
            <strong>{trFight(lang, "Death Refusal:", "Kháng Tử:", "抗死：")}</strong>{" "}
            {deathRefState === "armed"
              ? trFight(lang, "Armed (1 HP)", "Sẵn sàng (1 HP)", "就绪（1血）")
              : deathRefState === "spent"
                ? trFight(lang, "Shattered", "Đã vỡ", "已破")
                : "—"}
          </div>
        </div>

        {/* Live Combat State Pills */}
        {telegraphs !== undefined && (
          <div style={{ display: "flex", alignItems: "center", gap: 4, flexWrap: "wrap" }}>
            <strong style={{ color: "var(--ttd-ink-gilt)" }}>{trFight(lang, "State:", "Trạng thái:", "状态：")}</strong>
            <span style={{ padding: "1px 6px", borderRadius: 2, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-parchment-card)" }}>
              {prettySlug(telegraphs.rhythm)}
            </span>
            {telegraphs.stances.map((st) => (
              <span key={st} style={{ padding: "1px 6px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-card)" }}>
                {st}
              </span>
            ))}
            {telegraphs.modePills.map((mp) => (
              <span key={mp.id} style={{ padding: "1px 6px", borderRadius: 2, border: "1px solid var(--ttd-cinnabar)", backgroundColor: "var(--ttd-parchment-recess)" }}>
                {mp.label}
              </span>
            ))}
          </div>
        )}

        {/* 6-Stat Strip: Block / Evade / Crit / Divine Sense / ATK / Speed */}
        <div
          style={{
            display: "grid",
            gridTemplateColumns: "repeat(3, minmax(0, 1fr))",
            gap: 4,
            padding: "5px 7px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-recess)",
          }}
        >
          <div>{trFight(lang, "Block", "Đỡ", "格挡")}: <strong>{look?.block_val != null ? Math.round(look.block_val) : Math.round(tray.blockStat)}</strong></div>
          <div>{trFight(lang, "Evade", "Né", "闪避")}: <strong>{look?.evade_rate != null ? `${Math.round(look.evade_rate * 100)}%` : `${tray.evadePct}%`}</strong></div>
          <div>{trFight(lang, "Crit", "Bạo", "暴击")}: <strong>{look?.crit_rate != null ? `${Math.round(look.crit_rate * 100)}%` : `${tray.critPct}%`}</strong></div>
          <div>{trFight(lang, "Divine Sense", "Thần Thức", "神识")}: <strong>{look?.divine_sense != null ? look.divine_sense.toFixed(2) : "1.00"}</strong></div>
          <div>{trFight(lang, "ATK", "Công", "攻")}: <strong>{look?.atk_rating != null ? Math.round(look.atk_rating) : tray.atkScore}</strong></div>
          <div>{trFight(lang, "Speed", "Tốc", "速")}: <strong>{look?.speed_rating != null ? `${look.speed_rating >= 0 ? "+" : ""}${Math.round(look.speed_rating)}%` : "+0%"}</strong></div>
        </div>

        {/* Resistances & Soul Res */}
        <div style={{ display: "flex", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
          <span>
            <strong style={{ color: "var(--ttd-ink-gilt)" }}>{trFight(lang, "Resistances:", "Kháng:", "抗性：")}</strong>{" "}
            {resistances.length > 0
              ? resistances.map(([k, v]) => `${prettySlug(k)} ${Math.round(v)}%`).join(", ")
              : trFight(lang, "Balanced", "Cân bằng", "均衡")}
          </span>
          <span>
            <strong>{trFight(lang, "Soul Res:", "Kháng Hồn:", "神魂抗性：")}</strong> {Math.round(look?.soul_res ?? 0)}%
          </span>
        </div>

        {/* Techniques & Formation */}
        <div>
          <strong style={{ color: "var(--ttd-ink-gilt)" }}>{trFight(lang, "Techniques:", "Chiêu thức:", "法术：")}</strong>{" "}
          {techniques.length > 0
            ? techniques.slice(0, 6).map((t) => prettySlug(t)).join(" · ")
            : trFight(lang, "None observed", "Chưa ghi nhận", "暂未观测")}
        </div>
        <div style={{ borderTop: "1px solid var(--ttd-parchment-border)", paddingTop: 4, display: "flex", justifyContent: "space-between" }}>
          <strong style={{ color: "var(--ttd-ink-gilt)" }}>{trFight(lang, "Formation:", "Trận pháp:", "阵法：")}</strong>
          <span>{formationLabel}</span>
        </div>
      </div>
    </aside>
  );
}
