/**
 * Pure Barter v1 parity helpers: Propose & Appraise Barter state machine (`idle` / `appraising` /
 * `fresh` / `stale`), `v_npc_received` vs `v_npc_ask_total` fairness & `cargo_ok` checks,
 * Tier-1 dual-column Buy/Sell quoting & exact-ID wire commands, and ItemCard / `Ctrl+C` builders.
 *
 * Strictly zero raw `#hex` literals and zero DOM dependencies.
 */

import type {
  BarterAppraisalView,
  BarterAppraisedItemDto,
  BarterItemDto,
  ItemCardDto,
} from "@ttd/bridge-types";
import { uiText, type UiLang } from "../../components/panel_styles.js";
import { estimateBarterItemRarity } from "./barter_helpers.js";

export type BarterAppraisalPhase = "idle" | "appraising" | "fresh" | "stale";
export type BarterAppraisalWarning = "natal_treasure" | "forbidden_leak";
export type BarterTier1Side = "buy" | "sell";

/** Extended Tier-2 Barter item DTO carrying optional v1 parity appraisal & ItemCard fields. */
export type ExtendedBarterItemDto = BarterItemDto & {
  readonly element?: string | null;
  readonly grade?: number | null;
  readonly rarity?: number | null;
  readonly set_id?: string | null;
  readonly stat_labels?: readonly string[] | null;
  readonly delta_power_pct?: number | null;
  readonly set_progress?: string | null;
  readonly matched_arts_count?: number | null;
  readonly stage1_fit?: string | null;
  readonly wtp_mult?: number | null;
  readonly ask_mult?: number | null;
  readonly weight_unit?: number | null;
  readonly is_natal?: boolean | null;
  readonly is_forbidden_outside?: boolean | null;
  readonly sect_owner_id?: string | null;
  readonly contraband_tag?: string | null;
  readonly lore?: string | null;
};

/** Tier-1 spare good row on either NPC Buy (`tier1_buy`) or Player Sell (`tier1_sell`) side. */
export interface BarterTier1ItemDto {
  readonly id: string;
  readonly name: string;
  readonly kind: string;
  readonly grade: number;
  readonly rarity: number;
  readonly qty: number;
  readonly value_lt: number;
  readonly price?: number | null;
  readonly sell_price?: number | null;
  readonly weight_unit?: number | null;
  readonly element?: string | null;
  readonly template_id?: string | null;
  readonly is_natal?: boolean | null;
  readonly natal_seasons?: number | null;
  readonly natal_bonus_pct?: number | null;
  readonly outbound_ok?: boolean | null;
  readonly outbound_message?: string | null;
}

/** Authoritative or evaluated Barter Appraisal snapshot (`BarterAppraisalView` / `barter_window.gd:2238-2295`). */
export interface BarterAppraisalResult {
  readonly valid: boolean;
  readonly v_npc_received: number;
  readonly v_npc_ask_total: number;
  readonly mirror_fights_run: number;
  readonly from_cache: boolean;
  readonly cargo_ok: boolean;
  readonly post_cargo_weight: number;
  readonly post_cargo_capacity: number;
  readonly warnings: readonly BarterAppraisalWarning[];
  readonly message?: string;
  readonly source?: "server" | "fallback";
  readonly reason?: string;
  readonly partner_id?: string;
  readonly partner_name?: string;
  readonly attitude?: number;
  readonly band?: string;
  readonly balance_delta?: number;
  readonly cash_max?: number;
  readonly npc_boot_max?: number;
  readonly player_boot_max?: number;
  readonly will_accept_no_boot?: boolean;
  readonly player_items?: readonly BarterAppraisedItemDto[];
  readonly npc_items?: readonly BarterAppraisedItemDto[];
}

function normalizeAppraisalWarnings(raw: readonly string[] | undefined): BarterAppraisalWarning[] {
  if (!Array.isArray(raw)) return [];
  const out: BarterAppraisalWarning[] = [];
  for (const w of raw) {
    if ((w === "natal_treasure" || w === "forbidden_leak") && !out.includes(w)) {
      out.push(w);
    }
  }
  return out;
}

