/**
 * Extracted Story Seeds, Rollback Confirm, Destructive Impact Confirm, OpFlag Toggle,
 * and Token Select helpers for `GodModeDrawer` (`V19` GM-04, Wave 25E Parity).
 */

import { QueryErrorNotice, type QueryErrorSource } from "../components/QueryErrorNotice.js";
import { useState, type CSSProperties } from "react";
import type { GodModeStateView } from "@ttd/bridge-types";
import { CapsuleSwitch } from "../components/CapsuleSwitch.js";
import {
  ERROR_NOTICE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../components/index.js";
import {
  GOD_SECT_POLITICS_ACTIONS,
  GOD_SECT_RELATIONS,
  GOD_WORLD_CYCLE_IDS,
  STORY_SEED_LOCALIZED,
  formatDivineRollbackConfirm,
  resolveStorySeedBanner,
  resolveStorySeedIcon,
  type GodOpDef,
  type GodTabDef,
  type GodTabId,
} from "./god_mode_catalog.js";

/** Canonical op-step counts per Story Seed matching `crates/sim-session/src/god_mode/seeds.rs`. */
export const STORY_SEED_STEP_COUNTS: Readonly<Record<string, number>> = {
  anoint_underdog: 3,
  spark_great_war: 3,
  awaken_rival_prodigies: 4,
  ancient_relic_awakening: 3,
  heavenly_tribulation_storm: 3,
  spark_coalition: 5,
  rise_of_new_dynasty: 3,
  shatter_the_hegemon: 3,
  relic_bloodbath: 4,
  age_of_cataclysm: 3,
};

/** Interactive `opFlag` toggle for all 4 flag-bearing God Mode ops (CRITICAL #1). */
export function GodModeOpFlagToggle({
  lang,
  op,
  checked,
  disabled,
  onChange,
}: {
  readonly lang: UiLang;
  readonly op: GodOpDef;
  readonly checked: boolean;
  readonly disabled: boolean;
  readonly onChange: (next: boolean) => void;
}) {
  if (op.flagLabelEn === undefined) return null;
  const label = uiText(
    lang,
    op.flagLabelEn,
    op.flagLabelVi ?? op.flagLabelEn,
    op.flagLabelZh ?? op.flagLabelEn,
  );
  return (
    <div
      data-testid={`god-op-flag-row-${op.op}`}
      style={{
        display: "flex",
        alignItems: "center",
        justifyContent: "space-between",
        gap: 8,
        padding: "5px 8px",
        borderRadius: 2,
        border: "1px solid var(--ttd-brass-line)",
        backgroundColor: "var(--ttd-lacquer-header)",
        color: "var(--ttd-gold-text)",
        fontSize: "var(--ttd-text-xs)",
      }}
    >
      <span style={{ fontWeight: 600 }}>{label}</span>
      <CapsuleSwitch
        checked={checked}
        disabled={disabled}
        testId="god-op-flag-toggle"
        ariaLabel={label}
        label={checked ? uiText(lang, "on", "bật", "开") : uiText(lang, "off", "tắt", "关")}
        onChange={onChange}
      />
    </div>
  );
}

/** Cancel-first inline confirmation card with multi-line impact summary (MAJOR #22). */
export function GodModeDestructiveConfirmCard({
  lang,
  op,
  targetId,
  secondaryId,
  amount,
  opFlag,
  cooldownSec,
  busyCmd,
  onCancel,
  onConfirm,
}: {
  readonly lang: UiLang;
  readonly op: GodOpDef;
  readonly targetId: string;
  readonly secondaryId: string;
  readonly amount: number | null;
  readonly opFlag: boolean;
  readonly cooldownSec: number;
  readonly busyCmd: boolean;
  readonly onCancel: () => void;
  readonly onConfirm: () => void;
}) {
  const impacts: string[] = [];
  if (op.op === "trigger_tribulation") {
    impacts.push(uiText(lang, `Target ${targetId || "(unspecified)"} will immediately face a lethal Heavenly Tribulation.`, `Mục tiêu ${targetId || "(chưa chọn)"} sẽ lập tức hứng chịu Thiên Kiếp sinh tử.`, `目标 ${targetId || "（未指定）"} 将立即承受生死天劫。`));
    impacts.push(uiText(lang, "Failure may kill the cultivator or scar their Dao foundation.", "Thất bại có thể khiến tu sĩ vẫn lạc hoặc tổn hại đạo cơ.", "渡劫失败可能导致修士陨落或道基受损。"));
  } else if (op.op === "drain_stones") {
    impacts.push(uiText(lang, `Removes up to ${amount ?? 1000} Spirit Stones from ${targetId || "target"}'s purse.`, `Rút tối đa ${amount ?? 1000} Linh Thạch khỏi túi của ${targetId || "mục tiêu"}.`, `将从 ${targetId || "目标"} 囊中扣除最多 ${amount ?? 1000} 灵石。`));
  } else if (op.op === "force_duel") {
    impacts.push(uiText(lang, `Forces ${targetId || "Fighter A"} vs ${secondaryId || "Fighter B"} into immediate combat.`, `Ép ${targetId || "Tu sĩ A"} và ${secondaryId || "Tu sĩ B"} giao đấu ngay lập tức.`, `强制 ${targetId || "甲方"} 与 ${secondaryId || "乙方"} 立即斗法。`));
    if (opFlag) {
      impacts.push(uiText(lang, "Lethal mode enabled: the loser may be slain on the spot.", "Đấu sinh tử đang bật: kẻ thua có thể bỏ mạng tại chỗ.", "已开启生死斗法：败者可能当场陨落。"));
    }
  } else if (op.op === "shatter_sect") {
    impacts.push(uiText(lang, `Permanently dissolves sect ${targetId || "(unspecified)"} and turns its seat into a ruin.`, `Giải thể vĩnh viễn tông môn ${targetId || "(chưa chọn)"} và hóa tổng đàn thành phế tích.`, `永久覆灭宗门 ${targetId || "（未指定）"} 并将其总坛化为废墟。`));
    impacts.push(uiText(lang, "Displaced disciples scatter and vassals break free.", "Đệ tử tán loạn và các chư hầu tách độc lập.", "门下弟子四散，附庸宗门随之脱离。"));
    if (cooldownSec > 0) {
      impacts.push(uiText(lang, `Checkpoint cooldown active (${cooldownSec}s left) — rollback slot may not overwrite immediately.`, `Đang hồi điểm lưu (${cooldownSec}s) — điểm hồi quy có thể chưa ghi đè ngay.`, `检查点冷却中（剩余 ${cooldownSec} 秒）——可能无法立即生成新回溯点。`));
    }
  } else {
    impacts.push(uiText(lang, "This destructive decree alters world history immediately.", "Sắc lệnh phá hủy này sẽ thay đổi lịch sử đại lục ngay lập tức.", "此破坏性敕令将立即改写天下大势。"));
  }

  return (
    <div
      role="alert"
      data-testid="god-destructive-confirm-card"
      style={{
        padding: 8,
        borderRadius: 2,
        border: "1.5px solid var(--ttd-cinnabar)",
        backgroundColor: "var(--ttd-parchment-card)",
        color: "var(--ttd-ink-dark)",
        display: "flex",
        flexDirection: "column",
        gap: 5,
        fontSize: "var(--ttd-text-xs)",
      }}
    >
      <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
        <img src="/assets/icons/ui/badge_warn_brass.png" alt="" width={16} height={16} />
        <strong style={{ color: "var(--ttd-cinnabar)" }}>
          {uiText(lang, `Confirm ${op.en}?`, `Xác nhận ${op.vi}?`, `确认执行 ${op.zh}？`)}
        </strong>
      </div>
      {impacts.map((line, i) => (
        <div key={i} style={{ lineHeight: 1.35 }}>• {line}</div>
      ))}
      <div style={{ display: "flex", justifyContent: "flex-end", gap: 6, marginTop: 2 }}>
        <button type="button" className="ttd-wood-btn" autoFocus data-testid="btn-god-confirm-cancel" onClick={onCancel}>
          {uiText(lang, "Cancel", "Hủy", "取消")}
        </button>
        <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busyCmd} data-testid="btn-god-confirm-commit" onClick={onConfirm}>
          {uiText(lang, "Confirm Decree", "Xác Nhận Sắc Lệnh", "确认降下敕令")}
        </button>
      </div>
    </div>
  );
}

