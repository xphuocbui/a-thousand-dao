/**
 * Locale-aware UI text helper resolving `en`, `vi`, and `zh_CN` (C06 W-40 fix).
 *
 * When `zh_CN` is active, prefers an explicit Simplified Chinese override,
 * then the live `.po` reverse catalog lookup (`L10nStore.translateByEnglish`),
 * then the compact core glossary for flagship window headings/tabs/actions,
 * and finally falls back to English only when no translation exists.
 */

import { PSEUDO_LOCALE, pseudoTransform, type L10nStore } from "./l10n.js";
import { peekSharedL10nStore, setSharedL10nStore } from "./locale_dispatch.js";
import { ZH_UI_DICT_A } from "./zh_ui_dict_a.js";
import { ZH_UI_DICT_B } from "./zh_ui_dict_b.js";

export type SupportedUiLocale = "en" | "vi" | "zh_CN" | typeof PSEUDO_LOCALE;

/** Registers the shared `L10nStore` consulted by `trUiText` and unified locale dispatch. */
export function setDefaultUiL10nStore(store: L10nStore | null): void {
  setSharedL10nStore(store);
}

/** Returns the shared `L10nStore` registered for `trUiText`, if any. */
export function getDefaultUiL10nStore(): L10nStore | null {
  return peekSharedL10nStore();
}

const ZH_CORE_GLOSSARY: Readonly<Record<string, string>> = {
  // Common navigation & chrome
  "overview": "总览",
  "biography": "生平",
  "combat": "斗法",
  "equipment": "装备",
  "fate & life": "命数与寿元",
  "interact": "交互",
  "inventory": "行囊",
  "rankings": "榜单",
  "companions": "亲友",
  "character": "人物",
  "character ›": "人物 ›",
  "places": "地点",
  "places ›": "地点 ›",
  "back to entries": "返回条目",
  "all": "全部",
  "default": "默认",
  "open": "营业中",
  "closed": "已歇业",
  "loading...": "加载中...",
  "cancel": "取消",
  "confirm": "确认",
  "reset": "重置",
  "apply": "应用",
  "close": "关闭",
  "buy": "购买",
  "sell": "出售",
  "enter": "进入",
  "edit": "编辑",
  "search": "搜索",
  "qty:": "数量：",
  "total": "总计",
  "unit:": "单价：",
  "breakdown": "明细",
  "need": "还需",
  "left": "剩余",
  "years": "年",
  "age": "年龄",
  "status": "状态",
  "living": "在世",
  "deceased": "已故",
  "player": "玩家",
  "unrated": "未评级",
  "empty": "空",
  "none": "无",

  // Character window
  "cultivation": "修炼",
  "traits": "特质",
  "vitals": "生命体征",
  "health": "气血",
  "spiritual power": "灵力",
  "divine sense": "神识",
  "vitality": "生机",
  "toxicity": "丹毒",
  "heart demon": "心魔",
  "layer": "层",
  "loose cultivator": "散修",
  "affiliation": "所属宗门",
  "location": "当前位置",
  "purse": "灵石",
  "combat rating": "战力评级",
  "combat rating (t-1)": "战力评级 (T-1)",
  "formation board": "阵盘",
  "equipped gear": "已装备法宝",
  "active formation": "当前阵图",
  "slotted arts": "已嵌法术",
  "lifespan & realm path": "寿元与境界",
  "relationship ties": "人际羁绊",
  "ascend to observer view": "升入天道观想",
  "greet": "拜会",
  "discuss dao": "论道",
  "ask rumors": "打听传闻",
  "gift 10 lt": "赠礼 10 灵石",
  "gift 50 lt": "赠礼 50 灵石",
  "inspect relation": "查看关系",
  "spar": "切磋",
  "challenge duel": "发起决斗",
  "swear brotherhood": "结拜金兰",
  "recruit disciple": "收为弟子",
  "ask for work": "询问差事",
  "call sworn help": "向义兄弟求援",
  "find cultivators ›": "寻找修士 ›",
  "companions & ties ›": "亲友与羁绊 ›",

  // Market window
  "pavilion": "宝阁",
  "auctions": "拍卖",
  "shadow": "黑市",
  "herbs": "灵草",
  "ores": "灵矿",
  "beast": "妖材",
  "special": "奇物",
  "gear": "法宝",
  "arts": "功法",
  "bulk goods": "大宗货物",
  "selected": "当前选中",
  "open ledger": "打开账簿",
  "world economy ›": "天下经济 ›",
  "market delta:": "行情波动：",
  "market index": "市场指数",
  "base value": "基础价值",
  "auction house ›": "拍卖行 ›",
  "auction schedule": "拍卖日程",
  "great markets network": "大坊市网络",
  "claim box": "领取箱",
  "collect claim box": "领取拍品",
  "pool:": "公池：",
  "pool": "公池",
  "spread ↓": "价差 ↓",
  "price ↑": "价格 ↑",
  "price ↓": "价格 ↓",
  "stock ↓": "库存 ↓",
  "your inventory to sell": "可售行囊物品",
  "no tradeable items in your satchel right now.": "行囊中暂无可出售物品。",
  "shadow desk": "暗柜",
  "fence": "销赃",
  "buy lot": "暗买",
  "carry": "负重",

  // Sect window
  "great sects": "大宗门",
  "diplomacy": "外交",
  "treasury & works": "国库与营造",
  "treasury": "国库",
  "income/s": "季入",
  "members": "弟子",
  "sect head": "宗主",
  "promote": "晋升",
  "leave": "离开宗门",
  "join sect": "拜入宗门",
  "sect member": "本宗弟子",
  "member roster": "门人名册",
  "wars & diplomacy": "战事与外交",
  "institutional works & policy": "宗门营造与政令",
  "scripture pavilion": "藏经阁",
  "sect treasury shop": "宗门宝库",
  "learn manual": "研习典籍",
  "ally": "结盟",
  "truce": "停战",
  "war": "宣战",
  "confirm leave": "确认离开",
  "leave on good terms": "体面退出",
  "desert sect": "叛出宗门",
  "inspecting seat": "正在查看总坛",
  "visit the seat...": "前往总坛...",
  "inspect": "查看",
  "view all 7 ›": "查看全部 7 个 ›",

  // Wiki window
  "wiki · entries": "道典 · 条目",
  "terms": "术语",
  "realms": "境界",
  "elements": "五行",
  "ties": "羁绊",
  "artifacts": "法宝",
  "formations": "阵法",
  "guides": "图鉴与效果",
  "dao nodes": "道图节点",
  "sects": "宗门",
  "search results": "搜索结果",
  "all categories": "全部分类",
  "no codex entries match your search.": "未找到匹配的道典条目。",
  "no entries in this category.": "此分类下暂无条目。",

  // Dao Do window
  "build seeds": "道种",
  "benchmark": "演武评测",
  "side-trees": "旁枝",
  "the way": "大道",
  "mastery mode": "精通模式",
  "whole tree": "全图",
  "my marks": "我的印记",
  "typical realm foe": "同境常敌",
  "top-end realm foe": "同境强敌",
};