/** Maps a live server `BarterAppraisalView` reply into `BarterAppraisalResult`. */
export function mapServerBarterAppraisal(view: BarterAppraisalView): BarterAppraisalResult {
  return {
    valid: view.valid,
    v_npc_received: Math.round(view.v_npc_received),
    v_npc_ask_total: Math.round(view.v_npc_ask_total),
    mirror_fights_run: Math.max(0, Math.trunc(view.mirror_fights_run)),
    from_cache: Boolean(view.from_cache),
    cargo_ok: view.cargo_ok,
    post_cargo_weight: Math.max(0, Math.trunc(view.post_cargo_weight)),
    post_cargo_capacity: Math.max(1, Math.trunc(view.post_cargo_capacity)),
    warnings: normalizeAppraisalWarnings(view.warnings),
    ...(view.message.length > 0 ? { message: view.message } : {}),
    source: "server",
    reason: view.reason,
    partner_id: view.partner_id,
    partner_name: view.partner_name,
    attitude: view.attitude,
    band: view.band,
    balance_delta: view.balance_delta,
    cash_max: view.cash_max,
    npc_boot_max: view.npc_boot_max,
    player_boot_max: view.player_boot_max,
    will_accept_no_boot: view.will_accept_no_boot,
    player_items: view.player_items,
    npc_items: view.npc_items,
  };
}

export interface BarterFairnessSnapshot {
  readonly hasEval: boolean;
  readonly hasFresh: boolean;
  readonly offerTotal: number;
  readonly askTotal: number;
  readonly shortBy: number;
  readonly willAccept: boolean;
  readonly ratio: number;
  readonly cargoOk: boolean;
  readonly cargoOverWt: number;
  readonly npcBootOverCap: boolean;
  readonly npcBootMax: number | null;
}

/**
 * Evaluates a Barter proposal (`Propose & Appraise Barter`) producing `v_npc_received`,
 * `v_npc_ask_total`, post-barter `cargo_ok`, and natal/forbidden warnings.
 */
export function computeBarterProposalAppraisal(params: {
  readonly giveItems: readonly ExtendedBarterItemDto[];
  readonly takeItems: readonly ExtendedBarterItemDto[];
  readonly carryWeight: number;
  readonly cargoCap: number;
  readonly serverAppraisal?: Partial<BarterAppraisalView & BarterAppraisalResult> | null;
}): BarterAppraisalResult {
  const srv = params.serverAppraisal;
  const givenWt = params.giveItems.reduce(
    (s, it) => s + (it.category.toLowerCase() === "storage" ? 0 : Math.max(0, Math.trunc(it.weight_unit ?? 1))),
    0,
  );
  const takenWt = params.takeItems.reduce(
    (s, it) => s + (it.category.toLowerCase() === "storage" ? 0 : Math.max(0, Math.trunc(it.weight_unit ?? 1))),
    0,
  );
  const cap = Math.max(1, Math.trunc(srv?.post_cargo_capacity ?? params.cargoCap));
  const postWt = Math.max(0, Math.trunc(srv?.post_cargo_weight ?? params.carryWeight - givenWt + takenWt));
  const cargoOk = srv?.cargo_ok ?? (takenWt <= 0 || postWt <= cap);

  const vRecv =
    typeof srv?.v_npc_received === "number" && Number.isFinite(srv.v_npc_received)
      ? Math.round(srv.v_npc_received)
      : Math.round(
          params.giveItems.reduce((sum, it) => {
            const mult = typeof it.wtp_mult === "number" && Number.isFinite(it.wtp_mult) && it.wtp_mult > 0 ? it.wtp_mult : 1.0;
            return sum + it.value_lt * mult;
          }, 0),
        );
  const vAsk =
    typeof srv?.v_npc_ask_total === "number" && Number.isFinite(srv.v_npc_ask_total)
      ? Math.round(srv.v_npc_ask_total)
      : Math.round(
          params.takeItems.reduce((sum, it) => {
            const mult = typeof it.ask_mult === "number" && Number.isFinite(it.ask_mult) && it.ask_mult > 0 ? it.ask_mult : 1.0;
            return sum + it.value_lt * mult;
          }, 0),
        );

  const warnings: BarterAppraisalWarning[] = normalizeAppraisalWarnings(srv?.warnings);
  if (!warnings.includes("natal_treasure") && params.giveItems.some((it) => it.is_natal === true)) {
    warnings.push("natal_treasure");
  }
  if (
    !warnings.includes("forbidden_leak") &&
    params.giveItems.some(
      (it) =>
        it.is_forbidden_outside === true ||
        (typeof it.sect_owner_id === "string" && it.sect_owner_id.trim().length > 0) ||
        (typeof it.contraband_tag === "string" && it.contraband_tag.trim().length > 0),
    )
  ) {
    warnings.push("forbidden_leak");
  }

  return {
    valid: srv?.valid ?? (params.giveItems.length > 0 || params.takeItems.length > 0),
    v_npc_received: vRecv,
    v_npc_ask_total: vAsk,
    mirror_fights_run: Math.max(0, Math.trunc(srv?.mirror_fights_run ?? 0)),
    from_cache: Boolean(srv?.from_cache),
    cargo_ok: cargoOk,
    post_cargo_weight: postWt,
    post_cargo_capacity: cap,
    warnings,
    source: srv !== undefined && srv !== null ? "server" : "fallback",
    ...(srv?.message !== undefined ? { message: srv.message } : {}),
  };
}