export interface GodModeRollbackConfirmProps {
  readonly lang: UiLang;
  readonly currentYear: number | null;
  readonly checkpointYear: number | null;
  readonly decreeLabel: string | null;
  readonly busyCmd: boolean;
  readonly onCancel: () => void;
  readonly onConfirm: () => void;
}

/** Cancel-first armed confirmation banner for Divine Rollback showing years lost. */
export function GodModeRollbackConfirm({
  lang,
  currentYear,
  checkpointYear,
  decreeLabel,
  busyCmd,
  onCancel,
  onConfirm,
}: GodModeRollbackConfirmProps) {
  const info = formatDivineRollbackConfirm(currentYear, checkpointYear, decreeLabel);
  return (
    <div
      style={{
        ...ERROR_NOTICE_STYLE,
        display: "flex",
        flexDirection: "column",
        gap: 6,
        fontSize: "var(--ttd-text-xs)",
      }}
      role="alert"
      data-testid="god-rollback-confirm"
      data-years-lost={info.yearsLost === null ? "" : String(info.yearsLost)}
    >
      <span>{uiText(lang, info.summaryEn, info.summaryVi, info.summaryZh)}</span>
      <div style={{ display: "flex", gap: 6, justifyContent: "flex-end" }}>
        <button type="button" className="ttd-wood-btn" disabled={busyCmd} data-testid="btn-god-rollback-cancel" onClick={onCancel}>
          {uiText(lang, "Cancel", "Hủy", "取消")}
        </button>
        <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busyCmd} data-testid="btn-god-rollback-confirm" onClick={onConfirm}>
          {uiText(lang, "Confirm Rollback", "Xác Nhận Hồi Quy", "确认回溯")}
        </button>
      </div>
    </div>
  );
}

