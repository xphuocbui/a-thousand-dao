/**
 * Pure readers for the authoritative `SectView` contract fields (`T-066`):
 * - `SectJoinEligibilityDto` reason codes -> localized, player-facing join reasons
 * - Stipend, treasury co-pay, and leader rating resolution (server values only, never re-derived)
 * - `W4` banner pills (hegemony, access, leader Elo, works, stipend, weariness)
 * - Outsider diplomacy summary (counts + notable relations)
 */

import type { SectJoinEligibilityDto, SectView, SectWarDto } from "@ttd/bridge-types";
import { formatLt, formatNum, formatRealm, type UiLang } from "../../components/index.js";
import { trSect } from "./sect_helpers.js";

export interface SectJoinReasonContext {
  readonly sectName: string;
  readonly playerSectName: string | null;
  readonly playerStanding: number | null;
  readonly recruitLine: number;
}

/** Localizes one `SectJoinEligibilityDto.reasons[]` code; unknown codes fall back to a generic refusal. */
export function formatJoinReason(code: string, ctx: SectJoinReasonContext, lang: UiLang): string {
  const have = formatNum(ctx.playerStanding ?? 0, 0);
  const need = formatNum(ctx.recruitLine, 0);
  switch (code) {
    case "invalid_member":
      return trSect(lang, "Only a living cultivator can join a sect.", "Chỉ tu sĩ còn sống mới có thể nhập tông.", "唯有在世修士方可拜入宗门。");
    case "sect_inactive":
      return trSect(lang, `${ctx.sectName} has fallen and takes no disciples.`, `${ctx.sectName} đã suy vong, không còn thu nhận đệ tử.`, `${ctx.sectName}已然覆灭，不再收徒。`);
    case "already_in_sect":
      return ctx.playerSectName !== null
        ? trSect(lang, `Leave ${ctx.playerSectName} before joining another sect.`, `Hãy rời ${ctx.playerSectName} trước khi nhập tông môn khác.`, `须先离开${ctx.playerSectName}，方可另投他宗。`)
        : trSect(lang, "Leave your current sect before joining another.", "Hãy rời tông môn hiện tại trước khi nhập tông môn khác.", "须先离开现有宗门，方可另投他宗。");
    case "realm":
      return trSect(lang, "Your realm is below this sect's entry floor.", "Cảnh giới của bạn chưa đạt mức nhập tông.", "你的境界未达此宗入门门槛。");
    case "expelled":
      return trSect(lang, "You were expelled. Atone at its seat or a branch hall first.", "Bạn đã bị trục xuất. Hãy chuộc tội tại sơn môn hoặc phân đường trước.", "你已被逐出此宗，须先于总坛或分堂赎罪。");
    case "hostile":
      return trSect(lang, `The sect is hostile to you (standing ${have}).`, `Tông môn đang thù địch với bạn (uy tín ${have}).`, `此宗视你为敌（声望 ${have}）。`);
    case "standing":
      return trSect(lang, `Standing ${have} is below its recruit line of ${need}.`, `Uy tín ${have} thấp hơn ngưỡng thu nhận ${need}.`, `声望 ${have} 低于收徒线 ${need}。`);
    case "wrong_location":
      return trSect(lang, "Travel to its seat or a branch hall to join.", "Hãy đến sơn môn hoặc phân đường để gia nhập.", "须前往宗门总坛或分堂方可拜入。");
    case "admission_root":
      return trSect(lang, "Your spiritual root does not meet its admission rule.", "Linh căn của bạn chưa đạt tiêu chuẩn nhập tông.", "你的灵根不合此宗入门要求。");
    default:
      return trSect(lang, "This sect will not take you right now.", "Tông môn hiện chưa thu nhận bạn.", "此宗暂不收你入门。");
  }
}

export interface SectJoinGate {
  readonly canJoin: boolean;
  readonly reasons: ReadonlyArray<{ readonly code: string; readonly text: string }>;
}