/** Computes live fairness & `will_accept` / `short_by` verdict from an appraisal + Spirit-Stone boot. */
export function evaluateAppraisedBarterFairness(
  appraisal: BarterAppraisalResult | null,
  phase: BarterAppraisalPhase,
  playerBootLt: number,
  npcBootLt: number,
): BarterFairnessSnapshot {
  if (appraisal === null || !appraisal.valid || phase !== "fresh") {
    return {
      hasEval: false,
      hasFresh: false,
      offerTotal: 0,
      askTotal: 0,
      shortBy: 0,
      willAccept: false,
      ratio: 0,
      cargoOk: true,
      cargoOverWt: 0,
      npcBootOverCap: false,
      npcBootMax: null,
    };
  }
  const safeNpcBoot = Math.max(0, npcBootLt);
  const npcBootMax =
    typeof appraisal.npc_boot_max === "number" && Number.isFinite(appraisal.npc_boot_max)
      ? Math.max(0, appraisal.npc_boot_max)
      : null;
  const npcBootOverCap = npcBootMax !== null && safeNpcBoot > npcBootMax + 1e-6;
  const offerTotal = Math.max(0, Math.round(appraisal.v_npc_received + Math.max(0, playerBootLt)));
  const askTotal = Math.max(0, Math.round(appraisal.v_npc_ask_total + safeNpcBoot));
  const shortBy = Math.max(0, askTotal - offerTotal);
  const willAccept = !npcBootOverCap && offerTotal >= askTotal && (offerTotal > 0 || askTotal > 0);
  const ratio = askTotal <= 0 ? 1 : Math.max(0, Math.min(1, offerTotal / askTotal));
  const cargoOverWt = appraisal.cargo_ok
    ? 0
    : Math.max(1, appraisal.post_cargo_weight - appraisal.post_cargo_capacity);
  return {
    hasEval: true,
    hasFresh: phase === "fresh",
    offerTotal,
    askTotal,
    shortBy,
    willAccept,
    ratio,
    cargoOk: appraisal.cargo_ok,
    cargoOverWt,
    npcBootOverCap,
    npcBootMax,
  };
}