export interface GodModeSeedsSectionProps {
  readonly lang: UiLang;
  readonly loading: boolean;
  readonly query: QueryErrorSource;
  readonly data: GodModeStateView | null;
  readonly busyCmd: boolean;
  readonly sandboxOn: boolean;
  readonly readTargetLive: () => string;
  readonly onRunSeed: (seedId: string) => void;
}

const GOD_TOKEN_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  secret_realm: ["Secret Realm", "Bí Cảnh", "秘境现世"],
  beast_tide: ["Beast Tide", "Thú Triều", "兽潮来袭"],
  demonic_incursion: ["Demonic Incursion", "Ma Tộc Xâm Lược", "魔道入侵"],
  grand_gathering: ["Grand Gathering", "Đại Hội Tu Tiên", "修仙盛会"],
  grand_auction: ["Grand Auction", "Đại Đấu Giá", "盛大拍卖"],
  sect_tournament: ["Sect Tournament", "Tông Môn Đại Tỷ", "宗门大比"],
  prodigy_wave: ["Prodigy Wave", "Làn Sóng Thiên Kiêu", "天骄井喷"],
  force_succession: ["Force Succession", "Ép Kế Vị", "强制更迭"],
  force_rebellion: ["Force Rebellion", "Ép Phản Loạn", "挑起叛乱"],
  set_vassal_loyalty: ["Set Vassal Loyalty", "Đặt Trung Thành Phiên Thuộc", "调整附庸忠诚"],
  standard: ["Standard", "Tiêu Chuẩn", "标准"],
  peaceful_dao: ["Peaceful Dao", "Thái Bình Đạo", "太平大道"],
  turbulent_jianghu: ["Turbulent Jianghu", "Giang Hồ Loạn Thế", "动荡江湖"],
  cataclysmic_chaos: ["Cataclysmic Chaos", "Đại Kiếp Hỗn Mang", "大劫混沌"],
  dao_lu: ["Dao Companion", "Đạo Lữ", "道侣"],
  ket_nghia: ["Sworn Kin", "Kết Nghĩa", "结义"],
  su_do: ["Master & Disciple", "Sư Đồ", "师徒"],
  feud: ["Feud", "Huyết Thù", "血仇"],
  enmity: ["Enmity", "Cừu Hận", "仇怨"],
  rival: ["Rival", "Đối Thủ", "宿敌"],
  friend: ["Friend", "Bằng Hữu", "好友"],
  clear: ["Clear Tie", "Xóa Quan Hệ", "清除羁绊"],
  blood_vendetta: ["Blood Vendetta", "Huyết Thù", "血海深仇"],
  forbidden_bond: ["Forbidden Bond", "Nghiệt Duyên", "禁忌之缘"],
  relic_scramble: ["Relic Scramble", "Tranh Đoạt Cổ Bảo", "古宝争夺"],
  mentor_betrayal: ["Mentor Betrayal", "Sư Đồ Phản Bội", "师徒反目"],
  prodigy_rivalry: ["Prodigy Rivalry", "Thiên Kiêu Tranh Phong", "天骄争锋"],
  sect_schism: ["Sect Schism", "Tông Môn Phân Liệt", "宗门分裂"],
  fallen_sect_revival: ["Fallen Sect Revival", "Phục Hưng Cố Tông", "旧宗复兴"],
  hermit_inheritance: ["Hermit Inheritance", "Truyền Thừa Ẩn Sĩ", "隐士传承"],
  war: ["War", "Chiến Tranh", "开战"],
  peace: ["Peace", "Hòa Bình", "媾和"],
  pact: ["Pact", "Minh Ước", "盟约"],
  truce: ["Truce", "Đình Chiến", "休战"],
};