/** Resolves the server join verdict for one sect. Missing eligibility never enables the button. */
export function resolveJoinGate(
  sect: Pick<SectView, "name" | "player_standing"> & { readonly join_eligibility?: SectJoinEligibilityDto | null },
  playerSectName: string | null,
  lang: UiLang,
): SectJoinGate {
  const elig = sect.join_eligibility ?? null;
  if (elig === null) {
    return {
      canJoin: false,
      reasons: [{ code: "unknown", text: trSect(lang, "Joining is not available right now.", "Hiện chưa thể gia nhập.", "目前无法拜入。") }],
    };
  }
  if (elig.can_join) return { canJoin: true, reasons: [] };
  const ctx: SectJoinReasonContext = {
    sectName: sect.name,
    playerSectName,
    playerStanding: sect.player_standing ?? null,
    recruitLine: elig.recruit_line,
  };
  const codes = elig.reasons.length > 0 ? elig.reasons : ["unknown"];
  return { canJoin: false, reasons: codes.map((code) => ({ code, text: formatJoinReason(code, ctx, lang) })) };
}

export type SectAccessStatus = "open" | "closed" | "hostile" | "expelled" | "fallen";

/** Narrows the wire `access_status`; null when the server did not send a known value. */
export function parseAccessStatus(raw: string | null | undefined): SectAccessStatus | null {
  return raw === "open" || raw === "closed" || raw === "hostile" || raw === "expelled" || raw === "fallen" ? raw : null;
}

export type SectPillTone = "good" | "warn" | "bad" | "neutral";

export interface SectBannerPill {
  readonly id: "hegemony" | "access" | "leader" | "works" | "stipend" | "wars";
  readonly tone: SectPillTone;
  readonly label: string;
  readonly title: string;
  readonly body: string;
}

function accessPill(status: SectAccessStatus, openness: number | null, lang: UiLang): SectBannerPill {
  const dial = openness !== null
    ? trSect(lang, ` Openness ${openness} of 4.`, ` Độ cởi mở ${openness} / 4.`, `开放度 ${openness} / 4。`)
    : "";
  const title = trSect(lang, "Access", "Ra Vào", "准入");
  const table: Readonly<Record<SectAccessStatus, readonly [SectPillTone, string, string]>> = {
    open: ["good", trSect(lang, "Open to you", "Mở cửa với bạn", "对你开放"), trSect(lang, "You may use its halls and trade here.", "Bạn có thể dùng đường khẩu và giao thương tại đây.", "你可使用其堂口并在此交易。")],
    closed: ["warn", trSect(lang, "Closed to outsiders", "Đóng cửa với người ngoài", "谢绝外人"), trSect(lang, "This sect keeps its halls to its own members.", "Tông môn chỉ mở đường khẩu cho đệ tử của mình.", "此宗堂口仅供本宗弟子使用。")],
    hostile: ["bad", trSect(lang, "Hostile to you", "Thù địch với bạn", "与你为敌"), trSect(lang, "Your standing is too low for this sect to deal with you.", "Uy tín của bạn quá thấp để tông môn giao thiệp.", "你的声望过低，此宗拒绝往来。")],
    expelled: ["bad", trSect(lang, "You were expelled", "Bạn đã bị trục xuất", "你已被逐出"), trSect(lang, "Atone at its seat or a branch hall to be let back in.", "Hãy chuộc tội tại sơn môn hoặc phân đường để được quay lại.", "须于总坛或分堂赎罪，方可重返。")],
    fallen: ["bad", trSect(lang, "Fallen", "Đã suy vong", "已覆灭"), trSect(lang, "This sect no longer stands.", "Tông môn này không còn tồn tại.", "此宗已不复存在。")],
  };
  const [tone, label, body] = table[status];
  return { id: "access", tone, label, title, body: body + dial };
}

