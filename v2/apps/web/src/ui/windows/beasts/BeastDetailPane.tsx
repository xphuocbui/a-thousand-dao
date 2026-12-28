/**
 * V1-faithful 4-inset Spirit Beast detail inspector (`BST-09`, audit #34, #37).
 * Enforces `BEAST_RENAME_MAX_CHARS = 24`, blocks renaming authored/unique beasts,
 * and surfaces `tu_vi / tu_vi_req`, `age/lifespan` amber + natal severance warning,
 * loyalty min/floor, `injured_seasons`, `Blood-Soul Contract`, `Combat Synergy`,
 * `Seasonal Upkeep`, `Pin to Outliner`, and `Dead Beast` notice.
 */

import { useEffect, useRef, type CSSProperties, type ReactNode } from "react";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { formatLt, formatNum, formatRealm, humanizeSlug, resolveBeastIcon, uiText, type UiLang } from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { BEAST_RENAME_MAX_CHARS, canRenameBeast, normalizeBeastRename, type ExtendedBeastDto } from "./beasts_logic.js";

export interface BeastDetailPaneProps {
  readonly beast: ExtendedBeastDto;
  readonly pinned?: boolean;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onRename: (nextName: string) => Promise<boolean>;
  readonly onPin?: () => void;
  readonly actionsSlot: ReactNode;
}

const INSET_STYLE: CSSProperties = { display: "flex", flexDirection: "column", gap: 8, padding: "8px 10px" };
const INSET_TITLE_STYLE: CSSProperties = { fontSize: "var(--ttd-text-compact)", fontWeight: 700, textTransform: "uppercase", letterSpacing: "0.04em", color: "var(--ttd-ink-dark)" };
const MINI_TILE_STYLE: CSSProperties = { display: "flex", flexDirection: "column", gap: 2, padding: "6px 8px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-base)" };

function RenameInlineRow({ beast, lang, busy, onRename }: { readonly beast: ExtendedBeastDto; readonly lang: UiLang; readonly busy: boolean; readonly onRename: (nextName: string) => Promise<boolean> }) {
  const inputRef = useRef<HTMLInputElement | null>(null);
  const lastSubmittedRef = useRef(beast.name);
  useEffect(() => { lastSubmittedRef.current = beast.name; }, [beast.entity_id, beast.name]);

  if (!canRenameBeast(beast)) {
    return (
      <span data-testid={`beast-rename-locked-${beast.entity_id}`} style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
        {uiText(lang, "Unique / authored beast — name cannot be changed.", "Linh thú độc nhất — không thể đổi tên.", "独有灵兽，无法更改名称。")}
      </span>
    );
  }

  const submit = (raw: string): void => {
    if (busy) return;
    const clean = normalizeBeastRename(raw);
    if (clean.length === 0 || clean === lastSubmittedRef.current) return;
    void onRename(clean).then((ok) => { if (ok) lastSubmittedRef.current = clean; });
  };
  return (
    <div style={{ display: "flex", gap: 6, alignItems: "center" }}>
      <UncontrolledTextInput
        key={`${beast.entity_id}:${beast.name}`} inputRef={inputRef} className="ttd-input"
        defaultValue={beast.name} disabled={busy} maxLengthCommit={BEAST_RENAME_MAX_CHARS}
        ariaLabel={`Rename ${beast.name}`}
        placeholder={uiText(lang, "New name (max 24 chars)...", "Tên mới (tối đa 24 ký tự)...", "新名称（最多24字）...")}
        onCommit={(val) => submit(val)}
      />
      <button type="button" className="ttd-wood-btn" disabled={busy} onMouseDown={(ev) => ev.preventDefault()} onClick={() => submit(inputRef.current?.value ?? beast.name)}>
        {uiText(lang, "Rename", "Đổi tên", "改名")}
      </button>
    </div>
  );
}