/** Hard commit guard matching v1 `barter_window.gd:2269-2295` (never allows blind commit). */
export function resolveBarterCommitGuard(params: {
  readonly baseBlockedReason: string | null;
  readonly phase: BarterAppraisalPhase;
  readonly appraisal: BarterAppraisalResult | null;
  readonly fairness: BarterFairnessSnapshot;
  readonly lang: UiLang;
}): string | null {
  const { lang } = params;
  if (params.baseBlockedReason !== null) return params.baseBlockedReason;
  if (params.phase === "appraising") {
    return uiText(lang, "Appraisal running...", "Đang thẩm định...", "正在估价中...");
  }
  if (params.phase === "idle" || params.appraisal === null) {
    return uiText(
      lang,
      "Click Propose & Appraise Barter first.",
      "Hãy nhấn Đề Xuất & Thẩm Định trước.",
      "请先点击「提议并估价」。",
    );
  }
  if (params.phase === "stale") {
    return uiText(
      lang,
      "Appraisal is stale — re-appraise after tray change.",
      "Thẩm định đã cũ — hãy thẩm định lại sau khi đổi khay.",
      "估价已过期——调整托盘后请重新估价。",
    );
  }
  if (!params.appraisal.valid) {
    return params.appraisal.message ?? uiText(lang, "Proposal is not valid.", "Đề xuất không hợp lệ.", "该提议无效。");
  }
  if (!params.fairness.cargoOk) {
    return uiText(
      lang,
      `Cargo full after barter — free ${params.fairness.cargoOverWt} wt first.`,
      `Hành lý đầy sau khi đổi — hãy dọn trống ${params.fairness.cargoOverWt} wt trước.`,
      `交易后负重超限——请先腾出 ${params.fairness.cargoOverWt} 负重。`,
    );
  }
  if (params.fairness.npcBootOverCap) {
    return uiText(
      lang,
      `Requested Spirit-Stone top-up exceeds counterparty limit (${Math.floor(params.fairness.npcBootMax ?? 0)} LT).`,
      `Linh thạch yêu cầu bù vượt giới hạn đối phương (${Math.floor(params.fairness.npcBootMax ?? 0)} LT).`,
      `要求对方补差超出上限（${Math.floor(params.fairness.npcBootMax ?? 0)} 灵石）。`,
    );
  }
  if (!params.fairness.willAccept) {
    return uiText(
      lang,
      `Offer is short by ${params.fairness.shortBy} LT.`,
      `Chào giá còn thiếu ${params.fairness.shortBy} LT.`,
      `出价尚差 ${params.fairness.shortBy} 灵石。`,
    );
  }
  return null;
}

/** Builds a typed `barter_tier1` wire command passing exact item/lot ID (never `lot_id: null`). */
export function buildBarterTier1Command(params: {
  readonly partnerId: string;
  readonly side: BarterTier1Side;
  readonly itemId: string;
  readonly qty: number;
}): {
  readonly kind: "auction_extra_op";
  readonly op: "barter_tier1" | "barter_tier1_sell";
  readonly auction_id: string;
  readonly lot_id: string;
  readonly bid_lt: number;
} {
  return {
    kind: "auction_extra_op",
    op: params.side === "buy" ? "barter_tier1" : "barter_tier1_sell",
    auction_id: params.partnerId,
    lot_id: params.itemId,
    bid_lt: Math.max(1, Math.floor(params.qty)),
  };
}

/** Normalizes a Rust `BarterItemDto` from `tier1_buy` into a `BarterTier1ItemDto` without double markup. */
export function normalizeBarterTier1BuyItem(raw: BarterItemDto): BarterTier1ItemDto {
  const category = typeof raw.category === "string" && raw.category.length > 0 ? raw.category : "misc";
  const grade = typeof raw.grade === "number" && Number.isFinite(raw.grade) ? Math.max(0, Math.trunc(raw.grade)) : 0;
  const rarity = typeof raw.rarity === "number" && Number.isFinite(raw.rarity)
    ? Math.max(0, Math.min(5, Math.trunc(raw.rarity)))
    : estimateBarterItemRarity({ category, value_lt: raw.value_lt });
  const qty = typeof raw.qty === "number" && Number.isFinite(raw.qty) ? Math.max(1, Math.floor(raw.qty)) : 1;
  const unitPrice = Math.max(1, Math.round(raw.value_lt));
  return {
    id: raw.item_id,
    name: raw.name,
    kind: category,
    grade,
    rarity,
    qty,
    value_lt: unitPrice,
    price: unitPrice,
    weight_unit: category.toLowerCase() === "storage" ? 0 : 1,
    element: raw.element ?? null,
    template_id: raw.item_id,
    is_natal: raw.is_natal === true,
  };
}

const RAW_TIER1_KINDS = new Set(["material", "ore", "herb", "beast_material"]);

