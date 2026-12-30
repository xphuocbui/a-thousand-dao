/**
 * Reads the server's `AchievementEligibilityDto` into the three achievement tracks and the facts of the
 * current run (`T-087`, v1 `codex_window.gd:_build_eligibility_banner`). Nothing here decides eligibility:
 * a track is open, blocked or unknown exactly as the host reports it.
 */

import type { AchievementEligibilityDto } from "@ttd/bridge-types";
import { humanizeSlug, uiText, type UiLang } from "../../components/index.js";

export type EligibilityTrackId = "normal" | "one_life" | "tribulation";
export type EligibilityStatus = "eligible" | "blocked" | "unknown";

export interface EligibilityTrack {
  readonly id: EligibilityTrackId;
  readonly label: string;
  readonly status: EligibilityStatus;
  /** Why the track is blocked; empty when it is open. */
  readonly reasons: readonly string[];
}

export interface EligibilityFact {
  readonly id: "mode" | "birth" | "god_mode" | "one_life" | "tribulation";
  readonly label: string;
  readonly tone: "good" | "bad" | "plain";
}

export interface EligibilityModel {
  readonly tracks: readonly EligibilityTrack[];
  readonly facts: readonly EligibilityFact[];
}

export interface EligibilitySource {
  readonly eligibility?: AchievementEligibilityDto | null | undefined;
  readonly eligibility_ok?: boolean | null | undefined;
  readonly eligibility_reasons?: readonly string[] | null | undefined;
}

type Copy = readonly [en: string, vi: string, zh: string];

const pick = (lang: UiLang, [en, vi, zh]: Copy): string => uiText(lang, en, vi, zh);

const TRACK_LABELS: Readonly<Record<EligibilityTrackId, Copy>> = {
  normal: ["Normal", "Thường", "普通"],
  one_life: ["One Life", "Nhất Sinh", "一生"],
  tribulation: ["Tribulation", "Thiên Kiếp", "天劫"],
};

const MODE_LABELS: Readonly<Record<string, Copy>> = {
  mortal: ["Mortal", "Phàm Nhân", "凡人"],
  continue: ["Continue", "Luân Hồi", "续世"],
  one_life: ["One Life", "Nhất Sinh", "一生"],
  observer: ["Observer", "Quan Sát", "观想"],
  sandbox: ["Sandbox", "Thiên Đạo", "沙盒"],
};

/** Reason codes emitted by `codex_achievement_eligibility_dto` (`lifecycle_extra.rs`). */
const REASONS: Readonly<Record<string, Copy>> = {
  no_active_life: [
    "No active life in progress. Start a Fated life to earn achievements.",
    "Chưa có kiếp đang chơi. Hãy bắt đầu kiếp Thiên Định để nhận thành tựu.",
    "当前没有进行中的人生。开始天定人生方可获得成就。",
  ],
  custom_birth_mode: [
    "Self-made (Tự Định) life: achievements are disabled.",
    "Kiếp Tự Định: không ghi nhận thành tựu.",
    "自定人生：不计成就。",
  ],
  cheated: [
    "Debug tools or console overrides were used in this playthrough: achievements are disabled.",
    "Đã dùng lệnh gỡ lỗi hoặc ghi đè thông số trong lượt chơi này: tắt thành tựu.",
    "本周目使用过调试工具或控制台覆写：成就已停用。",
  ],
  sandbox_latched: [
    "God Mode has altered this world: achievements are disabled for good.",
    "Thế giới này đã bị Thiên Đạo can thiệp: thành tựu bị tắt vĩnh viễn.",
    "此世界已被天道模式改写：成就永久停用。",
  ],
  mode_observer: [
    "Observer mode: nobody is living this life, so no achievement can be earned.",
    "Chế độ Quan Sát: không có ai đang sống kiếp này nên không thể nhận thành tựu.",
    "观想模式：无人亲历此生，无法获得成就。",
  ],
  mode_sandbox: [
    "Sandbox mode: achievements are disabled.",
    "Chế độ Thiên Đạo: tắt thành tựu.",
    "沙盒模式：成就已停用。",
  ],
  continue_mode: [
    "Continue mode playthrough: One Life prestige achievements are unavailable.",
    "Chế độ Luân Hồi: không mở thành tựu vinh dự Nhất Sinh.",
    "续世模式：无法获得一生专属成就。",
  ],
  death_reloaded: [
    "One Life save was reloaded after a prior death: One Life prestige achievements are blocked.",
    "Bản lưu Nhất Sinh đã được tải lại sau khi tử vong: khóa thành tựu vinh dự Nhất Sinh.",
    "一生存档在死亡后被重新载入：一生专属成就已封锁。",
  ],
  missing_playthrough_id: [
    "Missing playthrough identifier: One Life prestige achievements are blocked.",
    "Thiếu mã định danh lượt chơi: khóa thành tựu vinh dự Nhất Sinh.",
    "缺少周目标识：一生专属成就已封锁。",
  ],
  tribulation_off: [
    "Heavenly Tribulation is OFF: Tribulation and One Life Deity Transformation achievements are blocked.",
    "Thiên Kiếp đang TẮT: khóa thành tựu Thiên Kiếp và Hóa Thần Nhất Sinh.",
    "天劫已关闭：天劫成就与一生化神成就已封锁。",
  ],
};

