/**
 * Pure mapper converting Rust `BuildPreflightDto` (`E7`/`E8`/`E9`/`E10`) into
 * localized `PreflightBadgeItem[]` for `<BuildPreflightStrip />` in EN/VI/ZH.
 */

import type { BuildPreflightDto, PreflightScopedMatchDto } from "@ttd/bridge-types";
import type { PreflightBadgeItem } from "../../components/BuildPreflightStrip.js";
import type { UiLang } from "../../components/index.js";
import { humanizeSlug, uiText } from "../../components/index.js";
import {
  computeBreakthroughSoftKnee,
  extractStatOverridesFromPreflight,
  localizeClashReason,
  localizePreflightElem,
  makePreflightBadge,
  pushPreflightOverflowBadge,
  resolveScopedTarget,
  severityToTone,
  type PreflightSeverity,
} from "./build_preflight_helpers.js";

export {
  computeBreakthroughSoftKnee,
  extractStatOverridesFromPreflight,
  severityToTone,
  type PreflightSeverity,
};

const PREFLIGHT_SCOPE_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  kim: ["Metal", "Kim", "金"], metal: ["Metal", "Kim", "金"],
  moc: ["Wood", "Mộc", "木"], wood: ["Wood", "Mộc", "木"],
  thuy: ["Water", "Thủy", "水"], water: ["Water", "Thủy", "水"],
  hoa: ["Fire", "Hỏa", "火"], fire: ["Fire", "Hỏa", "火"],
  tho: ["Earth", "Thổ", "土"], earth: ["Earth", "Thổ", "土"],
  bang: ["Ice", "Băng", "冰"], ice: ["Ice", "Băng", "冰"], cold: ["Ice", "Băng", "冰"],
  loi: ["Thunder", "Lôi", "雷"], thunder: ["Thunder", "Lôi", "雷"], lightning: ["Thunder", "Lôi", "雷"],
  phong: ["Wind", "Phong", "风"], wind: ["Wind", "Phong", "风"],
  quang: ["Light", "Quang", "光"], light: ["Light", "Quang", "光"],
  am: ["Dark", "Ám", "暗"], dark: ["Dark", "Ám", "暗"],
  huyet: ["Blood", "Huyết", "血"], blood: ["Blood", "Huyết", "血"],
  hu_khong: ["Void", "Hư Không", "虚空"], void: ["Void", "Hư Không", "虚空"],
  hon_don: ["Chaos", "Hỗn Độn", "混沌"], chaos: ["Chaos", "Hỗn Độn", "混沌"],
  physical: ["Physical", "Vật Lý", "物理"], over_time: ["Over Time", "Theo Thời Gian", "持续"],
  sword: ["Sword", "Kiếm", "剑"], blade: ["Blade", "Đao", "刀"], bow: ["Bow", "Cung", "弓"],
  palm: ["Palm", "Chưởng", "掌"], spear: ["Spear", "Thương", "枪"],
  burn: ["Burn", "Thiêu Đốt", "灼烧"], poison: ["Poison", "Độc", "剧毒"], bleed: ["Bleed", "Chảy Máu", "流血"],
  soul: ["Soul", "Thần Hồn", "神魂"], companion: ["Companion", "Linh Thú", "灵兽"],
  formation: ["Formation", "Trận Pháp", "阵法"], talisman: ["Talisman", "Phù Lục", "符箓"],
  pill: ["Pill", "Đan Dược", "丹药"], buff: ["Buff", "Tăng Ích", "增益"],
  debuff: ["Debuff", "Suy Yếu", "减益"], curse: ["Curse", "Nguyền Rủa", "诅咒"],
  heal: ["Heal", "Hồi Phục", "疗伤"], ward: ["Ward", "Hộ Thuẫn", "护盾"], stance: ["Stance", "Thế", "身法"],
};

/** Formats one raw preflight scope slug into a clean localized label (zero raw snake_case or `el:` slugs). */
export function formatPreflightScopeToken(raw: string, lang: UiLang, serverLabel?: string): string {
  const clean = raw.trim().toLowerCase().replace(/^(?:el|var|tag|scope):/, "");
  if (clean.includes(">")) {
    return clean
      .split(">")
      .map((part) => formatPreflightScopeToken(part, lang))
      .filter((p) => p.length > 0)
      .join(" → ");
  }
  const hit = PREFLIGHT_SCOPE_LABELS[clean];
  if (hit !== undefined) return uiText(lang, hit[0], hit[1], hit[2]);
  if (serverLabel !== undefined && serverLabel.trim().length > 0 && !serverLabel.includes("_")) {
    return serverLabel.trim();
  }
  return humanizeSlug(clean || raw);
}

