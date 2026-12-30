/**
 * Pure zero-JSX Character Cong Phap manual eligibility, chooser row classification,
 * dynamic layer catalog lookup, unlocked slot logic, backlash preview, and
 * multi-generation lineage classification (`RC608-P1-26`, `RC8B-P1-04`, `RC8B-P2-15`, `IC-W14-M1-02`).
 */

import type { CharacterView, CongPhapSlotDto } from "@ttd/bridge-types";
import { formatNum, type UiLang } from "../../components/panel_styles.js";
import { trChar } from "./character_helpers.js";

export interface ManualOption {
  readonly id: string;
  readonly label: string;
  readonly slotKind: "main" | "aux" | "any";
  readonly elements: readonly string[];
}

export type ChooserDisableReason = "unusable" | "already_slotted" | "in_this_slot" | null;

export interface CongPhapChooserRow {
  readonly id: string;
  readonly name: string;
  readonly label: string;
  readonly layer: number;
  readonly maxLayers: number;
  readonly slotKind: "main" | "aux" | "any";
  readonly elements: readonly string[];
  readonly disableReason: ChooserDisableReason;
  readonly mastery?: number | null;
  readonly nextCost?: number | null;
  readonly gated?: boolean;
  readonly lore?: string | null;
}

export interface CongPhapTemplateMeta {
  readonly id: string;
  readonly layers: number;
  readonly tier: number;
  readonly maxRealmIndex: number;
  readonly lore: string | null;
}

const BASE_ROOTS: ReadonlySet<string> = new Set(["kim", "moc", "thuy", "hoa", "tho"]);
const TIER_LAYERS: readonly number[] = [6, 9, 12, 15];
const REALM_SLUG_TO_INDEX: Readonly<Record<string, number>> = {
  luyen_khi: 0,
  truc_co: 1,
  ket_dan: 2,
  nguyen_anh: 3,
  hoa_than: 4,
};

let cachedCongPhapCatalog: ReadonlyMap<string, CongPhapTemplateMeta> | null = null;
let congPhapCatalogPromise: Promise<ReadonlyMap<string, CongPhapTemplateMeta>> | null = null;

/** Loads and caches dynamic `layers`, `tier`, and `lore` from `/assets/data/items_cong_phap.json`. */
export function loadCongPhapMetaCatalog(): Promise<ReadonlyMap<string, CongPhapTemplateMeta>> {
  if (cachedCongPhapCatalog !== null) return Promise.resolve(cachedCongPhapCatalog);
  if (congPhapCatalogPromise !== null) return congPhapCatalogPromise;
  congPhapCatalogPromise = fetch("/assets/data/items_cong_phap.json")
    .then(async (res) => {
      if (!res.ok) {
        congPhapCatalogPromise = null;
        return new Map<string, CongPhapTemplateMeta>();
      }
      const json = (await res.json()) as { tiers?: unknown; templates?: unknown };
      const tierMaxRealm = new Map<number, number>();
      const tierLayers = new Map<number, number>();
      if (Array.isArray(json.tiers)) {
        for (const t of json.tiers) {
          if (typeof t !== "object" || t === null) continue;
          const tr = t as Record<string, unknown>;
          const rank = Number(tr["rank"] ?? 0);
          const layers = Number(tr["layers"] ?? TIER_LAYERS[rank] ?? 6);
          const mr = REALM_SLUG_TO_INDEX[String(tr["max_realm"] ?? "").toLowerCase()] ?? Math.min(4, rank + 1);
          tierLayers.set(rank, layers);
          tierMaxRealm.set(rank, mr);
        }
      }
      const out = new Map<string, CongPhapTemplateMeta>();
      if (Array.isArray(json.templates)) {
        for (const item of json.templates) {
          if (typeof item !== "object" || item === null) continue;
          const rec = item as Record<string, unknown>;
          const id = typeof rec["id"] === "string" ? rec["id"].trim() : "";
          if (id.length === 0) continue;
          const tier = Math.max(0, Math.min(3, Math.trunc(Number(rec["tier"] ?? 0))));
          const rawLayers = Number(rec["layers"] ?? tierLayers.get(tier) ?? TIER_LAYERS[tier] ?? 6);
          const lore = typeof rec["lore"] === "string" && rec["lore"].trim().length > 0 ? rec["lore"].trim() : null;
          out.set(id, {
            id,
            layers: Number.isFinite(rawLayers) && rawLayers > 0 ? Math.trunc(rawLayers) : 6,
            tier,
            maxRealmIndex: tierMaxRealm.get(tier) ?? Math.min(4, tier + 1),
            lore,
          });
        }
      }
      cachedCongPhapCatalog = out;
      return out;
    })
    .catch(() => {
      congPhapCatalogPromise = null;
      return new Map<string, CongPhapTemplateMeta>();
    });
  return congPhapCatalogPromise;
}

