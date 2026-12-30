/**
 * Fallen Epitaph Banner & FoW-gated Life Trajectory / NPC Ambition Card extracted from
 * `CharacterBiographyTab.tsx` (`T-081`, keeps every file `<= 550` LOC).
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`, zero raw `checkmarks`, pure LF.
 */

import type { CharacterView } from "@ttd/bridge-types";
import {
  EntityLink,
  formatNum,
  humanizeSlug,
  navigateToWindow,
  type UiLang,
} from "../../components/index.js";
import { floorDisplayInt } from "./character_display_helpers.js";
import { formatCharRealm, trChar } from "./character_helpers.js";
import {
  CHAR_INSET_STYLE,
  CHAR_SUBHEAD_STYLE,
  charGaugeTroughStyle,
} from "./character_styles.js";
import { BrassDivider } from "./CharacterPortraitFrame.js";

export interface CharacterBiographyEpitaphExt {
  readonly death_year?: number | null;
  readonly death_cause?: string | null;
  readonly killer_id?: string | null;
  readonly killer_name?: string | null;
  readonly relics_held?: readonly { readonly item_id?: string; readonly name: string }[];
}

export interface CharacterBiographyTrajectoryExt {
  readonly prominence?: string | null;
  readonly milestone_label?: string | null;
  readonly milestone_progress?: number;
  readonly milestone_duration?: number;
  readonly goal_label?: string | null;
  readonly goal_desc?: string | null;
}

function formatAmbitionVisibilityReason(reason: string, lang: UiLang): string {
  switch (reason.trim().toLowerCase()) {
    case "observer":
      return trChar(lang, "Observer Omniscience", "Thiên Đạo Quan Sát", "天道全知");
    case "sandbox":
      return trChar(lang, "Sandbox", "Tự Do", "沙盒");
    case "self":
      return trChar(lang, "Self", "Bản Thân", "自身");
    case "attitude":
      return trChar(lang, "Trusted (Attitude)", "Tin Cậy (Thiện Cảm)", "信任（好感）");
    case "rumour":
      return trChar(lang, "Fresh Rumour", "Tin Đồn Mới", "近期传闻");
    default:
      return trChar(lang, "Concealed", "Ẩn giấu", "隐匿");
  }
}

/** Formats NPC/Observer ambition goal labels, normalizing internal ALL-CAPS engine tokens (`RC-W5B3A-07`). */
export function formatAmbitionGoalLabel(
  goalLabel: string | null | undefined,
  goalId: string | null | undefined,
  realmIndex: number,
  lang: UiLang,
): string {
  const raw = (goalLabel ?? "").trim() || (goalId ?? "").trim();
  const token = raw.replace(/[\s-]+/g, "_").toUpperCase();
  if (raw.length === 0 || token === "IDLE_CULTIVATING" || token === "IDLE") {
    return trChar(
      lang,
      `Cultivating steadily in ${formatCharRealm(realmIndex, lang)}`,
      `Tu hành ổn định tại ${formatCharRealm(realmIndex, lang)}`,
      `潜心精进${formatCharRealm(realmIndex, lang)}修为`,
    );
  }
  if (/^[A-Z0-9_ ]+$/.test(raw) && /[A-Z]{2,}/.test(raw)) {
    return humanizeSlug(raw.toLowerCase());
  }
  return raw;
}

export interface CharacterBioHeaderCardsProps {
  readonly data: CharacterView;
  readonly lang: UiLang;
  readonly observerMode: boolean;
  readonly epitaphExt?: CharacterBiographyEpitaphExt;
  readonly trajectoryExt?: CharacterBiographyTrajectoryExt;
}