/** Computes Tier-1 unit price, breakdown lines, after-trade purse/weight preview & cargo refusal. */
export function computeBarterTier1Quote(params: {
  readonly item: BarterTier1ItemDto;
  readonly side: BarterTier1Side;
  readonly qty: number;
  readonly attitude: number;
  readonly haggled: boolean;
  readonly playerBalance: number;
  readonly npcBalance: number;
  readonly carryWeight: number;
  readonly cargoCap: number;
  readonly lang: UiLang;
}): {
  readonly unitPrice: number;
  readonly totalPrice: number;
  readonly unitWt: number;
  readonly totalWt: number;
  readonly afterPurse: number;
  readonly afterWt: number;
  readonly cargoFull: boolean;
  readonly cargoShortfall: number;
  readonly refusalReason: string | null;
  readonly breakdownLines: readonly string[];
} {
  const { item, side, attitude, haggled, playerBalance, npcBalance, carryWeight, cargoCap, lang } = params;
  const maxQty = Math.max(1, Math.floor(item.qty));
  const safeQty = Math.max(1, Math.min(maxQty, Math.floor(params.qty)));
  const isBuy = side === "buy";
  const baseVal = Math.max(1, Math.round(item.value_lt));
  const kindNorm = (item.kind ?? "").toLowerCase();
  const tplNorm = (item.template_id ?? item.id ?? "").toLowerCase();
  const isOreStone = tplNorm === "linh_thach_khoang";
  const isRaw = RAW_TIER1_KINDS.has(kindNorm);

  let unitPrice: number;
  let quoteRuleLine: string;
  if (isBuy && typeof item.price === "number" && item.price > 0) {
    unitPrice = Math.round(item.price);
    quoteRuleLine = uiText(lang, "Server-quoted unit price (markup/haggle included)", "Đơn giá máy chủ (đã gồm chênh lệch/mặc cả)", "服务端报价（含溢价/讲价）");
  } else if (!isBuy && typeof item.sell_price === "number" && item.sell_price > 0) {
    unitPrice = Math.round(item.sell_price);
    quoteRuleLine = uiText(lang, "Server-quoted sell price", "Giá bán máy chủ", "服务端收购价");
  } else if (isOreStone) {
    unitPrice = isBuy ? 9 : 7;
    quoteRuleLine = uiText(lang, "Spirit Stone Ore fixed rate: 9 buy / 7 sell", "Linh Thạch Khoáng giá cố định: 9 mua / 7 bán", "灵石矿固定价：9购 / 7售");
  } else if (isRaw) {
    unitPrice = Math.max(1, Math.round(baseVal * (isBuy ? 1.1 : 0.9)));
    quoteRuleLine = isBuy
      ? uiText(lang, "Raw resource exempt: 1.10× base", "Nguyên liệu thô: cố định 1.10× giá gốc", "原料固定价：1.10× 基础价")
      : uiText(lang, "Raw resource exempt: 0.90× base", "Nguyên liệu thô: cố định 0.90× giá gốc", "原料固定价：0.90× 基础价");
  } else if (isBuy) {
    const attMarkup = Math.max(1.05, Math.min(1.5, 1.25 - Math.max(-20, Math.min(100, attitude)) * 0.002));
    const haggleMult = haggled ? 0.84 : 1.0;
    unitPrice = Math.max(Math.ceil(baseVal * 0.84), Math.ceil(baseVal * attMarkup * haggleMult));
    quoteRuleLine = uiText(lang, "Buy floor: ≥ 0.84× base (haggle clamped ±30%)", "Sàn mua: ≥ 0.84× giá gốc (mặc cả tối đa ±30%)", "购入下限：≥ 0.84× 基础价（讲价上限 ±30%）");
  } else {
    const attMarkup = Math.max(1.05, Math.min(1.5, 1.25 - Math.max(-20, Math.min(100, attitude)) * 0.002));
    const sellMult = Math.max(0.55, Math.min(0.95, 2.0 - attMarkup));
    const sellRate = haggled ? Math.min(0.792, sellMult * 1.1) : sellMult;
    unitPrice = Math.max(1, Math.floor(baseVal * sellRate));
    quoteRuleLine = uiText(lang, "Sell ceiling: ≤ 0.792× base (haggle clamped ±30%)", "Trần bán: ≤ 0.792× giá gốc (mặc cả tối đa ±30%)", "出售上限：≤ 0.792× 基础价（讲价上限 ±30%）");
  }

  const totalPrice = unitPrice * safeQty;
  const unitWt = kindNorm === "storage" ? 0 : Math.max(0, Math.trunc(item.weight_unit ?? 1));
  const totalWt = unitWt * safeQty;
  const afterPurse = isBuy ? Math.round(playerBalance - totalPrice) : Math.round(playerBalance + totalPrice);
  const afterWt = isBuy ? carryWeight + totalWt : Math.max(0, carryWeight - totalWt);
  const cargoShortfall = isBuy && totalWt > 0 ? Math.max(0, afterWt - cargoCap) : 0;
  const cargoFull = cargoShortfall > 0;

  let refusalReason: string | null = null;
  if (!isBuy && item.outbound_ok === false) {
    refusalReason = item.outbound_message ?? uiText(lang, "Cannot sell this item.", "Không thể bán vật phẩm này.", "无法出售此物品。");
  } else if (cargoFull) {
    refusalReason = uiText(
      lang,
      `Cargo full — free ${cargoShortfall} wt first.`,
      `Hành lý đầy — hãy dọn trống ${cargoShortfall} wt trước.`,
      `负重已满——请先腾出 ${cargoShortfall} 负重。`,
    );
  } else if (isBuy && playerBalance < totalPrice) {
    refusalReason = uiText(
      lang,
      `Need ${Math.ceil(totalPrice - playerBalance)} more LT.`,
      `Cần thêm ${Math.ceil(totalPrice - playerBalance)} LT.`,
      `还需 ${Math.ceil(totalPrice - playerBalance)} 灵石。`,
    );
  } else if (!isBuy && npcBalance < totalPrice) {
    refusalReason = uiText(
      lang,
      `Partner cannot afford ${totalPrice} LT (purse: ${Math.floor(npcBalance)} LT).`,
      `Đối phương không đủ ${totalPrice} LT (túi: ${Math.floor(npcBalance)} LT).`,
      `对方灵石不足 ${totalPrice}（持有：${Math.floor(npcBalance)}）。`,
    );
  }

  const breakdownLines = [
    `${uiText(lang, "Base value", "Giá gốc", "基础价值")}: ${baseVal} LT`,
    `${uiText(lang, "Attitude", "Thái độ", "好感")}: ${attitude}`,
    quoteRuleLine,
    `${uiText(lang, "Unit Price", "Đơn giá", "成交单价")}: ${unitPrice} LT`,
  ];

  return {
    unitPrice,
    totalPrice,
    unitWt,
    totalWt,
    afterPurse,
    afterWt,
    cargoFull,
    cargoShortfall,
    refusalReason,
    breakdownLines,
  };
}