export function getCachedCongPhapMetaCatalog(): ReadonlyMap<string, CongPhapTemplateMeta> | null {
  return cachedCongPhapCatalog;
}

export type CongPhapExtendedDto = CongPhapSlotDto & {
  readonly layers?: number | null;
  readonly max_layers?: number | null;
  readonly mastery?: number | null;
  readonly next_cost?: number | null;
  readonly gated?: boolean | null;
  readonly usable?: boolean | null;
  readonly lore?: string | null;
  readonly tier?: number | null;
};

export interface CongPhapSlotWireMetrics {
  readonly manualSpeedFactor: number | null;
  readonly harmonyMult: number | null;
  readonly harmonyTone: "pos" | "neg" | "neutral";
  readonly beyondRealm: boolean;
}

/** Extracts authoritative T-031 server metrics from `CongPhapSlotDto` (`manual_speed_factor`, `harmony_mult`, `beyond_realm`). */
export function resolveCongPhapSlotWireMetrics(slot: CongPhapSlotDto): CongPhapSlotWireMetrics {
  const manualSpeedFactor =
    typeof slot.manual_speed_factor === "number" && Number.isFinite(slot.manual_speed_factor)
      ? Math.max(0, slot.manual_speed_factor)
      : null;
  const harmonyMult =
    typeof slot.harmony_mult === "number" && Number.isFinite(slot.harmony_mult)
      ? Math.max(0, slot.harmony_mult)
      : null;
  const harmonyTone: "pos" | "neg" | "neutral" =
    harmonyMult === null
      ? "neutral"
      : harmonyMult > 1.005
        ? "pos"
        : harmonyMult < 0.995
          ? "neg"
          : "neutral";
  return {
    manualSpeedFactor,
    harmonyMult,
    harmonyTone,
    beyondRealm: slot.beyond_realm === true,
  };
}

/** Formats a chooser disable reason across EN/VI/ZH (`T-031`). */
export function formatCongPhapDisableReason(reason: ChooserDisableReason, lang: UiLang): string {
  switch (reason) {
    case "unusable":
      return trChar(lang, "unusable — your root lacks what it names", "không thể tu — linh căn thiếu hệ yêu cầu", "不可修炼——灵根缺少所需属性");
    case "already_slotted":
      return trChar(lang, "already in another slot", "đang ở ô khác", "已装备于其他槽位");
    case "in_this_slot":
      return trChar(lang, "in this slot now", "đang ở ô này", "当前已在此槽");
    default:
      return "";
  }
}

/** Builds layer/mastery/gated/Great Completion summary strings for a Cong Phap slot card (`T-031`). */
export function buildCongPhapProgressSummary(
  slot: CongPhapExtendedDto,
  maxLayers: number,
  realmIndex: number,
  catalog: ReadonlyMap<string, CongPhapTemplateMeta> | null,
  lang: UiLang,
): { readonly shortBadge: string | null; readonly fullLine: string } {
  const layer = Math.max(1, Math.trunc(slot.layer));
  const tid = (slot.tech_id ?? "").trim();
  const meta = tid.length > 0 ? catalog?.get(tid) : undefined;
  const isGreatCompletion = layer >= maxLayers && (slot.next_cost === undefined || slot.next_cost === null || slot.next_cost <= 0);
  const isGated =
    typeof slot.gated === "boolean"
      ? slot.gated
      : meta !== undefined && realmIndex < meta.maxRealmIndex && layer >= Math.min(maxLayers, (realmIndex + 1) * 3);

  const parts: string[] = [`L${layer}/${maxLayers}`];
  let shortBadge: string | null = null;

  if (typeof slot.next_cost === "number" && slot.next_cost > 0) {
    const m = typeof slot.mastery === "number" ? slot.mastery : 0;
    const mText = trChar(
      lang,
      `Mastery ${formatNum(m, 0)}/${formatNum(slot.next_cost, 0)}`,
      `Thuần thục ${formatNum(m, 0)}/${formatNum(slot.next_cost, 0)}`,
      `熟练度 ${formatNum(m, 0)}/${formatNum(slot.next_cost, 0)}`,
    );
    parts.push(isGated ? `${mText} (${trChar(lang, "gated: higher realm", "chặn: cần cảnh giới cao hơn", "受限：需更高境界")})` : mText);
    shortBadge = isGated ? trChar(lang, "Gated (higher realm)", "Cần cảnh giới cao", "需高境界") : `${formatNum(m, 0)}/${formatNum(slot.next_cost, 0)}`;
  } else if (isGreatCompletion) {
    const gc = trChar(lang, "Great Completion", "Đại Viên Mãn", "大圆满");
    parts.push(gc);
    shortBadge = gc;
  } else if (isGated) {
    const gt = trChar(lang, "Gated (higher realm)", "Cần cảnh giới cao", "需高境界");
    parts.push(gt);
    shortBadge = gt;
  }
  return { shortBadge, fullLine: parts.join(" · ") };
}

