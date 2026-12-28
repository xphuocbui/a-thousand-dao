/**
 * Pure mapper converting Rust `BuildPreflightDto` (`E7`/`E8`/`E9`/`E10`) into
 * localized `PreflightBadgeItem[]` for `<BuildPreflightStrip />` in EN/VI/ZH.
 */

import type { BuildPreflightDto } from "@ttd/bridge-types";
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
    const tag = s.only_tag.trim();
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
    const first = humanizeSlug(preflight.phantom_companion_sources[0] ?? "");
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

  // 5. E9 dead healing investment (includes exact healing % when known)
  if (preflight.dead_healing) {
    const pct =
      options.healingPct !== undefined &&
      options.healingPct !== null &&
      Number.isFinite(options.healingPct) &&
      options.healingPct > 0
        ? Math.round(options.healingPct)
        : null;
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
  for (const [idx, clockSummary] of preflight.clock_conflict_summaries.slice(0, clockCap).entries()) {
    items.push(
      makePreflightBadge(
        `clock-conflict-${idx}`,
        "warn",
        "warn",
        uiText(lang, `Timing conflict: ${clockSummary}`, `Xung khắc nhịp: ${clockSummary}`, `节拍冲突：${clockSummary}`),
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
    const scopeList = sc.scope.join(lang === "zh_CN" ? "、" : ", ");
    const target = resolveScopedTarget(sc.source_id);
    items.push(
      makePreflightBadge(
        `scoped-inactive-${idx}`,
        "warn",
        "warn",
        uiText(lang, `${srcName} matches 0 arts`, `${srcName} khớp 0 pháp thuật`, `${srcName} 匹配 0 门术法`),
        uiText(
          lang,
          `Scope [${scopeList}] (${humanizeSlug(sc.stat)})`,
          `Phạm vi [${scopeList}] (${humanizeSlug(sc.stat)})`,
          `范围 [${scopeList}]（${humanizeSlug(sc.stat)}）`,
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
    const scopeList = sc.scope.join(lang === "zh_CN" ? "、" : ", ");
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
          `Scope [${scopeList}] (${humanizeSlug(sc.stat)})`,
          `Phạm vi [${scopeList}] (${humanizeSlug(sc.stat)})`,
          `范围 [${scopeList}]（${humanizeSlug(sc.stat)}）`,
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