function lookupZhDictionary(norm: string): string | undefined {
  if (Object.hasOwn(ZH_CORE_GLOSSARY, norm)) {
    return ZH_CORE_GLOSSARY[norm];
  }
  if (Object.hasOwn(ZH_UI_DICT_A, norm)) {
    return ZH_UI_DICT_A[norm];
  }
  if (Object.hasOwn(ZH_UI_DICT_B, norm)) {
    return ZH_UI_DICT_B[norm];
  }
  return undefined;
}

/**
 * Resolves localized copy for `en`, `vi`, and `zh_CN`.
 * Never falls back to Vietnamese when `zh_CN` is selected.
 */
export function trUiText(
  lang: SupportedUiLocale,
  en: string,
  vi: string,
  zh?: string,
  store?: L10nStore,
): string {
  if (lang === PSEUDO_LOCALE) {
    return pseudoTransform(en);
  }
  if (lang === "vi") {
    return vi;
  }
  if (lang === "zh_CN") {
    if (zh !== undefined && zh.length > 0) {
      return zh;
    }
    const resolvedStore = store ?? peekSharedL10nStore();
    const fromPo = resolvedStore?.translateByEnglish(en, "zh_CN") ?? null;
    if (fromPo !== null && fromPo.length > 0) {
      return fromPo;
    }
    const norm = en.trim().toLowerCase();
    const mapped = lookupZhDictionary(norm);
    if (mapped !== undefined) {
      return mapped;
    }
  }
  return en;
}