function formatScopedMatchTags(sc: PreflightScopedMatchDto, lang: UiLang): string {
  const sep = lang === "zh_CN" ? "、" : ", ";
  const serverLabels = sc.scope_labels ?? null;
  if (sc.scope.length > 0) {
    return sc.scope
      .map((tok, i) => formatPreflightScopeToken(tok, lang, serverLabels?.[i]))
      .filter((p) => p.length > 0)
      .join(sep);
  }
  if (serverLabels !== null && serverLabels.length > 0) {
    return serverLabels
      .map((lbl) => (lbl.includes("_") ? formatPreflightScopeToken(lbl, lang) : lbl.trim()))
      .filter((p) => p.length > 0)
      .join(sep);
  }
  return "";
}

function formatPreflightStatName(stat: string): string {
  const clean = stat.trim().toLowerCase();
  if (clean.endsWith("_pct")) {
    return `${humanizeSlug(clean.slice(0, -4))} %`;
  }
  return humanizeSlug(clean);
}

function resolveDeadHealingTarget(
  rawTarget: string | null | undefined,
): { readonly targetKind: string; readonly targetSection?: string } {
  const clean = (rawTarget ?? "").trim().toLowerCase();
  if (clean === "dao_do") return { targetKind: "dao_do" };
  if (clean === "fight") return { targetKind: "fight", targetSection: "formation" };
  return { targetKind: "inventory" };
}

function formatDeadHealingDetail(targetKind: string, lang: UiLang): string {
  if (targetKind === "dao_do") {
    return uiText(
      lang,
      "No active heal art — respec healing marks in Đạo Đồ or slot a healing art.",
      "Chưa có thuật hồi phục — tẩy điểm hồi phục trong Đạo Đồ hoặc khảm thuật hồi phục.",
      "当前无生效疗伤术法——可在道图洗去疗伤道纹或装配疗伤术法。",
    );
  }
  if (targetKind === "fight") {
    return uiText(
      lang,
      "No active heal art — slot a healing art in Formation Board.",
      "Chưa có thuật hồi phục — hãy khảm pháp thuật hồi phục trong Trận Đồ.",
      "当前无生效疗伤术法——请在阵盘装配疗伤术法。",
    );
  }
  return uiText(
    lang,
    "No active heal art or heal effect in loadout.",
    "Không có pháp thuật hoặc hiệu ứng hồi phục nào đang kích hoạt.",
    "当前配置中没有生效的疗伤术法或效果。",
  );
}

function formatPhantomCompanionSource(raw: string): string {
  const clean = raw.trim().replace(/^(?:stat|tree|item|tech):/i, "");
  return humanizeSlug(clean || raw);
}

export interface BuildPreflightMapOptions {
  readonly healingPct?: number | null;
}

/**
 * Maps a `BuildPreflightDto` from `CharacterView.preflight` into ordered, localized
 * `PreflightBadgeItem[]` with click drill-downs, strikethrough, positive matches, and `+N more`.
 */
