/**
 * Pure mapper converting Rust `BuildPreflightDto` (`E7`/`E8`/`E9`/`E10`) into
 * localized `PreflightBadgeItem[]` for `<BuildPreflightStrip />` in EN/VI/ZH.
 */

import type { BuildPreflightDto } from "@ttd/bridge-types";
import type {
  PreflightBadgeItem,
  PreflightIconKind,
  PreflightTone,
  UiLang,
} from "../../components/index.js";
import { humanizeSlug, uiText } from "../../components/index.js";

export type PreflightSeverity = "error" | "warn" | "info" | "ok";

export function severityToTone(severity: PreflightSeverity): PreflightTone {
  return severity === "info" ? "neutral" : severity;
}

const ELEM_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  kim: ["Metal", "Kim", "金"],
  metal: ["Metal", "Kim", "金"],
  moc: ["Wood", "Mộc", "木"],
  wood: ["Wood", "Mộc", "木"],
  thuy: ["Water", "Thủy", "水"],
  water: ["Water", "Thủy", "水"],
  hoa: ["Fire", "Hỏa", "火"],
  fire: ["Fire", "Hỏa", "火"],
  tho: ["Earth", "Thổ", "土"],
  earth: ["Earth", "Thổ", "土"],
  loi: ["Thunder", "Lôi", "雷"],
  thunder: ["Thunder", "Lôi", "雷"],
  bang: ["Ice", "Băng", "冰"],
  ice: ["Ice", "Băng", "冰"],
  phong: ["Wind", "Phong", "风"],
  wind: ["Wind", "Phong", "风"],
  quang: ["Light", "Quang", "光"],
  light: ["Light", "Quang", "光"],
  am: ["Dark", "Ám", "暗"],
  dark: ["Dark", "Ám", "暗"],
  huyet: ["Blood", "Huyết", "血"],
  blood: ["Blood", "Huyết", "血"],
  hu_khong: ["Void", "Hư Không", "虚空"],
  void: ["Void", "Hư Không", "虚空"],
  hon_don: ["Chaos", "Hỗn Độn", "混沌"],
  chaos: ["Chaos", "Hỗn Độn", "混沌"],
};

function localizeElem(elemKey: string, fallbackElem: string, lang: UiLang): string {
  const entry =
    ELEM_LABELS[elemKey.trim().toLowerCase()] ?? ELEM_LABELS[fallbackElem.trim().toLowerCase()];
  if (entry !== undefined) {
    return uiText(lang, entry[0], entry[1], entry[2]);
  }
  return humanizeSlug(fallbackElem || elemKey);
}

function localizeClashReason(reason: string, group: string, lang: UiLang): string {
  switch (reason) {
    case "same_group":
      return uiText(
        lang,
        group.length > 0 ? `Shared stance group (${humanizeSlug(group)})` : "Shared stance group",
        group.length > 0 ? `Trùng nhóm thế (${humanizeSlug(group)})` : "Trùng nhóm thế",
        group.length > 0 ? `同属身法组（${humanizeSlug(group)}）` : "同属身法组",
      );
    case "stance_cap":
      return uiText(
        lang,
        "Exceeds 2 active stances cap",
        "Vượt quá giới hạn 2 thế cùng lúc",
        "超出同时生效 2 个身法的上限",
      );
    default:
      return uiText(
        lang,
        "Stances cannot coexist",
        "Hai thế không thể đồng tồn",
        "两门身法无法共存",
      );
  }
}

function makeBadge(
  id: string,
  severity: PreflightSeverity,
  icon: PreflightIconKind,
  label: string,
  detail?: string,
  targetKind?: string,
  targetSection?: string,
): PreflightBadgeItem {
  return {
    id,
    label,
    ...(detail !== undefined ? { detail } : {}),
    tone: severityToTone(severity),
    icon,
    ...(targetKind !== undefined ? { targetKind } : {}),
    ...(targetSection !== undefined ? { targetSection } : {}),
  };
}

/**
 * Maps a `BuildPreflightDto` from `CharacterView.preflight` into ordered, localized
 * `PreflightBadgeItem[]` with click drill-downs to `fight`, `dao_do`, `beasts`, or `inventory`.
 */