/** Humanizes canonical snake_case God Mode token slugs for UI display while keeping wire values intact (`LP-04`). */
export function formatGodTokenLabel(token: string, lang: UiLang = "en"): string {
  const clean = token.trim();
  if (clean.length === 0) return "";
  if (clean.startsWith("set_relation:")) {
    const rel = clean.slice("set_relation:".length).trim().toLowerCase();
    const relEntry = GOD_TOKEN_LABELS[rel];
    const relLabel = relEntry !== undefined ? uiText(lang, relEntry[0], relEntry[1], relEntry[2]) : humanizeSlug(rel);
    return `${uiText(lang, "Set Relation", "Đặt Quan Hệ", "设置关系")}: ${relLabel}`;
  }
  const entry = GOD_TOKEN_LABELS[clean.toLowerCase()];
  if (entry !== undefined) return uiText(lang, entry[0], entry[1], entry[2]);
  return humanizeSlug(clean);
}

const TOKEN_SELECT_STYLE: CSSProperties = {
  flex: 1,
  minWidth: 0,
  height: 26,
  padding: "2px 8px",
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  color: "var(--ttd-bone)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
  cursor: "pointer",
  colorScheme: "dark",
};

const TOKEN_OPTION_STYLE: CSSProperties = {
  backgroundColor: "var(--ttd-lacquer-bg)",
  color: "var(--ttd-bone)",
};