/** Synthesizes an `ItemCardDto` for embedding `<ItemCardView>` in `BarterSelectedInspector`. */
export function buildBarterItemCard(item: ExtendedBarterItemDto): ItemCardDto {
  const estRarity = item.rarity ?? estimateBarterItemRarity(item);
  const grade = item.grade ?? estRarity;
  return {
    id: item.item_id,
    name: item.name,
    kind: item.category,
    template_id: null,
    element: item.element ?? null,
    grade: Math.max(0, Math.trunc(grade)),
    rarity: Math.max(0, Math.min(5, Math.trunc(estRarity))),
    qty: 1,
    value_lt: Math.round(item.value_lt),
    equipped: false,
    equipped_slot: null,
    bound: false,
    controlled: false,
    overflow: false,
    set_id: item.set_id ?? null,
    stat_labels: [...(item.stat_labels ?? [])],
    reserved: false,
    consigned: false,
    is_natal: Boolean(item.is_natal),
    is_phu_bao: item.category.toLowerCase().includes("phu_bao"),
    is_non_fungible: true,
    fence_eligible: false,
    consign_eligible: false,
    charges: null,
    max_charges: null,
    appraised_lt: Math.round(item.value_lt),
    lost: false,
    planted: false,
    is_bt: false,
    is_combat_pill: item.category.toLowerCase().includes("pill"),
    tier: Math.max(1, Math.trunc(grade) + 1),
  };
}