/** Reasons that close one track only; every other reason closes the whole life. */
const TRACK_ONLY_REASONS: Readonly<Record<string, EligibilityTrackId>> = {
  continue_mode: "one_life",
  death_reloaded: "one_life",
  missing_playthrough_id: "one_life",
  tribulation_off: "tribulation",
};

/** Localized playthrough mode; an unlisted slug from a newer host is shown readable, never dropped. */
export function formatPlaythroughMode(slug: string, lang: UiLang): string {
  const clean = slug.trim().toLowerCase();
  const copy = MODE_LABELS[clean];
  if (copy !== undefined) return pick(lang, copy);
  return clean.length > 0 ? humanizeSlug(clean) : uiText(lang, "None", "Chưa có", "无");
}

/** Localized reason; hosts may also send ready-made prose, which passes through unchanged. */
export function formatEligibilityReason(code: string, lang: UiLang): string {
  const copy = REASONS[code.trim()];
  return copy !== undefined ? pick(lang, copy) : humanizeSlug(code);
}

function trackReasons(id: EligibilityTrackId, codes: readonly string[], mode: string | null, lang: UiLang): readonly string[] {
  const own = codes.filter((code) => (TRACK_ONLY_REASONS[code] ?? id) === id);
  if (own.length > 0) return own.map((code) => formatEligibilityReason(code, lang));
  // The host sends no code for a run that was simply never started in One Life mode.
  if (id === "one_life" && mode !== null && mode !== "one_life") {
    const name = formatPlaythroughMode(mode, lang);
    return [uiText(lang, `Needs a One Life playthrough; this one is ${name}.`, `Cần lượt chơi Nhất Sinh; lượt này là ${name}.`, `需要一生模式；当前为${name}。`)];
  }
  return [];
}

function buildFacts(dto: AchievementEligibilityDto, lang: UiLang): readonly EligibilityFact[] {
  const facts: EligibilityFact[] = [{
    id: "mode", tone: "plain",
    label: `${uiText(lang, "Mode", "Chế độ", "模式")}: ${formatPlaythroughMode(dto.playthrough_mode, lang)}`,
  }];
  if (dto.birth_mode === "thien_dinh") facts.push({ id: "birth", tone: "good", label: uiText(lang, "Fated (Thiên Định)", "Thiên Định", "天定") });
  else if (dto.birth_mode.length > 0) facts.push({ id: "birth", tone: "bad", label: uiText(lang, "Self-made (Tự Định)", "Tự Định", "自定") });
  if (dto.reasons.includes("sandbox_latched")) facts.push({ id: "god_mode", tone: "bad", label: uiText(lang, "God Mode used", "Đã dùng Thiên Đạo", "已用天道模式") });
  else if (dto.cheated) facts.push({ id: "god_mode", tone: "bad", label: uiText(lang, "Debug tools used", "Đã dùng lệnh gỡ lỗi", "已用调试工具") });
  if (dto.death_reloaded) facts.push({ id: "one_life", tone: "bad", label: uiText(lang, "Reloaded after death", "Đã tải lại sau khi chết", "死后读档") });
  facts.push(dto.tribulation_enabled
    ? { id: "tribulation", tone: "good", label: uiText(lang, "Tribulation ON", "Thiên Kiếp BẬT", "天劫开启") }
    : { id: "tribulation", tone: "bad", label: uiText(lang, "Tribulation OFF", "Thiên Kiếp TẮT", "天劫关闭") });
  return facts;
}

/**
 * Builds the eligibility panel. Without the typed DTO only `eligibility_ok` (the Normal track) is known, and
 * the other two tracks say so instead of guessing.
 */
export function buildEligibilityModel(source: EligibilitySource, lang: UiLang): EligibilityModel {
  const dto = source.eligibility ?? null;
  const flat = source.eligibility_ok ?? null;
  const codes = dto?.reasons ?? source.eligibility_reasons ?? [];
  const mode = dto?.playthrough_mode ?? null;
  const track = (id: EligibilityTrackId, open: boolean | null): EligibilityTrack => ({
    id,
    label: pick(lang, TRACK_LABELS[id]),
    status: open === null ? "unknown" : open ? "eligible" : "blocked",
    reasons: open === false ? trackReasons(id, codes, mode, lang) : [],
  });
  return {
    tracks: [
      track("normal", dto?.can_earn_normal ?? flat),
      track("one_life", dto?.can_earn_one_life ?? null),
      track("tribulation", dto?.can_earn_tribulation ?? null),
    ],
    facts: dto === null ? [] : buildFacts(dto, lang),
  };
}

/** Spirit-root tiers (`1..=5`) with which Deity Transformation was reached, exactly as recorded. */
export function normalizeRootTiers(tiers: readonly number[] | null | undefined): readonly number[] {
  return [...new Set(tiers ?? [])].filter((t) => Number.isInteger(t) && t >= 1 && t <= 5).sort((a, b) => a - b);
}