/** Quick-token preset selector extracted from `GodModeDrawer.tsx`. */
export function GodModeTokenSelect({
  lang,
  activeTab,
  currentTab,
  value,
  onChange,
}: {
  readonly lang: UiLang;
  readonly activeTab: GodTabId;
  readonly currentTab: GodTabDef;
  readonly value: string;
  readonly onChange: (val: string) => void;
}) {
  if (!currentTab.ops.some((o) => o.tokenChoices !== undefined)) return null;
  return (
    <label style={{ display: "flex", alignItems: "center", gap: 5, width: "100%" }}>
      <span style={{ color: "var(--ttd-bone-muted)", fontSize: "var(--ttd-text-xs)", whiteSpace: "nowrap" }}>
        {uiText(lang, "Token:", "Mã:", "词条：")}
      </span>
      <select className="ttd-select ttd-wood-btn" style={TOKEN_SELECT_STYLE} value={value} data-testid="god-token-select" onChange={(ev) => onChange(ev.target.value)}>
        <option value="" style={TOKEN_OPTION_STYLE}>{uiText(lang, "— select token —", "— chọn mã —", "— 选择词条 —")}</option>
        {activeTab === "world" ? (
          <>
            <optgroup label={uiText(lang, "World Cycles", "Chu kỳ thế giới", "世界周期")} style={TOKEN_OPTION_STYLE}>
              {GOD_WORLD_CYCLE_IDS.map((tok) => (<option key={tok} value={tok} style={TOKEN_OPTION_STYLE}>{formatGodTokenLabel(tok, lang)}</option>))}
            </optgroup>
            <optgroup label={uiText(lang, "Sect Politics", "Chính trị tông môn", "宗门政治")} style={TOKEN_OPTION_STYLE}>
              {GOD_SECT_POLITICS_ACTIONS.map((tok) => (<option key={tok} value={tok} style={TOKEN_OPTION_STYLE}>{formatGodTokenLabel(tok, lang)}</option>))}
            </optgroup>
            <optgroup label={uiText(lang, "Sect Relations", "Quan hệ tông môn", "宗门外交关系")} style={TOKEN_OPTION_STYLE}>
              {GOD_SECT_RELATIONS.map((rel) => {
                const token = `set_relation:${rel}`;
                return (<option key={`rel-${rel}`} value={token} style={TOKEN_OPTION_STYLE}>{formatGodTokenLabel(token, lang)}</option>);
              })}
            </optgroup>
          </>
        ) : (
          currentTab.ops
            .flatMap((o) => o.tokenChoices ?? [])
            .filter((v, idx, arr) => arr.indexOf(v) === idx)
            .map((tok) => (<option key={tok} value={tok} style={TOKEN_OPTION_STYLE}>{formatGodTokenLabel(tok, lang)}</option>))
        )}
      </select>
    </label>
  );
}