/** 4-inset right-hand inspector for the currently selected Spirit Beast. */
export function BeastDetailPane({ beast, pinned = false, lang, busy, onRename, onPin, actionsSlot }: BeastDetailPaneProps) {
  const loyaltyPct = Math.max(0, Math.min(100, beast.loyalty));
  const portraitUrl = resolveBeastIcon(beast.species || beast.name);
  const isDead = beast.alive === false;
  const tuVi = beast.tu_vi ?? 0;
  const tuViReq = Math.max(1, beast.tu_vi_req ?? 100);
  const tuViPct = Math.min(100, (tuVi / tuViReq) * 100);
  const ageVal = beast.age ?? 0;
  const rawLifespan = beast.lifespan ?? beast.beast_lifespan;
  const lifeMax = Math.max(1, rawLifespan ?? 150);
  const lifeWarn = beast.lifespan_warn === true || (rawLifespan !== undefined && (lifeMax - ageVal) / lifeMax <= 0.1);
  const loyMin = beast.loyalty_min ?? (beast.is_cross_realm ? 60 : 30);
  const loyFloor = beast.loyalty_floor ?? (beast.is_natal ? 50 : 0);
  const injSeasons = beast.injured_seasons ?? 0;

  if (isDead) {
    return (
      <section className="ttd-v1-inset" style={INSET_STYLE} data-testid={`dead-beast-notice-${beast.entity_id}`}>
        <div style={INSET_TITLE_STYLE}>{uiText(lang, "Spirit Beast Passed Away", "Linh Thú Đã Quy Tiên", "灵兽已故")}</div>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
        <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, `${beast.name} has passed away. Its memory remains inscribed in your chronicle.`, `${beast.name} đã qua đời. Ký ức về nó vẫn lưu trong biên niên.`, `${beast.name} 已然陨落，其记忆仍铭刻于编年之中。`)}
        </div>
      </section>
    );
  }

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 10, minWidth: 0 }} data-testid={`beast-detail-${beast.entity_id}`}>
      <section className="ttd-v1-inset" style={INSET_STYLE}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
          <div style={INSET_TITLE_STYLE}>{uiText(lang, "Selected Spirit Beast", "Linh Thú Đang Chọn", "已选灵兽")}</div>
          {onPin && (
            <button type="button" className="ttd-wood-btn" disabled={busy} data-testid={`btn-beast-pin-outliner-${beast.entity_id}`} onClick={onPin} style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}>
              <img src="/assets/icons/ui/status_star.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
              {pinned ? uiText(lang, "Pinned to Outliner", "Đã ghim Outliner", "已置顶") : uiText(lang, "Pin to Outliner", "Ghim vào Outliner", "置顶到侧栏")}
            </button>
          )}
        </div>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
        <div style={{ display: "flex", gap: 12, alignItems: "flex-start" }}>
          <div style={{ width: 96, height: 118, borderRadius: 2, overflow: "hidden", flexShrink: 0, border: `2px solid ${beast.is_natal ? "var(--ttd-brass-bright)" : "var(--ttd-brass-dim)"}`, backgroundColor: "var(--ttd-lacquer-deep)" }}>
            <img src={portraitUrl} alt={beast.name} width={96} height={118} decoding="sync" style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }} />
          </div>
          <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 6 }}>
            <h3 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", fontWeight: 700, color: "var(--ttd-ink-dark)" }}>{beast.name}</h3>
            <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)" }}>
              {humanizeSlug(beast.species)} · {formatRealm(beast.realm_index, lang)}
              {beast.stage_label ? ` (${beast.stage_label})` : ""}
              {beast.is_cross_realm ? ` · ${uiText(lang, "+1 Realm", "+1 Cảnh giới", "+1 境界")}` : ""}
            </div>
            <RenameInlineRow beast={beast} lang={lang} busy={busy} onRename={onRename} />
          </div>
        </div>
      </section>

      <section className="ttd-v1-inset" style={INSET_STYLE}>
        <div style={INSET_TITLE_STYLE}>{uiText(lang, "Growth, Lifespan & Loyalty", "Trưởng Thành, Thọ Nguyên & Trung Thành", "成长、寿元与忠诚")}</div>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />

        {(beast.tu_vi !== undefined || beast.tu_vi_req !== undefined) && (
          <div style={{ display: "flex", flexDirection: "column", gap: 3 }} data-testid={`beast-tuvi-${beast.entity_id}`}>
            <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              <span>{uiText(lang, "Cultivation (Tu Vi)", "Tu Vi Linh Thú", "灵兽修为")}</span>
              <span>{formatNum(tuVi, 0)} / {formatNum(tuViReq, 0)}{beast.tu_vi_gain ? ` (+${formatNum(beast.tu_vi_gain, 1)}/s)` : ""}</span>
            </div>
            <div className="ttd-kit-bar-trough" style={{ height: 8 }}><div style={{ width: `${tuViPct}%`, height: "100%", backgroundColor: "var(--ttd-brass-bright)" }} /></div>
          </div>
        )}

        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
          <div style={MINI_TILE_STYLE}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Lifespan", "Thọ nguyên", "寿元")}</span>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: lifeWarn ? "var(--ttd-amber-paper)" : "var(--ttd-ink-dark)" }} data-testid={`beast-lifespan-${beast.entity_id}`}>
              {Math.round(ageVal)} / {Math.round(lifeMax)}y {lifeWarn ? uiText(lang, "(Near end)", "(Sắp hết)", "（将尽）") : ""}
            </strong>
          </div>
          <div style={MINI_TILE_STYLE}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Loyalty (Min / Floor)", "Trung thành (Tối thiểu / Sàn)", "忠诚（出战/下限）")}</span>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
              {formatNum(beast.loyalty, 0)}% ({loyMin} / {loyFloor})
            </strong>
          </div>
        </div>
        <div className="ttd-kit-bar-trough" style={{ height: 8 }}>
          <div style={{ width: `${loyaltyPct}%`, height: "100%", backgroundColor: loyaltyPct >= loyMin ? "var(--ttd-meter-good)" : loyaltyPct >= 30 ? "var(--ttd-meter-warn)" : "var(--ttd-meter-bad)" }} />
        </div>

        {lifeWarn && beast.is_natal && (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-cinnabar)", fontWeight: 700 }} data-testid={`beast-natal-lethal-${beast.entity_id}`}>
            {uiText(lang, "Natal lethal severance risk on death (+15 Heart Demon / Tâm Ma)!", "Nguy cơ phản phệ bản mệnh khi chết (+15 Tâm Ma)!", "本命陨落反噬风险（+15 心魔）！")}
          </div>
        )}
        {!beast.is_natal && loyFloor === 0 && beast.loyalty <= 15 && (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-cinnabar)", fontWeight: 600 }}>
            {uiText(lang, "At loyalty 0, a non-natal spirit beast breaks free and returns to the wild.", "Khi trung thành về 0, linh thú thường sẽ thoát đi.", "忠诚度归零时，非本命灵兽将挣脱归野。")}
          </div>
        )}
        {injSeasons > 0 && (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-cinnabar)", fontWeight: 600 }} data-testid={`beast-injured-${beast.entity_id}`}>
            {uiText(lang, `Injured: ${injSeasons} season(s) remaining (-30% combat share).`, `Bị thương: còn ${injSeasons} mùa (-30% chiến lực).`, `受伤：剩余 ${injSeasons} 季（战力 -30%）。`)}
          </div>
        )}
      </section>

      <section className="ttd-v1-inset" style={INSET_STYLE}>
        <div style={INSET_TITLE_STYLE}>{uiText(lang, "Blood-Soul Contract, Synergy & Upkeep", "Khế Ước, Cộng Hưởng & Chi Phí", "血魂契约、共鸣与供养")}</div>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
          <div style={MINI_TILE_STYLE}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Blood-Soul Contract", "Huyết Hồn Khế Ước", "血魂契约")}</span>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
              {beast.is_natal
                ? `${uiText(lang, "Bound", "Đã lập", "已缔结")}${beast.bond_years ? ` (${formatNum(beast.bond_years, 1)}y · +${formatNum(beast.natal_bond_pct ?? 0, 1)}%)` : ""}`
                : uiText(lang, "Not Bound", "Chưa lập", "未缔结")}
            </strong>
          </div>
          <div style={MINI_TILE_STYLE}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Combat Synergy", "Cộng hưởng chiến đấu", "战斗共鸣")}</span>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
              {beast.art_synergy ? uiText(lang, "Active Art Synergy", "Đang cộng hưởng", "功法共鸣中") : beast.active_in_combat ? uiText(lang, "Deployed", "Xuất chiến", "出战中") : uiText(lang, "Resting", "Nghỉ ngơi", "休整中")}
            </strong>
          </div>
          <div style={MINI_TILE_STYLE}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Seasonal Upkeep", "Chi phí theo mùa", "季节供养")}</span>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: beast.upkeep_waived || beast.hatched_this_season ? "var(--ttd-jade)" : "var(--ttd-ink-dark)" }}>
              {beast.upkeep_waived || beast.hatched_this_season
                ? uiText(lang, "Waived this season", "Miễn phí mùa này", "本季免供养")
                : typeof beast.upkeep_lt === "number" ? `${formatLt(beast.upkeep_lt)}/s` : uiText(lang, "Varies", "Tùy loài", "随阶计")}
            </strong>
          </div>
          {beast.element && (
            <div style={MINI_TILE_STYLE}>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Element", "Ngũ hành", "五行")}</span>
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>{humanizeSlug(beast.element)}</strong>
            </div>
          )}
        </div>
      </section>

      <section className="ttd-v1-inset" style={INSET_STYLE}>
        <div style={INSET_TITLE_STYLE}>{uiText(lang, "Actions", "Thao Tác", "操作")}</div>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
        {actionsSlot}
      </section>
    </div>
  );
}
