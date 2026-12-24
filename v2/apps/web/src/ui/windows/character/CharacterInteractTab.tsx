/**
 * Restored v1 `Interact` tab (`character_window.gd` `_build_interact`) rendered on
 * warm cream parchment with real painted icons, relationship ties, and live command verbs.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import { fnv1a32 } from "../../../l10n/text_norm.js";
import { PANEL_CARD_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  NOTICE_STYLE,
  dispatchWindowCommand,
  formatNum,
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
  readonly onOpenBiography: () => void;
  readonly onRefetch: () => void;
}

interface InteractVerbSpec {
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly hintEn: string;
  readonly hintVi: string;
  readonly icon: string;
  readonly danger?: boolean;
  readonly run: (data: CharacterView) => Promise<WindowCommandResult>;
  readonly openFightOnSuccess?: boolean;
}

const INTERACT_VERBS: readonly InteractVerbSpec[] = [
  {
    id: "greet",
    en: "Greet",
    vi: "Chào hỏi",
    hintEn: "Exchange formal cultivation courtesies",
    hintVi: "Hành lễ vấn an đạo hữu",
    icon: "/assets/icons/ui/bubble_people.png",
    run: (d) => dispatchWindowCommand({ kind: "interact_npc", target_id: d.person_id, verb: "greet", note: null }),
  },
  {
    id: "talk",
    en: "Discuss Dao",
    vi: "Đàm đạo",
    hintEn: "Share Dao insights and build rapport",
    hintVi: "Luận đạo tăng thiện cảm",
    icon: "/assets/icons/ui/badge_biography_scroll.png",
    run: (d) => dispatchWindowCommand({ kind: "interact_npc", target_id: d.person_id, verb: "talk", note: null }),
  },
  {
    id: "news",
    en: "Ask Rumors",
    vi: "Hỏi tin tức",
    hintEn: "Gather regional news and leads",
    hintVi: "Nghe ngóng phong thanh trong vùng",
    icon: "/assets/icons/ui/badge_search_lens.png",
    run: (d) => dispatchWindowCommand({ kind: "interact_npc", target_id: d.person_id, verb: "news", note: null }),
  },
  {
    id: "gift_10",
    en: "Gift 10 LT",
    vi: "Tặng 10 LT",
    hintEn: "Offer 10 Spirit Stones in goodwill",
    hintVi: "Tặng 10 linh thạch kết giao",
    icon: "/assets/icons/hud/res_linh_thach.png",
    run: (d) => dispatchWindowCommand({ kind: "interact_npc", target_id: d.person_id, verb: "gift", note: "10" }),
  },
  {
    id: "gift_50",
    en: "Gift 50 LT",
    vi: "Tặng 50 LT",
    hintEn: "Generous gift to warm relations",
    hintVi: "Hậu lễ tăng mạnh hảo cảm",
    icon: "/assets/icons/items/treasure_dao_an.png",
    run: (d) => dispatchWindowCommand({ kind: "interact_npc", target_id: d.person_id, verb: "gift", note: "50" }),
  },
  {
    id: "inspect",
    en: "Inspect Relation",
    vi: "Xem quan hệ",
    hintEn: "Assess current attitude and bond",
    hintVi: "Kiểm tra hảo cảm và nhân duyên",
    icon: "/assets/icons/ui/badge_observer_eye.png",
    run: (d) => dispatchWindowCommand({ kind: "interact_npc", target_id: d.person_id, verb: "inspect", note: null }),
  },
  {
    id: "spar",
    en: "Spar",
    vi: "Luận võ",
    hintEn: "Friendly martial exchange",
    hintVi: "Tỷ thí hữu nghị",
    icon: "/assets/icons/ui/badge_combat_jian.png",
    run: (d) => dispatchWindowCommand({ kind: "interact_npc", target_id: d.person_id, verb: "spar", note: null }),
  },
  {
    id: "duel",
    en: "Challenge Duel",
    vi: "Khiêu chiến",
    hintEn: "Launch a live combat bout",
    hintVi: "Khai chiến trực tiếp",
    icon: "/assets/icons/ui/medallion_battle_clash.png",
    danger: true,
    openFightOnSuccess: true,
    run: (d) => dispatchWindowCommand({ kind: "run_practice_fight", opponent_id: d.person_id, seed: computeDuelSeed(d) }),
  },
  {
    id: "sworn",
    en: "Swear Brotherhood",
    vi: "Kết nghĩa",
    hintEn: "Propose a sworn sibling oath (Kết Nghĩa)",
    hintVi: "Đề nghị kết nghĩa kim lan",
    icon: "/assets/icons/ties/ket_nghia.png",
    run: (d) => dispatchWindowCommand({ kind: "interact_npc", target_id: d.person_id, verb: "sworn", note: null }),
  },
  {
    id: "dao_lu",
    en: "Co-Reside (Đạo Lữ)",
    vi: "Đồng cư Đạo Lữ",
    hintEn: "Propose or toggle Dao companion co-residence",
    hintVi: "Đề nghị đồng tu song cư cùng Đạo Lữ",
    icon: "/assets/icons/ties/dao_lu.png",
    run: (d) => dispatchWindowCommand({ kind: "co_reside_dao_lu", target_id: d.person_id, enable: true }),
  },
  {
    id: "mentor",
    en: "Recruit Disciple",
    vi: "Thu đồ đệ",
    hintEn: "Adopt this cultivator as your disciple",
    hintVi: "Thu nhận làm đệ tử chân truyền",
    icon: "/assets/icons/ties/disciple.png",
    run: (d) => dispatchWindowCommand({ kind: "adopt_disciple", person_id: d.person_id }),
  },
  {
    id: "ask_work",
    en: "Ask for Work",
    vi: "Hỏi ủy thác",
    hintEn: "Request local commissions or errands",
    hintVi: "Hỏi thăm nhiệm vụ hoặc sai vặt",
    icon: "/assets/icons/ui/win_quests.png",
    run: (d) => dispatchWindowCommand({ kind: "world_misc_op", op: "quest_ask_work", target_id: d.person_id, aux_id: null, flag: null }),
  },
  {
    id: "sworn_help",
    en: "Call Sworn Help",
    vi: "Cầu viện kết nghĩa",
    hintEn: "Summon a sworn sibling's aid",
    hintVi: "Gọi huynh đệ kết nghĩa trợ giúp",
    icon: "/assets/icons/ties/companion.png",
    run: (d) => dispatchWindowCommand({ kind: "call_sworn_sibling_help", target_id: d.person_id, reason: "support" }),
  },
];

/** Warm-parchment Interact tab restoring v1 cultivator dialogue/social/combat verbs. */
export function CharacterInteractTab({
  data,
  lang,
  onOpenBiography,
  onRefetch,
}: CharacterInteractTabProps) {
  const [busyId, setBusyId] = useState<string | null>(null);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);

  const runVerb = async (verb: InteractVerbSpec): Promise<void> => {
    setBusyId(verb.id);
    setStatus(null);
    const res = await verb.run(data);
    setBusyId(null);
    setStatus(res);
    if (res.ok) {
      onRefetch();
      if (verb.openFightOnSuccess) {
        navigateToWindow("fight", data.person_id, "fight");
      }
    }
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="character-interact-tab">
      {status !== null && (
        <div
          style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={status.ok ? "status" : "alert"}
          data-testid="character-interact-status"
        >
          {status.errorCode !== null ? `${status.errorCode}: ` : ""}
          {status.message}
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
            style={{ fontSize: 10.5 }}
          >
            {trChar(lang, "Full Biography ›", "Xem Tiểu sử ›", "查看生平 ›")}
          </button>
        </div>

        <div style={{ display: "flex", flexWrap: "wrap", gap: "4px 12px", fontSize: 11.5 }}>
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
                {data.sect_rank !== null && data.sect_rank !== "none" ? ` · ${formatSectRank(data.sect_rank)}` : ""}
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
          <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>{data.ties.length}</span>
        </div>
        {data.ties.length === 0 ? (
          <div style={{ fontSize: 11.5, fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trChar(lang, "No recorded ties yet.", "Chưa có nhân duyên được ghi lại.", "尚无记录的羁绊。")}
          </div>
        ) : (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 4 }}>
            {data.ties.slice(0, 8).map((tie) => (
              <div
                key={`${tie.target_id}-${tie.relation}`}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 6,
                  padding: "4px 6px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-parchment-border)",
                  backgroundColor: "var(--ttd-parchment-light)",
                  fontSize: 11,
                }}
              >
                <span style={iconSocketStyle(22)}>
                  <img src={resolveTieIcon(tie.relation)} alt="" aria-hidden="true" width={17} height={17} style={{ objectFit: "contain" }} />
                </span>
                <div style={{ flex: 1, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  <EntityLink entityKey={tie.target_id} label={tie.target_name} targetKind="character" />
                  <div style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>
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
            {trChar(lang, "INTERACTION VERBS", "HÀNH ĐỘNG TƯƠNG TÁC", "互动选项")}
          </span>
        </div>

        {!data.alive ? (
          <div style={{ fontSize: 12, fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trChar(lang, "They have passed from this realm.", "Đạo hữu này đã quy tiên.", "此人已陨落。")}
          </div>
        ) : data.is_player ? (
          <div style={{ display: "flex", flexDirection: "column", gap: 6, fontSize: 11.5 }}>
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
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
            {INTERACT_VERBS.map((verb) => (
              <button
                key={verb.id}
                type="button"
                className={`ttd-btn ttd-btn-compact ${verb.danger ? "ttd-btn-commit" : ""}`}
                disabled={busyId !== null}
                title={trChar(lang, verb.hintEn, verb.hintVi)}
                data-testid={`btn-interact-${verb.id}`}
                onClick={() => void runVerb(verb)}
                style={{
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "flex-start",
                  gap: 6,
                  padding: "5px 7px",
                  fontSize: 11,
                  textAlign: "left",
                }}
              >
                <img src={verb.icon} alt="" aria-hidden="true" width={15} height={15} style={{ flexShrink: 0, objectFit: "contain" }} />
                <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {busyId === verb.id ? "..." : trChar(lang, verb.en, verb.vi)}
                </span>
              </button>
            ))}
          </div>
        )}
      </section>
    </div>
  );
}