/** Builds the `W4` hero banner pills from live `SectView` fields. Absent server data yields no pill. */
export function buildSectBannerPills(data: SectView, lang: UiLang): readonly SectBannerPill[] {
  const pills: SectBannerPill[] = [];
  pills.push(
    data.hegemony_rank > 0
      ? {
          id: "hegemony",
          tone: data.hegemony_rank <= 3 ? "good" : "neutral",
          label: trSect(lang, `Hegemony #${data.hegemony_rank}`, `Bá quyền #${data.hegemony_rank}`, `霸权第 ${data.hegemony_rank}`),
          title: trSect(lang, "Hegemony Rank", "Thứ Hạng Bá Quyền", "霸权排名"),
          body: trSect(lang, "Its place among all sects by land, wealth and strength.", "Vị trí giữa các tông môn theo lãnh địa, tài lực và thực lực.", "以疆域、财力与战力综合计算的天下排名。"),
        }
      : {
          id: "hegemony",
          tone: "neutral",
          label: trSect(lang, "Unranked", "Chưa xếp hạng", "未入榜"),
          title: trSect(lang, "Hegemony Rank", "Thứ Hạng Bá Quyền", "霸权排名"),
          body: trSect(lang, "This sect holds no place in the hegemony ranking.", "Tông môn này chưa có tên trong bảng bá quyền.", "此宗尚未列入霸权榜。"),
        },
  );

  const access = parseAccessStatus(data.access_status);
  if (access !== null) pills.push(accessPill(access, data.openness_dial ?? null, lang));

  const elo = data.leader_raw_elo ?? null;
  if (elo !== null) {
    const power = data.leader_rating ?? null;
    const realm = data.leader_realm_index ?? null;
    const realmText = realm !== null ? `${formatRealm(realm, lang)} · ` : "";
    pills.push({
      id: "leader",
      tone: "neutral",
      label: trSect(lang, `Head Elo ${formatNum(elo, 0)}`, `Elo Tông Chủ ${formatNum(elo, 0)}`, `宗主战绩 ${formatNum(elo, 0)}`),
      title: trSect(lang, "Sect Head's Strength", "Thực Lực Tông Chủ", "宗主实力"),
      body: power !== null
        ? trSect(lang, `${realmText}power ${formatNum(power, 0)}, from last season's rated fights.`, `${realmText}chiến lực ${formatNum(power, 0)}, theo các trận xếp hạng mùa trước.`, `${realmText}战力 ${formatNum(power, 0)}，依上季评级战计算。`)
        : trSect(lang, `${realmText}from last season's rated fights.`, `${realmText}theo các trận xếp hạng mùa trước.`, `${realmText}依上季评级战计算。`),
    });
  }

  // The server lists every finished building too; only works that still owe stones can be funded.
  const owing = data.works.filter((w) => w.due_lt > 0);
  if (owing.length > 0) {
    const funded = owing.filter((w) => w.saved_lt >= w.due_lt).length;
    const saved = owing.reduce((acc, w) => acc + w.saved_lt, 0);
    const due = owing.reduce((acc, w) => acc + w.due_lt, 0);
    pills.push({
      id: "works",
      tone: funded === owing.length ? "good" : "neutral",
      label: trSect(lang, `Works ${funded}/${owing.length} funded`, `Công trình ${funded}/${owing.length} đủ vốn`, `营造 ${funded}/${owing.length} 已筹足`),
      title: trSect(lang, "Sect Works", "Công Trình Tông Môn", "宗门营造"),
      body: trSect(lang, `${formatLt(saved, lang)} saved of ${formatLt(due, lang)} due. See Treasury & Works.`, `Đã góp ${formatLt(saved, lang)} trên ${formatLt(due, lang)}. Xem Quốc khố & Công trình.`, `已筹 ${formatLt(saved, lang)}，共需 ${formatLt(due, lang)}。详见国库与营造。`),
    });
  }

  const stipend = resolveServerStipend(data);
  if (data.player_is_member && stipend !== null) {
    pills.push({
      id: "stipend",
      tone: stipend.yearlyLt > 0 ? "good" : "neutral",
      label: trSect(lang, `Stipend ${formatLt(stipend.yearlyLt, lang)}/yr`, `Bổng lộc ${formatLt(stipend.yearlyLt, lang)}/năm`, `岁俸 ${formatLt(stipend.yearlyLt, lang)}/年`),
      title: trSect(lang, "Your Yearly Stipend", "Bổng Lộc Hằng Năm Của Bạn", "你的岁俸"),
      body: trSect(lang, `Plus ${formatNum(stipend.yearlyCp, 0)} contribution a year, at rank multiplier ×${stipend.rankMult.toFixed(2)}.`, `Thêm ${formatNum(stipend.yearlyCp, 0)} cống hiến mỗi năm, hệ số chức vị ×${stipend.rankMult.toFixed(2)}.`, `另得每年 ${formatNum(stipend.yearlyCp, 0)} 贡献，职阶倍率 ×${stipend.rankMult.toFixed(2)}。`),
    });
  }

  const wars = data.diplomacy.filter((d) => d.status.toLowerCase() === "war");
  if (wars.length > 0) {
    const names = wars.slice(0, 4).map((w) => w.sect_name).join(", ");
    const more = wars.length > 4 ? ` +${wars.length - 4}` : "";
    const weariness = typeof data.war_weariness === "number" ? formatNum(data.war_weariness, 0) : null;
    pills.push({
      id: "wars",
      tone: "bad",
      label: wars.length === 1
        ? trSect(lang, "At war", "Đang giao chiến", "交战中")
        : trSect(lang, `At war with ${wars.length}`, `Giao chiến với ${wars.length} tông`, `与 ${wars.length} 宗交战`),
      title: trSect(lang, "Active Wars", "Chiến Sự Đang Diễn Ra", "进行中的战事"),
      body: `${names}${more}${weariness !== null ? trSect(lang, `. War weariness ${weariness}%.`, `. Mệt mỏi chiến sự ${weariness}%.`, `。厌战度 ${weariness}%。`) : ""}`,
    });
  }
  return pills;
}