export function buildPreflightBadgeItems(
  preflight: BuildPreflightDto,
  lang: UiLang,
  options: BuildPreflightMapOptions = {},
): PreflightBadgeItem[] {
  const items: PreflightBadgeItem[] = [];

  // 1. E8 Zero-offense critical error
  if (preflight.has_zero_offense) {
    items.push(
      makePreflightBadge(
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

  // 2. E7 only_tag stripped arts (with crimson strikethrough + "+N more" overflow)
  const strippedCap = 6;
  for (const s of preflight.stripped_arts.slice(0, strippedCap)) {
    const artName = s.art_name.trim() || humanizeSlug(s.art_id);
    const src = s.source_name.trim() || "only_tag";
    const tag = s.only_tag.trim().length > 0 ? formatPreflightScopeToken(s.only_tag, lang) : "";
    items.push(
      makePreflightBadge(
        `stripped-${s.art_id}`,
        "error",
        "strike",
        uiText(lang, `${artName} stripped`, `${artName} bị tước bỏ`, `${artName} 已被剥离`),
        uiText(
          lang,
          `Requires "${tag}" (${src})`,
          `Cần nhãn "${tag}" (${src})`,
          `需具「${tag}」标签（${src}）`,
        ),
        "dao_do",
        undefined,
        true,
      ),
    );
  }
  pushPreflightOverflowBadge(
    items,
    "stripped",
    preflight.stripped_arts.length - strippedCap,
    preflight.stripped_arts.slice(strippedCap).map((s) => s.art_name || s.art_id),
    lang,
    "dao_do",
  );

  // 3. E8 root_has / root_lacks locked arts
  const lockCap = 6;
  for (const lock of preflight.root_locked_arts.slice(0, lockCap)) {
    const artName = lock.art_name.trim() || humanizeSlug(lock.art_id);
    const elemLabel = localizePreflightElem(lock.elem_key, lock.elem, lang);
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
      makePreflightBadge(`root-lock-${lock.art_id}`, "error", "lock", label, detail, "fight", "formation"),
    );
  }
  pushPreflightOverflowBadge(
    items,
    "root-lock",
    preflight.root_locked_arts.length - lockCap,
    preflight.root_locked_arts.slice(lockCap).map((l) => l.art_name || l.art_id),
    lang,
    "fight",
    "formation",
  );

  // 4. E9 phantom companion bonuses
  if (preflight.phantom_companion_sources.length > 0) {
    const count = preflight.phantom_companion_sources.length;
    const labels = (preflight.phantom_companion_labels ?? []).filter((s) => s.trim().length > 0);
    const first =
      labels[0]?.trim() ??
      formatPhantomCompanionSource(preflight.phantom_companion_sources[0] ?? "");
    items.push(
      makePreflightBadge(
        "phantom-companions",
        "error",
        "warn",
        uiText(lang, "No active beast or summon", "Chưa có linh thú hoặc triệu hồi", "缺少出战灵兽或召唤物"),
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

  // 5. E9 dead healing investment (consumes `BuildPreflightDto.healing_pct` & `dead_healing_target`)
  if (preflight.dead_healing) {
    const rawHealPct =
      options.healingPct !== undefined && options.healingPct !== null && Number.isFinite(options.healingPct)
        ? options.healingPct
        : preflight.healing_pct !== undefined &&
            preflight.healing_pct !== null &&
            Number.isFinite(preflight.healing_pct)
          ? preflight.healing_pct
          : null;
    const pct = rawHealPct !== null && rawHealPct > 0 ? Math.round(rawHealPct) : null;
    const target = resolveDeadHealingTarget(preflight.dead_healing_target);
    items.push(
      makePreflightBadge(
        "dead-healing",
        "error",
        "warn",
        pct !== null
          ? uiText(
              lang,
              `Unused healing bonus (+${pct}%)`,
              `Bổ trợ hồi phục bị thừa (+${pct}%)`,
              `疗伤加成未生效（+${pct}%）`,
            )
          : uiText(lang, "Unused healing bonus", "Bổ trợ hồi phục bị thừa", "疗伤加成未生效"),
        formatDeadHealingDetail(target.targetKind, lang),
        target.targetKind,
        target.targetSection,
      ),
    );
  }

  // 6. E7 keystone stat overrides / taxes
  const ovCap = 4;
  for (const [idx, summary] of preflight.stat_override_summaries.slice(0, ovCap).entries()) {
    const isZeroed = summary.includes("-> 0") || summary.includes("→ 0");
    items.push(
      makePreflightBadge(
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
  pushPreflightOverflowBadge(
    items,
    "stat-override",
    preflight.stat_override_summaries.length - ovCap,
    preflight.stat_override_summaries.slice(ovCap),
    lang,
    "dao_do",
  );

  // 7. E10 stance clashes
  const clashCap = 4;
  for (const [idx, clash] of preflight.stance_clashes.slice(0, clashCap).entries()) {
    const na = clash.name_a.trim() || humanizeSlug(clash.art_a);
    const nb = clash.name_b.trim() || humanizeSlug(clash.art_b);
    items.push(
      makePreflightBadge(
        `stance-clash-${idx}`,
        "warn",
        "warn",
        uiText(lang, `Stance clash: ${na} × ${nb}`, `Xung khắc thế: ${na} × ${nb}`, `身法冲突：${na} × ${nb}`),
        localizeClashReason(clash.reason, clash.group, lang),
        "fight",
        "formation",
      ),
    );
  }
  pushPreflightOverflowBadge(
    items,
    "stance-clash",
    preflight.stance_clashes.length - clashCap,
    preflight.stance_clashes.slice(clashCap).map((c) => `${c.name_a} × ${c.name_b}`),
    lang,
    "fight",
    "formation",
  );

  // 8. E10 clock-window / sequence-breaker conflicts
  const clockCap = 4;
  const clockDetails = preflight.clock_conflict_details ?? [];
  for (const [idx, clockSummary] of preflight.clock_conflict_summaries.slice(0, clockCap).entries()) {
    const rawDetail = (clockDetails[idx] ?? "").trim();
    const fallbackDetail = uiText(
      lang,
      "Cooldown or casting order disrupts this sequence.",
      "Hồi chiêu hoặc thứ tự thi triển làm đứt nhịp chuỗi thuật này.",
      "冷却时间或施放顺序会打断此连招节拍。",
    );
    const detail = rawDetail.length > 0 && rawDetail !== clockSummary.trim()
      ? rawDetail
      : fallbackDetail;
    items.push(
      makePreflightBadge(
        `clock-conflict-${idx}`,
        "warn",
        "warn",
        uiText(lang, `Timing conflict: ${clockSummary}`, `Xung khắc nhịp: ${clockSummary}`, `节拍冲突：${clockSummary}`),
        detail,
        "fight",
        "formation",
      ),
    );
  }
  pushPreflightOverflowBadge(
    items,
    "clock-conflict",
    preflight.clock_conflict_summaries.length - clockCap,
    preflight.clock_conflict_summaries.slice(clockCap),
    lang,
    "fight",
    "formation",
  );

  // 9. E9 inactive scoped modifiers
  const scopedCap = 4;
  const inactiveScoped = preflight.scoped_matches.filter((m) => m.inactive);
  for (const [idx, sc] of inactiveScoped.slice(0, scopedCap).entries()) {
    const srcName = sc.source_name.trim() || humanizeSlug(sc.source_id);
    const scopeList = formatScopedMatchTags(sc, lang);
    const statLabel = formatPreflightStatName(sc.stat);
    const target = resolveScopedTarget(sc.source_id);
    items.push(
      makePreflightBadge(
        `scoped-inactive-${idx}`,
        "warn",
        "warn",
        uiText(lang, `${srcName} matches 0 arts`, `${srcName} khớp 0 pháp thuật`, `${srcName} 匹配 0 门术法`),
        uiText(
          lang,
          `Scope [${scopeList}] (${statLabel})`,
          `Phạm vi [${scopeList}] (${statLabel})`,
          `范围 [${scopeList}]（${statLabel}）`,
        ),
        target.targetKind,
        target.targetSection,
      ),
    );
  }
  pushPreflightOverflowBadge(
    items,
    "scoped-inactive",
    inactiveScoped.length - scopedCap,
    inactiveScoped.slice(scopedCap).map((m) => m.source_name || m.source_id),
    lang,
    "dao_do",
  );

  // 9b. E9 positive non-inactive scoped matches (notables / items matching >= 1 art)
  const activeScoped = preflight.scoped_matches.filter((m) => !m.inactive && m.matched_art_count > 0);
  const posScopedCap = 4;
  for (const [idx, sc] of activeScoped.slice(0, posScopedCap).entries()) {
    const srcName = sc.source_name.trim() || humanizeSlug(sc.source_id);
    const cnt = sc.matched_art_count;
    const scopeList = formatScopedMatchTags(sc, lang);
    const statLabel = formatPreflightStatName(sc.stat);
    const target = resolveScopedTarget(sc.source_id);
    items.push(
      makePreflightBadge(
        `scoped-match-${idx}`,
        "ok",
        "ok",
        uiText(
          lang,
          `${srcName} · matches ${cnt} ${cnt === 1 ? "art" : "arts"}`,
          `${srcName} · khớp ${cnt} pháp thuật`,
          `${srcName} · 匹配 ${cnt} 门术法`,
        ),
        uiText(
          lang,
          `Scope [${scopeList}] (${statLabel})`,
          `Phạm vi [${scopeList}] (${statLabel})`,
          `范围 [${scopeList}]（${statLabel}）`,
        ),
        target.targetKind,
        target.targetSection,
      ),
    );
  }
  pushPreflightOverflowBadge(
    items,
    "scoped-match",
    activeScoped.length - posScopedCap,
    activeScoped.slice(posScopedCap).map((m) => m.source_name || m.source_id),
    lang,
    "dao_do",
  );

  // 10. E10 positive dual-stance coexistence badges
  const coexCap = 3;
  for (const [idx, pairLabel] of preflight.coexisting_stance_labels.slice(0, coexCap).entries()) {
    items.push(
      makePreflightBadge(
        `coexist-stance-${idx}`,
        "ok",
        "ok",
        uiText(lang, `Dual stance: ${pairLabel}`, `Song thế: ${pairLabel}`, `双势共存：${pairLabel}`),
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
  pushPreflightOverflowBadge(
    items,
    "coexist-stance",
    preflight.coexisting_stance_labels.length - coexCap,
    preflight.coexisting_stance_labels.slice(coexCap),
    lang,
    "fight",
    "formation",
  );

  // 11. Clean build positive badge OR compact active-arts info badge
  if (preflight.is_clean && preflight.active_art_count > 0) {
    items.push(
      makePreflightBadge(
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
      makePreflightBadge(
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