/** Formats an elemental harmony badge label from authoritative `CongPhapSlotDto.harmony_mult` (`T-031`). */
export function formatCongPhapHarmonyBadge(wire: CongPhapSlotWireMetrics | null, lang: UiLang): string | null {
  if (wire?.harmonyMult === null || wire === null) return null;
  const multStr = wire.harmonyMult.toFixed(2);
  if (wire.harmonyTone === "pos") {
    return trChar(lang, `Harmony ×${multStr}`, `Tương sinh ×${multStr}`, `相生 ×${multStr}`);
  }
  if (wire.harmonyTone === "neg") {
    return trChar(lang, `Clash ×${multStr}`, `Tương khắc ×${multStr}`, `相克 ×${multStr}`);
  }
  return `×${multStr}`;
}

/** Resolves a technique's dynamic max layers (never blindly hardcoding `/6` when metadata specifies 9/12/15). */
export function resolveCongPhapMaxLayers(
  slot: CongPhapExtendedDto,
  catalog: ReadonlyMap<string, CongPhapTemplateMeta> | null = cachedCongPhapCatalog,
): number {
  if (typeof slot.layers === "number" && Number.isFinite(slot.layers) && slot.layers > 0) {
    return Math.trunc(slot.layers);
  }
  if (typeof slot.max_layers === "number" && Number.isFinite(slot.max_layers) && slot.max_layers > 0) {
    return Math.trunc(slot.max_layers);
  }
  const tid = (slot.tech_id ?? "").trim();
  const meta = tid.length > 0 ? catalog?.get(tid) : undefined;
  if (meta !== undefined && meta.layers > 0) return meta.layers;
  if (typeof slot.tier === "number" && Number.isFinite(slot.tier) && slot.tier >= 0) {
    return TIER_LAYERS[Math.min(3, Math.trunc(slot.tier))] ?? 6;
  }
  if (tid.startsWith("thien_")) return 15;
  if (tid.startsWith("dia_")) return 12;
  if (tid.startsWith("huyen_") || tid.includes("_high")) return 9;
  return Math.max(6, Math.trunc(slot.layer));
}