/** Renders the Fallen Epitaph Banner (when `!alive`) or FoW-gated Ambition/Trajectory Card (when `alive`). */
export function CharacterBioHeaderCards({
  data,
  lang,
  observerMode,
  epitaphExt,
  trajectoryExt,
}: CharacterBioHeaderCardsProps) {
  const livedYears = floorDisplayInt(data.age);
  const epitaphYear = epitaphExt?.death_year ?? data.epitaph_year ?? null;
  const epitaphCause = epitaphExt?.death_cause ?? data.epitaph_cause ?? null;
  const epitaphKillerId = epitaphExt?.killer_id ?? data.epitaph_killer_id ?? null;
  const epitaphKillerName = epitaphExt?.killer_name ?? data.epitaph_killer_name ?? null;
  const epitaphRelics =
    epitaphExt?.relics_held ??
    data.gear
      .filter((g) => g.item_name !== null && g.item_name.trim().length > 0)
      .map((g) => ({ item_id: g.item_id ?? undefined, name: g.item_name! }));

  const prominenceLabel = (() => {
    if (trajectoryExt?.prominence) return trajectoryExt.prominence;
    if (data.realm_index >= 3 || (data.combat_rating ?? 0) >= 1500) {
      return trChar(lang, "Continental Titan", "Cự Phách Đại Lục", "大陆巨擘");
    }
    if (data.realm_index >= 1 || data.ties.length >= 4) {
      return trChar(lang, "Rising Notable", "Danh Tu Đang Lên", "声名鹊起");
    }
    return trChar(lang, "Local Cultivator", "Tu Sĩ Địa Phương", "一方修士");
  })();

  const amb = data.ambition ?? null;

  if (!data.alive) {
    return (
      <section
        data-testid="character-epitaph-section"
        style={{
          display: "flex",
          alignItems: "flex-start",
          gap: 10,
          padding: "9px 11px",
          borderRadius: 4,
          border: "2px solid var(--ttd-brass-bright)",
          backgroundColor: "var(--ttd-lacquer-header)",
          color: "var(--ttd-gold-text)",
        }}
      >
        <img src="/assets/icons/ui/badge_memorial_tablet.png" alt="" width={28} height={28} style={{ objectFit: "contain", flexShrink: 0 }} />
        <div style={{ display: "flex", flexDirection: "column", gap: 4, flex: 1, minWidth: 0 }}>
          <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", fontWeight: 700, color: "var(--ttd-gold-tab)" }}>
            {data.name} · {trChar(lang, `Lived ${formatNum(livedYears, 0)} Years`, `Hưởng thọ ${formatNum(livedYears, 0)} năm`, `寿享 ${formatNum(livedYears, 0)} 载`)} · {trChar(lang, "Peak:", "Đỉnh cao:", "生前巅峰：")} {formatCharRealm(data.realm_index, lang)}
            {epitaphYear !== null ? ` · Y${epitaphYear}` : ""}
          </div>
          <div style={{ display: "flex", flexWrap: "wrap", gap: "3px 12px", fontSize: "var(--ttd-text-xs)" }}>
            <span>
              {trChar(lang, "Cause:", "Nguyên nhân:", "陨因：")}{" "}
              <strong>
                {epitaphCause
                  ? humanizeSlug(epitaphCause)
                  : data.age >= data.lifespan_max
                    ? trChar(lang, "Natural lifespan exhausted", "Thọ nguyên cạn kiệt", "寿元耗尽坐化")
                    : trChar(lang, "Fell on the Dao path", "Vẫn lạc trên đường tu tiên", "陨落仙途")}
              </strong>
            </span>
            {epitaphKillerId ? (
              <span>
                {trChar(lang, "Slain by:", "Bị sát hại bởi:", "斩于其手：")}{" "}
                <EntityLink entityKey={epitaphKillerId} label={epitaphKillerName ?? epitaphKillerId} targetKind="character" />
              </span>
            ) : epitaphKillerName ? (
              <span>
                {trChar(lang, "Slain by:", "Bị sát hại bởi:", "斩于其手：")} <strong>{epitaphKillerName}</strong>
              </span>
            ) : null}
          </div>
          {epitaphRelics.length > 0 && (
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-brass-bright)" }}>
              {trChar(lang, "Relics Held:", "Di bảo lưu giữ:", "生前遗宝：")} {epitaphRelics.map((r) => r.name).join(", ")}
            </div>
          )}
        </div>
      </section>
    );
  }

  return (
    <section style={CHAR_INSET_STYLE} data-testid="character-life-trajectory-section">
      <div style={CHAR_SUBHEAD_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
          <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
          {trChar(lang, "LIFE TRAJECTORY & AMBITION", "QUỸ ĐẠO TU HÀNH & HOÀI BÃO", "生平轨迹与抱负")}
        </span>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
          {amb !== null && (
            <span
              data-testid="bio-ambition-visibility"
              data-reason={amb.visibility_reason}
              style={{
                padding: "1px 6px",
                borderRadius: 3,
                border: "1px solid var(--ttd-sepia-line)",
                backgroundColor: amb.visible ? "var(--ttd-danger-low-bg)" : "var(--ttd-parchment-tab)",
                color: amb.visible ? "var(--ttd-delta-pos)" : "var(--ttd-ink-muted)",
                fontSize: "var(--ttd-text-xs)",
                fontWeight: 700,
                textTransform: "none",
              }}
            >
              {formatAmbitionVisibilityReason(amb.visibility_reason, lang)}
            </span>
          )}
          <span
            data-testid="bio-prominence-badge"
            style={{
              padding: "1px 7px",
              borderRadius: 3,
              border: "1px solid var(--ttd-brass-bright)",
              backgroundColor: "var(--ttd-danger-mid-bg)",
              color: "var(--ttd-ink-gilt)",
              fontSize: "var(--ttd-text-xs)",
              fontWeight: 700,
              textTransform: "none",
            }}
          >
            {prominenceLabel}
          </span>
        </span>
      </div>
      <BrassDivider />
      <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", justifyContent: "space-between", gap: 8, fontSize: "var(--ttd-text-compact)" }}>
        <div style={{ display: "flex", flexDirection: "column", gap: 4, flex: 1, minWidth: 200 }}>
          {amb !== null && !amb.visible ? (
            <div
              data-testid="bio-ambition-fow-hidden"
              style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}
            >
              {trChar(
                lang,
                "Ambition & travel intent concealed — raise attitude (≥ +30) or hear fresh rumours to uncover their plans.",
                "Hoài bão & hành trình bị che khuất — nâng thiện cảm (≥ +30) hoặc nghe tin đồn mới để nắm bắt kế hoạch.",
                "抱负与行踪未明——提升好感（≥ +30）或打听近期传闻以探知其意图。",
              )}
            </div>
          ) : amb !== null ? (
            <>
              <div data-testid="bio-ambition-goal">
                <strong>{trChar(lang, "Active Ambition:", "Hoài bão hiện tại:", "当前抱负：")}</strong>{" "}
                {formatAmbitionGoalLabel(amb.goal_label, amb.goal_id, data.realm_index, lang)}
              </div>
              {amb.goal_desc && (
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{amb.goal_desc}</div>
              )}
              {amb.milestone_label && (
                <div style={{ display: "flex", flexDirection: "column", gap: 2 }} data-testid="bio-ambition-milestone">
                  <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {amb.milestone_label} ({amb.milestone_progress ?? 0}/{amb.milestone_duration ?? 4} {trChar(lang, "seasons", "mùa", "季")})
                  </span>
                  <div style={charGaugeTroughStyle(6)}>
                    <div
                      style={{
                        width: `${Math.min(100, Math.round(((amb.milestone_progress ?? 0) / Math.max(1, amb.milestone_duration ?? 4)) * 100))}%`,
                        height: "100%",
                        backgroundColor: "var(--ttd-brass-bright)",
                      }}
                    />
                  </div>
                </div>
              )}
              {amb.traveling === true && (
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontWeight: 600 }} data-testid="bio-ambition-travel">
                  {trChar(lang, "Traveling to:", "Đang di chuyển tới:", "正在前往：")}{" "}
                  {amb.travel_dest_id && amb.travel_dest_name ? (
                    <EntityLink entityKey={amb.travel_dest_id} label={amb.travel_dest_name} targetKind="places" />
                  ) : (
                    trChar(lang, "an uncharted place", "một bí cảnh vô danh", "某处未知之地")
                  )}
                  {typeof amb.travel_eta_seasons === "number" && (
                    <span> · {trChar(lang, `ETA ${amb.travel_eta_seasons}s`, `còn ${amb.travel_eta_seasons} mùa`, `约 ${amb.travel_eta_seasons} 季抵达`)}</span>
                  )}
                </div>
              )}
            </>
          ) : (
            <>
              <div>
                <strong>{trChar(lang, "Active Goal:", "Mục tiêu hiện tại:", "当前志向：")}</strong>{" "}
                {trajectoryExt?.goal_label ??
                  trChar(
                    lang,
                    `Advance in ${formatCharRealm(data.realm_index, lang)} (${data.location_name ?? "Wandering"})`,
                    `Tinh tiến tại cảnh giới ${formatCharRealm(data.realm_index, lang)} (${data.location_name ?? "Du phương"})`,
                    `精进${formatCharRealm(data.realm_index, lang)}修为（${data.location_name ?? "云游"}）`,
                  )}
              </div>
              {trajectoryExt?.milestone_label && (
                <div style={{ display: "flex", flexDirection: "column", gap: 2 }}>
                  <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {trajectoryExt.milestone_label} ({trajectoryExt.milestone_progress ?? 0}/{trajectoryExt.milestone_duration ?? 4} {trChar(lang, "seasons", "mùa", "季")})
                  </span>
                  <div style={charGaugeTroughStyle(6)}>
                    <div
                      style={{
                        width: `${Math.min(100, Math.round(((trajectoryExt.milestone_progress ?? 0) / Math.max(1, trajectoryExt.milestone_duration ?? 4)) * 100))}%`,
                        height: "100%",
                        backgroundColor: "var(--ttd-brass-bright)",
                      }}
                    />
                  </div>
                </div>
              )}
            </>
          )}
        </div>
        {(observerMode || !data.is_player) && data.location_id !== null && (
          <button
            type="button"
            className="ttd-wood-btn"
            data-testid="btn-bio-observer-locate"
            onClick={() => navigateToWindow("places", data.location_id ?? "")}
            style={{ minHeight: 32, fontSize: "var(--ttd-text-xs)" }}
          >
            <img src="/assets/icons/ui/win_places.png" alt="" width={13} height={13} />
            {trChar(lang, "Locate", "Định vị", "定位")}
          </button>
        )}
      </div>
    </section>
  );
}