export function buildPreflightBadgeItems(
  preflight: BuildPreflightDto,
  lang: UiLang,
): PreflightBadgeItem[] {
  const items: PreflightBadgeItem[] = [];

  // 1. E8 Zero-offense critical error
  if (preflight.has_zero_offense) {
    items.push(
      makeBadge(
        "zero-offense",
        "error",
        "warn",
        uiText(lang, "No offensive arts", "Không có pháp thuật tấn công", "缺少攻伐术法"),
        uiText(
          lang,
          "Slot an attack art in Formation Board or cultivate an offensive manual.",
          "Khảm thuật tấn công trong Trận Đồ hoặc tu luyện công pháp công kích.",
          "请在阵盘装配攻伐术法或修炼攻击功法。",
        ),
        "fight",
        "formation",
      ),
    );
  }

  // 2. E7 only_tag stripped arts
  for (const s of preflight.stripped_arts.slice(0, 6)) {
    const artName = s.art_name.trim() || humanizeSlug(s.art_id);
    const src = s.source_name.trim() || "only_tag";
    const tag = s.only_tag.trim();
    items.push(
      makeBadge(
        `stripped-${s.art_id}`,
        "error",
        "strike",
        uiText(
          lang,
          `${artName} stripped`,
          `${artName} bị tước bỏ`,
          `${artName} 已被剥离`,
        ),
        uiText(
          lang,
          `Requires "${tag}" (${src})`,
          `Cần nhãn "${tag}" (${src})`,
          `需具「${tag}」标签（${src}）`,
        ),
        "dao_do",
      ),
    );
  }

  // 3. E8 root_has / root_lacks locked arts
  for (const lock of preflight.root_locked_arts.slice(0, 6)) {
    const artName = lock.art_name.trim() || humanizeSlug(lock.art_id);
    const elemLabel = localizeElem(lock.elem_key, lock.elem, lang);
    const forbids = lock.gate === "root_lacks";
    const label = forbids
      ? uiText(
          lang,
          `${artName} locked (forbids ${elemLabel})`,
          `${artName} bị khóa (kỵ linh căn ${elemLabel})`,
          `${artName} 已锁定（忌${elemLabel}灵根）`,
        )
      : uiText(
          lang,
          `${artName} locked (needs ${elemLabel})`,
          `${artName} bị khóa (cần linh căn ${elemLabel})`,
          `${artName} 已锁定（需${elemLabel}灵根）`,
        );
    const detail = forbids
      ? uiText(
          lang,
          `Current ${elemLabel} purity ${Math.round(lock.current)} > 0`,
          `Độ thuần ${elemLabel} hiện tại ${Math.round(lock.current)} > 0`,
          `当前${elemLabel}灵根纯度 ${Math.round(lock.current)} > 0`,
        )
      : uiText(
          lang,
          `Requires ${elemLabel} root purity > 0`,
          `Cần độ thuần linh căn ${elemLabel} > 0`,
          `需要${elemLabel}灵根纯度 > 0`,
        );
    items.push(
      makeBadge(`root-lock-${lock.art_id}`, "error", "lock", label, detail, "fight", "formation"),
    );
  }

  // 4. E9 phantom companion bonuses
  if (preflight.phantom_companion_sources.length > 0) {
    const count = preflight.phantom_companion_sources.length;
    const first = humanizeSlug(preflight.phantom_companion_sources[0] ?? "");
    items.push(
      makeBadge(
        "phantom-companions",
        "error",
        "warn",
        uiText(
          lang,
          "No active beast or summon",
          "Chưa có linh thú hoặc triệu hồi",
          "缺少出战灵兽或召唤物",
        ),
        uiText(
          lang,
          `${count} companion bonus(es) inactive (${first})`,
          `${count} bổ trợ linh thú không kích hoạt (${first})`,
          `${count} 项灵兽加成未生效（${first}）`,
        ),
        "beasts",
      ),
    );
  }

  // 5. E9 dead healing investment
  if (preflight.dead_healing) {
    items.push(
      makeBadge(
        "dead-healing",
        "error",
        "warn",
        uiText(lang, "Unused healing bonus", "Bổ trợ hồi phục bị thừa", "疗伤加成未生效"),
        uiText(
          lang,
          "No active heal art or heal effect in loadout.",
          "Không có pháp thuật hoặc hiệu ứng hồi phục nào đang kích hoạt.",
          "当前配置中没有生效的疗伤术法或效果。",
        ),
        "inventory",
      ),
    );
  }

  // 6. E7 keystone stat overrides / taxes
  for (const [idx, summary] of preflight.stat_override_summaries.slice(0, 4).entries()) {
    const isZeroed = summary.includes("-> 0") || summary.includes("→ 0");
    items.push(
      makeBadge(
        `stat-override-${idx}`,
        isZeroed ? "error" : "warn",
        "warn",
        summary,
        uiText(
          lang,
          "Keystone or combat effect override active.",
          "Đang áp dụng ghi đè từ kỳ quyết hoặc hiệu ứng chiến đấu.",
          "关键命格或斗法效果正在覆盖此属性。",
        ),
        "dao_do",
      ),
    );
  }

  // 7. E10 stance clashes
  for (const [idx, clash] of preflight.stance_clashes.slice(0, 4).entries()) {
    const na = clash.name_a.trim() || humanizeSlug(clash.art_a);
    const nb = clash.name_b.trim() || humanizeSlug(clash.art_b);
    items.push(
      makeBadge(
        `stance-clash-${idx}`,
        "warn",
        "warn",
        uiText(
          lang,
          `Stance clash: ${na} × ${nb}`,
          `Xung khắc thế: ${na} × ${nb}`,
          `身法冲突：${na} × ${nb}`,
        ),
        localizeClashReason(clash.reason, clash.group, lang),
        "fight",
        "formation",
      ),
    );
  }

  // 8. E10 clock-window / sequence-breaker conflicts
  for (const [idx, clockSummary] of preflight.clock_conflict_summaries.slice(0, 4).entries()) {
    items.push(
      makeBadge(
        `clock-conflict-${idx}`,
        "warn",
        "warn",
        uiText(
          lang,
          `Timing conflict: ${clockSummary}`,
          `Xung khắc nhịp: ${clockSummary}`,
          `节拍冲突：${clockSummary}`,
        ),
        uiText(
          lang,
          "Cooldown or casting order disrupts this sequence.",
          "Hồi chiêu hoặc thứ tự thi triển làm đứt nhịp chuỗi thuật này.",
          "冷却时间或施放顺序会打断此连招节拍。",
        ),
        "fight",
        "formation",
      ),
    );
  }

  // 9. E9 inactive scoped modifiers
  const inactiveScoped = preflight.scoped_matches.filter((m) => m.inactive);
  for (const [idx, sc] of inactiveScoped.slice(0, 4).entries()) {
    const srcName = sc.source_name.trim() || humanizeSlug(sc.source_id);
    const scopeList = sc.scope.join(lang === "zh_CN" ? "、" : ", ");
    const targetKind = sc.source_id.startsWith("tree:")
      ? "dao_do"
      : /^i\d+$/i.test(sc.source_id)
        ? "inventory"
        : "fight";
    const targetSection = targetKind === "fight" ? "formation" : undefined;
    items.push(
      makeBadge(
        `scoped-inactive-${idx}`,
        "warn",
        "warn",
        uiText(
          lang,
          `${srcName} matches 0 arts`,
          `${srcName} khớp 0 pháp thuật`,
          `${srcName} 匹配 0 门术法`,
        ),
        uiText(
          lang,
          `Scope [${scopeList}] (${humanizeSlug(sc.stat)})`,
          `Phạm vi [${scopeList}] (${humanizeSlug(sc.stat)})`,
          `范围 [${scopeList}]（${humanizeSlug(sc.stat)}）`,
        ),
        targetKind,
        targetSection,
      ),
    );
  }

  // 10. E10 positive dual-stance coexistence badges
  for (const [idx, pairLabel] of preflight.coexisting_stance_labels.slice(0, 3).entries()) {
    items.push(
      makeBadge(
        `coexist-stance-${idx}`,
        "ok",
        "ok",
        uiText(
          lang,
          `Dual stance: ${pairLabel}`,
          `Song thế: ${pairLabel}`,
          `双势共存：${pairLabel}`,
        ),
        uiText(
          lang,
          "Both stances coexist simultaneously.",
          "Hai thế trận có thể kích hoạt song song.",
          "两门身法可同时生效。",
        ),
        "fight",
        "formation",
      ),
    );
  }

  // 11. Clean build positive badge OR compact active-arts info badge
  if (preflight.is_clean && preflight.active_art_count > 0) {
    items.push(
      makeBadge(
        "all-clear",
        "ok",
        "ok",
        uiText(
          lang,
          `All clear · ${preflight.active_art_ratio} arts`,
          `Đều ổn · ${preflight.active_art_ratio} pháp thuật`,
          `全部就绪 · ${preflight.active_art_ratio} 术法`,
        ),
        uiText(
          lang,
          "All slotted arts, roots, and scoped modifiers are active.",
          "Mọi pháp thuật, linh căn và bổ trợ điều kiện đều đang kích hoạt.",
          "全部术法、灵根与限定词条均已生效。",
        ),
      ),
    );
  } else if (!preflight.is_clean && preflight.total_art_count > 0) {
    items.push(
      makeBadge(
        "active-arts-ratio",
        "info",
        "ok",
        uiText(
          lang,
          `Active arts ${preflight.active_art_ratio}`,
          `Pháp thuật hiệu lực ${preflight.active_art_ratio}`,
          `生效术法 ${preflight.active_art_ratio}`,
        ),
        uiText(
          lang,
          "Review formation loadout to resolve warnings.",
          "Kiểm tra Trận Đồ để xử lý các cảnh báo.",
          "请查看阵盘配置以解决提示问题。",
        ),
        "fight",
        "formation",
      ),
    );
  }

  return items;
}
