/**
 * Restored v1 `Interact` tab (`character_window.gd` `_build_interact`) rendered on
 * warm cream parchment with portrait/attitude/where/home banner (`CharacterInteractBanner`),
 * seasonal counter & focus yield, open loans & remembered flags, not-here gating,
 * `[Trait: X]` unlock badges, per-verb acceptance score/odds/lock reason/focus cost,
 * and breakdown tooltips.
 *
 * Strictly zero raw `#hex` literals, zero `as any`, zero raw `checkmarks`, zero `three` imports.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { CharacterView, NewsView, RelationshipsView, TieRowDto } from "@ttd/bridge-types";
import { fnv1a32 } from "../../../l10n/text_norm.js";
import { PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  dispatchWindowCommand,
  formatUserCommandError,
  navigateToWindow,
  useWindowQuery,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { PARCHMENT_SUBHEAD_STYLE, trChar } from "./character_helpers.js";
import {
  INTERACT_VERB_CATEGORIES,
  NPC_INTERACTION_CATALOG,
  buildInteractNpcCommand,
  type InteractVerbCategoryId,
  type NpcInteractVerbEntry,
} from "./character_interact_catalog.js";
import {
  classifyAttitudeBand,
  collectOpenLoans,
  collectRememberedFlags,
  readInteractPayload,
  type ServerVerbRow,
} from "./character_interact_helpers.js";
import { CharacterInteractBanner } from "./CharacterInteractBanner.js";
import { CharacterInteractParamBar } from "./CharacterInteractParamBar.js";
import { CharacterInteractVerbList } from "./CharacterInteractVerbList.js";

let duelCounter = 0;

function computeDuelSeed(data: CharacterView): string {
  duelCounter += 1;
  const seedKey = `${data.person_id}:${Math.round(data.age * 10)}:${data.level}:${Math.round(data.tu_vi)}:${duelCounter}`;
  const hash = fnv1a32(seedKey);
  return String(hash === 0 ? 1 : hash);
}

export interface CharacterInteractTabProps {
  readonly data: CharacterView;
  readonly lang: UiLang;
  readonly locked?: boolean;
  readonly onOpenBiography: () => void;
  readonly onRefetch: () => void;
}

interface SpecialActionSpec {
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly icon: string;
  readonly danger?: boolean;
  readonly openFightOnSuccess?: boolean;
  readonly run: (data: CharacterView, coResiding: boolean) => Promise<WindowCommandResult>;
}

const SPECIAL_ACTIONS: readonly SpecialActionSpec[] = [
  {
    id: "duel",
    en: "Practice Duel",
    vi: "Tỷ thí (Mẫu)",
    zh: "演武比试",
    icon: "/assets/icons/ui/medallion_battle_clash.png",
    danger: true,
    openFightOnSuccess: true,
    run: (d) => dispatchWindowCommand({ kind: "run_practice_fight", opponent_id: d.person_id, seed: computeDuelSeed(d) }),
  },
  {
    id: "dao_lu_coreside",
    en: "Co-Reside (Đạo Lữ)",
    vi: "Đồng cư Đạo Lữ",
    zh: "道侣同居",
    icon: "/assets/icons/ties/dao_lu.png",
    run: (d, coResiding) => dispatchWindowCommand({ kind: "co_reside_dao_lu", target_id: d.person_id, enable: !coResiding }),
  },
  {
    id: "mentor",
    en: "Adopt Disciple",
    vi: "Thu đồ đệ",
    zh: "收为弟子",
    icon: "/assets/icons/ties/disciple.png",
    run: (d) => dispatchWindowCommand({ kind: "adopt_disciple", person_id: d.person_id }),
  },
  {
    id: "ask_work",
    en: "Ask for Work",
    vi: "Hỏi ủy thác",
    zh: "询问差事",
    icon: "/assets/icons/ui/win_quests.png",
    run: (d) => dispatchWindowCommand({ kind: "world_misc_op", op: "quest_ask_work", target_id: d.person_id, aux_id: null, flag: null }),
  },
  {
    id: "sworn_help",
    en: "Call Sworn Help",
    vi: "Cầu viện kết nghĩa",
    zh: "向义兄弟求援",
    icon: "/assets/icons/ties/companion.png",
    run: (d) => dispatchWindowCommand({ kind: "call_sworn_sibling_help", target_id: d.person_id, reason: "support" }),
  },
];

/** Warm-parchment Interact tab exposing all 37 verbs with v1 portrait banner, odds, loans, and trait unlocks. */
export function CharacterInteractTab({
  data,
  lang,
  locked = false,
  onOpenBiography,
  onRefetch,
}: CharacterInteractTabProps) {
  const [activeCategory, setActiveCategory] = useState<"all" | InteractVerbCategoryId>("all");
  const [armedVerbId, setArmedVerbId] = useState<string | null>(null);
  const [paramVerb, setParamVerb] = useState<NpcInteractVerbEntry | null>(null);
  const [natalConfirmItemId, setNatalConfirmItemId] = useState<string | null>(null);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);
  const [coResideOverride, setCoResideOverride] = useState<boolean | null>(null);
  const activePersonIdRef = useRef(data.person_id);
  activePersonIdRef.current = data.person_id;

  useEffect(() => {
    setBusyId(null);
    setStatus(null);
    setCoResideOverride(null);
    setArmedVerbId(null);
    setParamVerb(null);
    setNatalConfirmItemId(null);
  }, [data.person_id]);

  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    `interact_player:${data.person_id}`,
    { kind: "character_detail", person_id: null },
    !data.is_player,
  );
  const relQuery = useWindowQuery<RelationshipsView & { readonly kind: "relationships" }>(
    `interact_rels:${data.person_id}`,
    { kind: "relationships", person_id: null },
    !data.is_player,
  );
  const newsQuery = useWindowQuery<NewsView & { readonly kind: "news_feed" }>(
    `interact_news:${data.person_id}`,
    { kind: "news_feed", category: null, offset: 0, limit: 30 },
    true,
  );

  const playerData = playerQuery.data ?? null;
  const payload = readInteractPayload(data);
  const playerTieRow: TieRowDto | null = useMemo(
    () => (relQuery.data?.ties ?? []).find((t) => t.target_id === data.person_id) ?? null,
    [relQuery.data, data.person_id],
  );

  const recentHistory = useMemo(() => {
    const rows = newsQuery.data?.rows ?? [];
    return rows
      .filter(
        (r) =>
          r.entity_ids.includes(data.person_id) ||
          r.text_markup.includes(data.person_id) ||
          (data.name.length > 1 && r.text_markup.includes(data.name)),
      )
      .slice(0, 5);
  }, [newsQuery.data, data.person_id, data.name]);

  const met = payload.met ?? (playerTieRow !== null || data.ties.length > 0);
  const attitudeScore = payload.attitude ?? Math.round(playerTieRow?.affinity ?? 0);
  const bandInfo = classifyAttitudeBand(attitudeScore, lang);
  const here =
    payload.here !== undefined
      ? payload.here
      : playerTieRow !== null
        ? playerTieRow.colocated
        : playerData?.location_id && data.location_id
          ? playerData.location_id === data.location_id
          : true;

  const interactionsUsed = payload.interactions_used ?? 0;
  const interactionsMax = payload.interactions_max ?? 2;
  const seasonTimeUsed = payload.season_time_used ?? 0;
  const focusYieldPct =
    payload.focus_yield_pct ?? Math.round(Math.max(0, Math.min(1, 1 - seasonTimeUsed)) * 100);
  const openLoans = collectOpenLoans(payload, playerTieRow);
  const rememberedFlags = collectRememberedFlags(payload);
  const serverVerbMap = useMemo(() => {
    const map = new Map<string, ServerVerbRow>();
    for (const row of payload.verbs ?? []) map.set(row.id, row);
    return map;
  }, [payload.verbs]);

  const liveCoResiding = coResideOverride ?? data.co_residing;
  const isBeast = Boolean(payload.is_beast);
  const homePlace = payload.home?.trim() || (data.sect_name ?? trChar(lang, "None", "Không có", "无"));

  const runSpecial = async (act: SpecialActionSpec): Promise<void> => {
    const reqPersonId = data.person_id;
    setBusyId(act.id);
    setStatus(null);
    const res = await act.run(data, liveCoResiding);
    if (activePersonIdRef.current !== reqPersonId) return;
    setBusyId(null);
    setStatus(res);
    if (res.ok) {
      if (act.id === "dao_lu_coreside") setCoResideOverride(!liveCoResiding);
      onRefetch();
      if (act.openFightOnSuccess) navigateToWindow("fight", "", "playback");
    } else if (act.id === "dao_lu_coreside" && (res.errorCode === "already_co_residing" || res.message.toLowerCase().includes("already co-residing"))) {
      setCoResideOverride(true);
    } else if (act.id === "dao_lu_coreside" && (res.errorCode === "not_co_residing" || res.message.toLowerCase().includes("not co-residing"))) {
      setCoResideOverride(false);
    }
  };

  const runCatalogVerb = async (verb: NpcInteractVerbEntry, noteOverride?: string | null): Promise<void> => {
    const reqPersonId = data.person_id;
    const finalNote = noteOverride !== undefined ? noteOverride : (verb.defaultNote ?? null);
    setBusyId(verb.id);
    setArmedVerbId(null);
    setStatus(null);
    const res = await dispatchWindowCommand(buildInteractNpcCommand(data.person_id, verb.id, finalNote));
    if (activePersonIdRef.current !== reqPersonId) return;
    setBusyId(null);
    setStatus(res);
    if (res.ok) {
      setNatalConfirmItemId(null);
      setParamVerb(null);
      onRefetch();
      if (verb.id === "trade") navigateToWindow("barter", data.person_id);
    } else if (verb.id === "trade_curio" && res.errorCode === "natal_confirm_required" && finalNote !== null && !finalNote.startsWith("confirm:")) {
      setNatalConfirmItemId(finalNote);
    }
  };

  const visibleVerbs =
    activeCategory === "all"
      ? NPC_INTERACTION_CATALOG
      : NPC_INTERACTION_CATALOG.filter((v) => v.category === activeCategory);
  const visibleSpecialActions = NPC_INTERACTION_CATALOG.some((v) => v.id === "work")
    ? SPECIAL_ACTIONS.filter((a) => a.id !== "ask_work")
    : SPECIAL_ACTIONS;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="character-interact-tab">
      {status !== null && (
        <div
          style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={status.ok ? "status" : "alert"}
          data-testid="character-interact-status"
        >
          {status.ok ? status.message : formatUserCommandError(status, lang)}
        </div>
      )}

      <CharacterInteractBanner
        data={data}
        lang={lang}
        met={met}
        attitudeScore={attitudeScore}
        bandInfo={bandInfo}
        {...(payload.band !== undefined ? { bandOverride: payload.band } : {})}
        here={here}
        homePlace={homePlace}
        {...(payload.archetype !== undefined ? { archetype: payload.archetype } : {})}
        recentHistory={recentHistory}
        onOpenBiography={onOpenBiography}
      />

      <section style={PANEL_SECTION_STYLE} data-testid="character-interact-verbs">
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ui/bubble_people.png" alt="" aria-hidden="true" width={14} height={14} />
            {trChar(lang, "INTERACTION VERBS", "HÀNH ĐỘNG TƯƠNG TÁC", "互动选项")} ({NPC_INTERACTION_CATALOG.length})
            {locked && (
              <span style={{ color: "var(--ttd-el-hoa-gauge)", fontWeight: 600 }}>
                {" · "}{trChar(lang, "Look only — an event waits", "Chỉ xem — có sự kiện đang chờ", "仅可查看 — 有事件待处理")}
              </span>
            )}
          </span>
        </div>

        {!data.alive ? (
          <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
            {trChar(lang, "They have passed from this realm.", "Đạo hữu này đã quy tiên.", "此人已陨落。")}
          </div>
        ) : isBeast ? (
          <div style={{ display: "flex", flexDirection: "column", gap: 6, fontSize: "var(--ttd-text-compact)" }} data-testid="interact-beast-guard">
            <div>{trChar(lang, `${data.name} only growls in reply.`, `${data.name} chỉ gầm nhẹ đáp lại.`, `${data.name} 只是低吼一声。`)}</div>
            {payload.owned_by_player && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-active"
                style={{ alignSelf: "flex-start" }}
                onClick={() => navigateToWindow("beasts", data.person_id, "beasts")}
              >
                {trChar(lang, "Manage in Companions ›", "Quản lý ở Linh Thú ›", "在灵兽中管理 ›")}
              </button>
            )}
          </div>
        ) : data.is_player ? (
          <div style={{ display: "flex", flexDirection: "column", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
            <div style={{ color: "var(--ttd-ink-muted)" }}>
              {trChar(
                lang,
                "Open another cultivator's sheet to greet, gift, spar, swear brotherhood, or challenge them.",
                "Mở hồ sơ tu sĩ khác để chào hỏi, tặng lễ, luận võ, kết nghĩa hoặc khiêu chiến.",
                "打开其他修士档案以拜会、赠礼、切磋、结拜或发起决斗。",
              )}
            </div>
            <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }}>
              <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-active" onClick={() => navigateToWindow("character_finder")}>
                {trChar(lang, "Find Cultivators ›", "Tìm Tu Sĩ ›", "寻找修士 ›")}
              </button>
              <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => navigateToWindow("relationships", data.person_id)}>
                {trChar(lang, "Companions & Ties ›", "Nhân Duyên ›", "亲友与羁绊 ›")}
              </button>
            </div>
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
            <div
              data-testid="interact-meta-strip"
              style={{
                display: "flex",
                flexWrap: "wrap",
                gap: "4px 12px",
                padding: "5px 7px",
                borderRadius: 3,
                border: "1px solid var(--ttd-parchment-border)",
                backgroundColor: "var(--ttd-parchment-light)",
                fontSize: "var(--ttd-text-xs)",
              }}
            >
              <span data-testid="interact-season-counter" style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
                <img src="/assets/icons/ui/bubble_people.png" alt="" aria-hidden="true" width={13} height={13} />
                {trChar(
                  lang,
                  `Interactions this season: ${interactionsUsed}/${interactionsMax}`,
                  `Tương tác mùa này: ${interactionsUsed}/${interactionsMax}`,
                  `本季互动：${interactionsUsed}/${interactionsMax}`,
                )}
              </span>
              <span
                data-testid="interact-focus-yield"
                style={{ display: "inline-flex", alignItems: "center", gap: 4, color: focusYieldPct < 100 ? "var(--ttd-brass-bright)" : "var(--ttd-ink)" }}
                {...createTooltipTriggerProps({
                  entityKey: "ui:char:interact:focus_yield",
                  inlineFallback: buildInlineTooltip(
                    "ui:char:interact:focus_yield",
                    trChar(lang, "Season focus yield", "Hiệu suất tâm lực mùa", "本季专注度"),
                    trChar(
                      lang,
                      `Remaining ${focusYieldPct}% (${seasonTimeUsed.toFixed(2)} season spent). Timed interactions tax this season's focus yield.`,
                      `Còn ${focusYieldPct}% (đã dùng ${seasonTimeUsed.toFixed(2)} mùa). Tương tác tốn thời gian làm giảm tâm lực mùa này.`,
                      `剩余 ${focusYieldPct}%（已消耗 ${seasonTimeUsed.toFixed(2)} 季）。耗时互动会消耗本季专注度。`,
                    ),
                  ),
                })}
              >
                <img src="/assets/icons/symbols/sym_time.png" alt="" aria-hidden="true" width={13} height={13} />
                {trChar(lang, `Season focus yield: ${focusYieldPct}% left`, `Tâm lực mùa: còn ${focusYieldPct}%`, `本季专注：剩余 ${focusYieldPct}%`)}
              </span>
            </div>

            {(openLoans.length > 0 || rememberedFlags.length > 0) && (
              <div style={{ display: "flex", flexDirection: "column", gap: 3, fontSize: "var(--ttd-text-xs)" }} data-testid="interact-loans-flags">
                {openLoans.map((loan, idx) => {
                  const overdue = loan.status === "overdue";
                  return (
                    <div
                      key={`loan-${idx}`}
                      data-testid={overdue ? "interact-loan-overdue" : "interact-loan-open"}
                      style={{
                        display: "flex",
                        alignItems: "center",
                        gap: 5,
                        color: overdue ? "var(--ttd-el-hoa-gauge)" : "var(--ttd-ink)",
                        fontWeight: overdue ? 700 : 500,
                      }}
                    >
                      <img src={overdue ? "/assets/icons/ui/badge_warn_brass.png" : "/assets/icons/hud/res_linh_thach.png"} alt="" aria-hidden="true" width={13} height={13} />
                      {overdue
                        ? trChar(lang, `Overdue loan: ${loan.amount} LT`, `Nợ quá hạn: ${loan.amount} LT`, `逾期借款：${loan.amount} 灵石`)
                        : trChar(
                            lang,
                            `Open loan: ${loan.amount} LT (due in ${Math.max(0, loan.seasons_left ?? 0)} season(s))`,
                            `Khoản vay mở: ${loan.amount} LT (còn ${Math.max(0, loan.seasons_left ?? 0)} mùa)`,
                            `未清借款：${loan.amount} 灵石（剩余 ${Math.max(0, loan.seasons_left ?? 0)} 季）`,
                          )}
                    </div>
                  );
                })}
                {rememberedFlags.length > 0 && (
                  <div style={{ color: "var(--ttd-ink-muted)" }} data-testid="interact-remembered-flags">
                    {trChar(lang, "Remembered:", "Ghi nhớ:", "铭记之事：")} {rememberedFlags.join(", ")}
                  </div>
                )}
              </div>
            )}

            {!here && (
              <div style={ERROR_NOTICE_STYLE} data-testid="interact-not-here-gate">
                {trChar(
                  lang,
                  `Not here — travel to ${data.location_name ?? "?"} to interact.`,
                  `Không ở đây — hãy di chuyển tới ${data.location_name ?? "?"} để tương tác.`,
                  `不在此处 — 请前往 ${data.location_name ?? "?"} 后再互动。`,
                )}
              </div>
            )}

            <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
              {visibleSpecialActions.map((act) => {
                const label =
                  act.id === "dao_lu_coreside"
                    ? liveCoResiding
                      ? trChar(lang, "End Co-Residence", "Tạm phân cư", "结束同居")
                      : trChar(lang, "Co-Reside (Đạo Lữ)", "Đồng cư Đạo Lữ", "道侣同居")
                    : trChar(lang, act.en, act.vi, act.zh);
                return (
                  <button
                    key={act.id}
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${act.danger ? "ttd-btn-commit" : ""}`}
                    disabled={locked || busyId !== null || !here}
                    data-testid={`btn-interact-${act.id}`}
                    onClick={() => void runSpecial(act)}
                    style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)" }}
                  >
                    <img src={act.icon} alt="" aria-hidden="true" width={13} height={13} />
                    <span>{busyId === act.id ? "..." : label}</span>
                  </button>
                );
              })}
            </div>

            <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }} role="tablist" aria-label="Interaction categories">
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${activeCategory === "all" ? "ttd-btn-active" : ""}`}
                style={{ fontSize: "var(--ttd-text-xs)" }}
                onClick={() => setActiveCategory("all")}
              >
                {trChar(lang, "All", "Tất cả", "全部")} ({NPC_INTERACTION_CATALOG.length})
              </button>
              {INTERACT_VERB_CATEGORIES.map((cat) => (
                <button
                  key={cat.id}
                  type="button"
                  className={`ttd-btn ttd-btn-compact ${activeCategory === cat.id ? "ttd-btn-active" : ""}`}
                  style={{ fontSize: "var(--ttd-text-xs)" }}
                  data-testid={`btn-interact-cat-${cat.id}`}
                  onClick={() => setActiveCategory(cat.id)}
                >
                  {trChar(lang, cat.en, cat.vi, cat.zh)}
                </button>
              ))}
            </div>

            {paramVerb !== null && (
              <CharacterInteractParamBar
                key={paramVerb.id}
                verb={paramVerb}
                target={data}
                lang={lang}
                busy={locked || busyId !== null}
                natalConfirmItemId={natalConfirmItemId}
                onSubmit={(note) => void runCatalogVerb(paramVerb, note)}
                onCancel={() => {
                  setParamVerb(null);
                  setNatalConfirmItemId(null);
                }}
              />
            )}

            <CharacterInteractVerbList
              verbs={visibleVerbs}
              npc={data}
              player={playerData}
              attitudeScore={attitudeScore}
              met={met}
              here={here}
              interactionsUsed={interactionsUsed}
              interactionsMax={interactionsMax}
              locked={locked}
              busyId={busyId}
              armedVerbId={armedVerbId}
              paramVerbId={paramVerb?.id ?? null}
              serverVerbMap={serverVerbMap}
              lang={lang}
              onTriggerVerb={(verb) => {
                const needsPicker = verb.paramKind !== undefined && verb.paramKind !== "trade";
                if (needsPicker) {
                  setArmedVerbId(null);
                  setNatalConfirmItemId(null);
                  setParamVerb(paramVerb?.id === verb.id ? null : verb);
                  return;
                }
                if (verb.confirm && armedVerbId !== verb.id) {
                  setArmedVerbId(verb.id);
                  return;
                }
                void runCatalogVerb(verb);
              }}
            />
          </div>
        )}
      </section>
    </div>
  );
}