export interface SectStipend {
  readonly yearlyLt: number;
  readonly yearlyCp: number;
  readonly rankMult: number;
}

/** Reads the server stipend as one unit; null when any part is absent, so callers never mix in guesses. */
export function resolveServerStipend(data: {
  readonly yearly_stipend_lt?: number;
  readonly yearly_stipend_cp?: number;
  readonly stipend_rank_mult?: number;
}): SectStipend | null {
  const { yearly_stipend_lt: lt, yearly_stipend_cp: cp, stipend_rank_mult: mult } = data;
  if (lt === undefined || cp === undefined || mult === undefined) return null;
  return { yearlyLt: lt, yearlyCp: cp, rankMult: mult };
}

/** True only when the toggle is on and the server says this sect's treasury may co-pay now. */
export function isCopayActive(toggle: boolean, data: { readonly treasury_copay_eligible?: boolean }): boolean {
  return toggle && data.treasury_copay_eligible === true;
}

export type OutsiderRelationKind = "war" | "ally" | "vassal" | "truce" | "rival" | "neutral";

/** Groups one relation for the read-only summary. A vassal at war still counts as a war. */
export function classifyRelation(rel: Pick<SectWarDto, "status" | "is_vassal">): OutsiderRelationKind {
  const st = rel.status.toLowerCase();
  if (st === "war") return "war";
  if (rel.is_vassal || st === "vassal" || st === "tributary") return "vassal";
  if (st === "ally" || st === "allied" || st === "pact") return "ally";
  if (st === "truce") return "truce";
  if (st === "rival" || st === "hostile") return "rival";
  return "neutral";
}

export interface OutsiderDiplomacySummary {
  readonly counts: Readonly<Record<OutsiderRelationKind, number>>;
  /** Every non-neutral relation, wars first. */
  readonly notable: readonly SectWarDto[];
}

const RELATION_ORDER: readonly OutsiderRelationKind[] = ["war", "truce", "ally", "vassal", "rival", "neutral"];

/** Collapses a sect's relation list into counts plus the relations that matter to an onlooker. */
export function summarizeOutsiderDiplomacy(diplomacy: readonly SectWarDto[]): OutsiderDiplomacySummary {
  const counts: Record<OutsiderRelationKind, number> = { war: 0, ally: 0, vassal: 0, truce: 0, rival: 0, neutral: 0 };
  for (const rel of diplomacy) counts[classifyRelation(rel)] += 1;
  const notable = diplomacy
    .filter((rel) => classifyRelation(rel) !== "neutral")
    .sort((a, b) => {
      const byKind = RELATION_ORDER.indexOf(classifyRelation(a)) - RELATION_ORDER.indexOf(classifyRelation(b));
      return byKind !== 0 ? byKind : Math.abs(b.relation_score) - Math.abs(a.relation_score);
    });
  return { counts, notable };
}

/** Localized plain-word label for a grouped relation. */
export function relationLabel(kind: OutsiderRelationKind, lang: UiLang): string {
  switch (kind) {
    case "war": return trSect(lang, "At war", "Giao chiến", "交战");
    case "ally": return trSect(lang, "Allied", "Đồng minh", "同盟");
    case "vassal": return trSect(lang, "Vassal", "Phụ thuộc", "附庸");
    case "truce": return trSect(lang, "Truce", "Hưu chiến", "停战");
    case "rival": return trSect(lang, "Rival", "Đối địch", "敌对");
    default: return trSect(lang, "Neutral", "Trung lập", "中立");
  }
}
