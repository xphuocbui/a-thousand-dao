/**
 * Restored v1 `Interact` tab (`character_window.gd` `_build_interact`) rendered on
 * warm cream parchment with real painted icons, relationship ties, and live command verbs.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useRef, useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import { fnv1a32 } from "../../../l10n/text_norm.js";
import { PANEL_CARD_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  NOTICE_STYLE,
  dispatchWindowCommand,
  formatNum,
  formatUserCommandError,
  humanizeSlug,
  navigateToWindow,
  resolveTieIcon,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  PARCHMENT_SUBHEAD_STYLE,
  formatCharRealm,
  iconSocketStyle,
  realmIconUrl,
  trChar,
} from "./character_helpers.js";
import { formatSectRank } from "../sect/sect_helpers.js";
import {
  INTERACT_VERB_CATEGORIES,
  NPC_INTERACTION_CATALOG,
  buildInteractNpcCommand,
  type InteractVerbCategoryId,
  type NpcInteractVerbEntry,
} from "./character_interact_catalog.js";
import { CharacterInteractParamBar } from "./CharacterInteractParamBar.js";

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

/** Warm-parchment Interact tab exposing all 36 `npc_interactions.json` verbs & special actions (`RC15-8B-P2-01`). */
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

  const liveCoResiding = coResideOverride ?? data.co_residing;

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
    const res = await dispatchWindowCommand(
      buildInteractNpcCommand(data.person_id, verb.id, finalNote),
    );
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

  const visibleVerbs = activeCategory === "all"
    ? NPC_INTERACTION_CATALOG
    : NPC_INTERACTION_CATALOG.filter((v) => v.category === activeCategory);
  const catalogHasAskWork = NPC_INTERACTION_CATALOG.some((v) => v.id === "work");
  const visibleSpecialActions = catalogHasAskWork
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

      {/* Who they are summary */}
      <section style={PANEL_CARD_STYLE}>
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ui/bubble_people.png" alt="" aria-hidden="true" width={14} height={14} />
            {trChar(lang, "WHO THEY ARE", "THÂN THẾ ĐẠO HỮU", "修士概况")}
          </span>
          <button
            type="button"
            className="ttd-tooltip-link"
            onClick={onOpenBiography}
            data-testid="btn-interact-open-bio"
            style={{ fontSize: "var(--ttd-text-xs)" }}
          >
            {trChar(lang, "Full Biography ›", "Xem Tiểu sử ›", "查看生平 ›")}
          </button>
        </div>

        <div style={{ display: "flex", flexWrap: "wrap", gap: "4px 12px", fontSize: "var(--ttd-text-compact)" }}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
            <img src={realmIconUrl(data.realm_index)} alt="" aria-hidden="true" width={14} height={14} />
            <strong>{formatCharRealm(data.realm_index, lang)}</strong>
          </span>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
            <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={14} height={14} />
            {data.location_name ?? trChar(lang, "Wandering", "Du phương", "云游")}
          </span>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
            <img src="/assets/icons/hud/res_sect.png" alt="" aria-hidden="true" width={14} height={14} />
            {data.sect_id !== null && /^s\d+$/i.test(data.sect_id) ? (
              <>
                <EntityLink entityKey={data.sect_id} label={data.sect_name ?? data.sect_id} targetKind="sect" />
                {data.sect_rank !== null && data.sect_rank !== "none" ? ` · ${formatSectRank(data.sect_rank, lang)}` : ""}
              </>
            ) : (
              trChar(lang, "Loose Cultivator", "Tán tu", "散修")
            )}
          </span>
        </div>
      </section>

      {/* Ties snapshot */}
      <section style={PANEL_SECTION_STYLE}>
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ui/win_relationships.png" alt="" aria-hidden="true" width={14} height={14} />
            {trChar(lang, "KNOWN TIES", "NHÂN DUYÊN HIỆN TẠI", "已知羁绊")}
          </span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{data.ties.length}</span>
        </div>
        {data.ties.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trChar(lang, "No recorded ties yet.", "Chưa có nhân duyên được ghi lại.", "尚无记录的羁绊。")}
          </div>
        ) : (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 4 }}>
            {data.ties.slice(0, 8).map((tie, idx) => (
              <div
                key={`${tie.target_id}-${tie.relation}-${idx}`}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 6,
                  padding: "4px 6px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-parchment-border)",
                  backgroundColor: "var(--ttd-parchment-light)",
                  fontSize: "var(--ttd-text-xs)",
                }}
              >
                <span style={iconSocketStyle(22)}>
                  <img src={resolveTieIcon(tie.relation)} alt="" aria-hidden="true" width={17} height={17} style={{ objectFit: "contain" }} />
                </span>
                <div style={{ flex: 1, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  <EntityLink entityKey={tie.target_id} label={tie.target_name} targetKind="character" />
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {humanizeSlug(tie.relation)} · {formatNum(tie.score, 0)}
                  </div>
                </div>
              </div>
            ))}
          </div>
        )}
      </section>

      {/* Action verbs panel */}
      <section style={PANEL_SECTION_STYLE} data-testid="character-interact-verbs">
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ui/bubble_people.png" alt="" aria-hidden="true" width={14} height={14} />
            {trChar(lang, "INTERACTION VERBS", "HÀNH ĐỘNG TƯƠNG TÁC", "互动选项")} ({NPC_INTERACTION_CATALOG.length})
          </span>
        </div>

        {!data.alive ? (
          <div style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trChar(lang, "They have passed from this realm.", "Đạo hữu này đã quy tiên.", "此人已陨落。")}
          </div>
        ) : data.is_player ? (
          <div style={{ display: "flex", flexDirection: "column", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
            <div style={{ color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
              {trChar(
                lang,
                "Open another cultivator's sheet to greet, gift, spar, swear brotherhood, or challenge them.",
                "Mở hồ sơ tu sĩ khác để chào hỏi, tặng lễ, luận võ, kết nghĩa hoặc khiêu chiến.",
                "打开其他修士档案以拜会、赠礼、切磋、结拜或发起决斗。",
              )}
            </div>
            <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }}>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-active"
                onClick={() => navigateToWindow("character_finder")}
              >
                {trChar(lang, "Find Cultivators ›", "Tìm Tu Sĩ ›", "寻找修士 ›")}
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                onClick={() => navigateToWindow("relationships", data.person_id)}
              >
                {trChar(lang, "Companions & Ties ›", "Nhân Duyên ›", "亲友与羁绊 ›")}
              </button>
            </div>
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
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
                    disabled={locked || busyId !== null}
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

            <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
              {visibleVerbs.map((verb) => {
                const isArmed = armedVerbId === verb.id;
                const isParamOpen = paramVerb?.id === verb.id;
                const label = trChar(lang, verb.en, verb.vi, verb.zh);
                const needsPicker = verb.paramKind !== undefined && verb.paramKind !== "trade";
                return (
                  <button
                    key={verb.id}
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${isArmed || isParamOpen || verb.danger ? "ttd-btn-commit" : ""}`}
                    disabled={locked || busyId !== null}
                    data-testid={`btn-interact-${verb.id}`}
                    onClick={() => {
                      if (needsPicker) {
                        setArmedVerbId(null);
                        setNatalConfirmItemId(null);
                        setParamVerb(isParamOpen ? null : verb);
                        return;
                      }
                      if (verb.confirm && !isArmed) {
                        setArmedVerbId(verb.id);
                        return;
                      }
                      void runCatalogVerb(verb);
                    }}
                    style={{
                      display: "flex",
                      alignItems: "center",
                      justifyContent: "flex-start",
                      gap: 6,
                      padding: "5px 7px",
                      fontSize: "var(--ttd-text-xs)",
                      textAlign: "left",
                    }}
                  >
                    <img src={verb.icon} alt="" aria-hidden="true" width={15} height={15} style={{ flexShrink: 0, objectFit: "contain" }} />
                    <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                      {busyId === verb.id
                        ? "..."
                        : isArmed
                          ? trChar(lang, `Confirm ${label}?`, `Xác nhận ${label}?`, `确认${label}？`)
                          : label}
                    </span>
                  </button>
                );
              })}
            </div>
          </div>
        )}
      </section>
    </div>
  );
}