/** Renders the 10 Story Seeds catalog cards with `Steps` count + per-seed Cancel-first confirm. */
export function GodModeSeedsSection({
  lang,
  loading,
  query,
  data,
  busyCmd,
  sandboxOn,
  readTargetLive,
  onRunSeed,
}: GodModeSeedsSectionProps) {
  const [armedSeedId, setArmedSeedId] = useState<string | null>(null);

  return (
    <section style={{ ...SECTION_STYLE, backgroundColor: "var(--ttd-parchment-card)", color: "var(--ttd-ink-dark)", borderColor: "var(--ttd-sepia-line)" }} data-testid="god-story-seeds-section">
      <h3 style={{ ...SECTION_TITLE_STYLE, fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/ui/medallion_drama_climax.png" alt="" width={16} height={16} />
          {uiText(lang, "Story Seeds (10)", "Hạt Giống Cốt Truyện (10)", "剧情种子 (10)")}
        </span>
        <span style={SUBTLE_LABEL_STYLE}>{data?.story_seeds.length ?? 0}</span>
      </h3>
      {loading && data === null && (
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading story seed catalog...", "Đang tải danh sách hạt giống...", "正在加载剧情种子...")}</div>
      )}
      <QueryErrorNotice query={query} lang={lang} />
      {data !== null && (
        <div style={LIST_STACK_STYLE}>
          {data.story_seeds.map((seed, idx) => {
            const locSeed = STORY_SEED_LOCALIZED[seed.seed_id];
            const seedTitle = locSeed !== undefined ? uiText(lang, locSeed[0], locSeed[1], locSeed[2]) : seed.title;
            const seedSummary = locSeed !== undefined ? uiText(lang, locSeed[3], locSeed[4], locSeed[5]) : seed.summary;
            const seedDisabled = busyCmd || !sandboxOn || (seed.requires_target && readTargetLive().length === 0);
            const steps = STORY_SEED_STEP_COUNTS[seed.seed_id] ?? 3;
            const isArmed = armedSeedId === seed.seed_id;
            return (
              <div key={seed.seed_id} style={{ display: "flex", flexDirection: "column", gap: 5, padding: 5, border: "1px solid var(--ttd-parchment-border)", borderRadius: 2, backgroundColor: "var(--ttd-parchment-base)" }}>
                <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
                  <div style={{ position: "relative", width: 42, height: 34, borderRadius: 2, overflow: "hidden", flexShrink: 0, border: "1px solid var(--ttd-sepia-line)" }}>
                    <img src={resolveStorySeedBanner(seed.seed_id)} alt="" style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }} />
                    <img src={resolveStorySeedIcon(seed.seed_id, idx)} alt="" width={14} height={14} style={{ position: "absolute", right: 2, bottom: 2, objectFit: "contain" }} />
                  </div>
                  <div style={{ minWidth: 0, flex: 1 }}>
                    <div style={{ display: "flex", alignItems: "center", gap: 4, flexWrap: "wrap" }}>
                      <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}>{seedTitle}</strong>
                      <span style={PILL_BADGE_STYLE}>{uiText(lang, `${steps} Steps`, `${steps} Bước`, `${steps} 步`)}</span>
                      {seed.requires_target && <span style={PILL_BADGE_STYLE}>{uiText(lang, "Target", "Mục tiêu", "目标")}</span>}
                    </div>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.25 }}>{seedSummary}</div>
                  </div>
                  {!isArmed && (
                    <button
                      type="button"
                      className={seedDisabled ? "ttd-wood-btn" : "ttd-btn-gold"}
                      disabled={seedDisabled}
                      data-testid={`story-seed-${seed.seed_id}`}
                      onClick={() => setArmedSeedId(seed.seed_id)}
                      style={{ padding: "3px 8px", fontSize: "var(--ttd-text-xs)" }}
                    >
                      {uiText(lang, "Seed", "Gieo", "播种")}
                    </button>
                  )}
                </div>
                {isArmed && (
                  <div data-testid={`story-seed-confirm-${seed.seed_id}`} style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, padding: "4px 6px", borderRadius: 2, border: "1px solid var(--ttd-cinnabar)", backgroundColor: "var(--ttd-parchment-card)", fontSize: "var(--ttd-text-xs)" }}>
                    <span>{uiText(lang, `Enact ${seedTitle} (${steps} steps)?`, `Gieo ${seedTitle} (${steps} bước)?`, `执行 ${seedTitle}（${steps} 步）？`)}</span>
                    <div style={{ display: "flex", gap: 4, flexShrink: 0 }}>
                      <button type="button" className="ttd-wood-btn" data-testid={`story-seed-cancel-${seed.seed_id}`} onClick={() => setArmedSeedId(null)}>
                        {uiText(lang, "Cancel", "Hủy", "取消")}
                      </button>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact ttd-btn-commit"
                        disabled={seedDisabled}
                        data-testid={`story-seed-commit-${seed.seed_id}`}
                        onClick={() => {
                          setArmedSeedId(null);
                          onRunSeed(seed.seed_id);
                        }}
                      >
                        {uiText(lang, "Confirm", "Xác nhận", "确认")}
                      </button>
                    </div>
                  </div>
                )}
              </div>
            );
          })}
        </div>
      )}
    </section>
  );
}