/** Unicode-safe title-case formatter for fallback manual slugs (`RC18-8B-03`). */
export function fallbackTitle(slug: string): string {
  return slug
    .replace(/[_-]+/g, " ")
    .replace(/(^|[\s/(-])(\p{L})/gu, (_m, sep: string, ch: string) => `${sep}${ch.toLocaleUpperCase("vi")}`);
}

/** Resolves canonical manual slot kind from authoritative `CongPhapSlotDto.tech_kind`, falling back to `slot` (`RC8B-P1-04`). */
function resolveManualSlotKind(
  entry: Pick<CongPhapSlotDto, "slot" | "tech_kind">,
): "main" | "aux" | "any" {
  const kind = (entry.tech_kind ?? "").trim().toLowerCase();
  if (kind.length > 0) {
    if (kind === "main" || kind === "primary") return "main";
    if (kind === "aux" || kind === "auxiliary" || kind === "movement" || kind === "support" || kind === "secret") {
      return "aux";
    }
  }
  const clean = entry.slot.trim().toLowerCase();
  if (clean.startsWith("aux")) return "aux";
  if (clean === "main" || clean === "second") return "main";
  return "any";
}

function extractOwnedRootSet(data: Pick<CharacterView, "stats">): ReadonlySet<string> {
  const owned = new Set<string>();
  for (const row of data.stats) {
    if (row.key.startsWith("linh_can_") && row.total > 0) {
      owned.add(row.key.slice("linh_can_".length).toLowerCase());
    }
  }
  return owned;
}

/** Returns true when the character's owned spiritual roots satisfy a manual's base elements. */
export function isManualUsableForCharacter(
  elements: readonly string[],
  data: Pick<CharacterView, "stats">,
): boolean {
  const ownedRoots = extractOwnedRootSet(data);
  if (ownedRoots.size === 0 || elements.length === 0) return true;
  const requiredBase = elements
    .map((e) => e.trim().toLowerCase())
    .filter((e) => BASE_ROOTS.has(e));
  if (requiredBase.length === 0) return true;
  return requiredBase.every((e) => ownedRoots.has(e));
}

/**
 * Collects strictly learned Cong Phap manuals eligible for `slotKey` (`RC8B-P1-04`, `IC-W14-M1-02`).
 * Classifies manuals by `tech_kind` (`"main"` vs `"aux"`), checks owned spiritual roots,
 * and excludes manuals already equipped in another slot.
 */
export function collectEligibleManualOptions(
  data: Pick<CharacterView, "known_manuals" | "cong_phap" | "stats">,
  slotKey: string,
  currentlySlottedId: string | null = null,
): readonly ManualOption[] {
  const rows = collectCongPhapChooserRows(data, slotKey, currentlySlottedId);
  return rows
    .filter((r) => r.disableReason === null || (currentlySlottedId !== null && r.id === currentlySlottedId))
    .map((r) => ({
      id: r.id,
      label: r.label,
      slotKind: r.slotKind,
      elements: r.elements,
    }));
}

/**
 * Collects ALL learned Cong Phap manuals matching `slotKey`'s slot kind, preserving
 * root-unusable, already-slotted, and currently-slotted entries as disabled rows with explicit reasons.
 */
export function collectCongPhapChooserRows(
  data: Pick<CharacterView, "known_manuals" | "cong_phap" | "stats">,
  slotKey: string,
  currentlySlottedId: string | null = null,
  catalog: ReadonlyMap<string, CongPhapTemplateMeta> | null = cachedCongPhapCatalog,
): readonly CongPhapChooserRow[] {
  const normSlot = slotKey.trim().toLowerCase();
  const isAuxSlot = normSlot.startsWith("aux");
  const byId = new Map<string, CongPhapExtendedDto>();

  const slottedElsewhere = new Set<string>();
  for (const s of data.cong_phap) {
    const sid = (s.tech_id ?? "").trim();
    if (sid.length > 0 && s.slot.trim().toLowerCase() !== normSlot) {
      slottedElsewhere.add(sid);
    }
  }

  const register = (entry: CongPhapExtendedDto): void => {
    const id = (entry.tech_id ?? "").trim();
    if (id.length === 0) return;
    const prev = byId.get(id);
    if (prev !== undefined) {
      if (entry.tech_kind && !prev.tech_kind) {
        byId.set(id, { ...prev, tech_kind: entry.tech_kind });
      }
      return;
    }
    byId.set(id, entry);
  };

  for (const known of data.known_manuals) register(known);
  for (const slotted of data.cong_phap) register(slotted);

  const out: CongPhapChooserRow[] = [];
  for (const [id, entry] of byId.entries()) {
    const kind = resolveManualSlotKind(entry);
    if (isAuxSlot && kind === "main") continue;
    if (!isAuxSlot && kind === "aux") continue;

    const name = entry.name.trim().length > 0 ? entry.name.trim() : fallbackTitle(id);
    const maxLayers = resolveCongPhapMaxLayers(entry, catalog);
    const layer = Math.max(0, Math.trunc(entry.layer));
    const layerSuffix = layer > 0 ? ` (L${layer}/${maxLayers})` : "";
    const usable =
      typeof entry.usable === "boolean" ? entry.usable : isManualUsableForCharacter(entry.elements, data);

    let disableReason: ChooserDisableReason = null;
    if (!usable) disableReason = "unusable";
    else if (slottedElsewhere.has(id)) disableReason = "already_slotted";
    else if (currentlySlottedId !== null && id === currentlySlottedId) disableReason = "in_this_slot";

    const meta = catalog?.get(id);
    out.push({
      id,
      name,
      label: `${name}${layerSuffix}`,
      layer,
      maxLayers,
      slotKind: kind,
      elements: entry.elements,
      disableReason,
      mastery: entry.mastery ?? null,
      nextCost: entry.next_cost ?? null,
      gated: entry.gated === true,
      lore: entry.lore ?? meta?.lore ?? null,
    });
  }
  return out;
}

/**
 * Returns unlocked Cong Phap slots for editing (`RC8B-P1-04`, `IC-W14-M1-02`).
 * Always guarantees `"main"`, `"aux:0"`, and `"aux:1"` (defensively synthesizing empty aux slots
 * if a legacy payload omits them), while keeping `"second"` strictly gated on backend Cap #6 emission.
 */
export function buildUnlockedCongPhapSlots(
  congPhap: readonly CongPhapSlotDto[],
): readonly CongPhapSlotDto[] {
  const slots: CongPhapSlotDto[] = [...congPhap];
  if (!slots.some((s) => s.slot === "main")) {
    slots.unshift({ slot: "main", tech_id: null, name: "", layer: 0, elements: [], tech_kind: "main" });
  }
  for (const auxKey of ["aux:0", "aux:1"] as const) {
    if (!slots.some((s) => s.slot === auxKey)) {
      slots.push({ slot: auxKey, tech_id: null, name: "", layer: 0, elements: [], tech_kind: "aux" });
    }
  }
  return slots;
}

/**
 * Computes Heart Demon (`tam_ma`) qi-deviation backlash preview percentage matching
 * Rust `sim-rules/src/cultivation/attempt.rs:178-193` (`RC8B-P2-15`).
 */
export function computeBacklashPreviewPct(
  tamMa: number,
  daoTam: number,
  qiDeviationPct: number,
): number {
  const base = Math.max(0, Math.min(100, tamMa - daoTam * 0.5));
  const mult = Math.max(0, 1 + qiDeviationPct / 100);
  return Math.max(0, Math.min(100, Math.round(base * mult)));
}

export type LineageBranch = "blood" | "su_mon";
export type LineageGenerationKind = "grand" | "parent" | "self" | "child" | "grandchild";

/** Classifies a relationship slug into lineage branch, generation (5-gen), and edge direction (`RC608-P2-27`). */
export function classifyLineageTie(relation: string): {
  readonly branch: LineageBranch;
  readonly generation: LineageGenerationKind;
  readonly parentToChild: boolean;
} | null {
  const rel = relation
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[đĐ]/g, "d")
    .trim()
    .toLowerCase();
  if (rel.includes("grandmaster") || rel.includes("su_to") || rel.includes("suto")) {
    return { branch: "su_mon", generation: "grand", parentToChild: true };
  }
  if (rel.includes("grandparent") || rel.includes("grandfather") || rel.includes("grandmother") || rel.includes("ancestor")) {
    return { branch: "blood", generation: "grand", parentToChild: true };
  }
  if (rel.includes("granddisciple") || rel.includes("grand_disciple") || rel.includes("do_ton")) {
    return { branch: "su_mon", generation: "grandchild", parentToChild: false };
  }
  if (rel.includes("grandchild") || rel.includes("grandson") || rel.includes("granddaughter")) {
    return { branch: "blood", generation: "grandchild", parentToChild: false };
  }
  if (rel.includes("master") || rel.includes("mentor") || rel.includes("teacher")) {
    return { branch: "su_mon", generation: "parent", parentToChild: true };
  }
  if (rel.includes("disciple") || rel.includes("student")) {
    return { branch: "su_mon", generation: "child", parentToChild: false };
  }
  if (rel === "su_do" || rel.includes("su_do") || rel.includes("su do") || rel.includes("su_mon") || rel.includes("su mon")) {
    return { branch: "su_mon", generation: "self", parentToChild: false };
  }
  if (rel.includes("parent") || rel.includes("father") || rel.includes("mother")) {
    return { branch: "blood", generation: "parent", parentToChild: true };
  }
  if (rel.includes("child") || rel.includes("son") || rel.includes("daughter")) {
    return { branch: "blood", generation: "child", parentToChild: false };
  }
  if (
    rel.includes("spouse") ||
    rel.includes("dao_lu") ||
    rel.includes("partner") ||
    rel.includes("kin") ||
    rel.includes("sibling") ||
    rel.includes("family") ||
    rel.includes("ket_nghia") ||
    rel.includes("sworn")
  ) {
    return { branch: "blood", generation: "self", parentToChild: false };
  }
  return null;
}
