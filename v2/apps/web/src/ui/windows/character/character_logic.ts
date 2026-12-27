/**
 * Pure zero-JSX Character Cong Phap manual eligibility, unlocked slot logic,
 * backlash preview, and lineage classification (`RC608-P1-26`, `RC8B-P1-04`, `RC8B-P2-15`, `IC-W14-M1-02`).
 */

import type { CharacterView, CongPhapSlotDto } from "@ttd/bridge-types";

export interface ManualOption {
  readonly id: string;
  readonly label: string;
  readonly slotKind: "main" | "aux" | "any";
  readonly elements: readonly string[];
}

const BASE_ROOTS: ReadonlySet<string> = new Set(["kim", "moc", "thuy", "hoa", "tho"]);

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

function manualUsableForRoots(
  elements: readonly string[],
  ownedRoots: ReadonlySet<string>,
): boolean {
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
  const normSlot = slotKey.trim().toLowerCase();
  const isAuxSlot = normSlot.startsWith("aux");
  const ownedRoots = extractOwnedRootSet(data);
  const byId = new Map<string, ManualOption>();

  const slottedElsewhere = new Set<string>();
  for (const s of data.cong_phap) {
    const sid = (s.tech_id ?? "").trim();
    if (sid.length > 0 && s.slot.trim().toLowerCase() !== normSlot) {
      slottedElsewhere.add(sid);
    }
  }

  const register = (entry: CongPhapSlotDto): void => {
    const id = (entry.tech_id ?? "").trim();
    if (id.length === 0) return;
    const prev = byId.get(id);
    const kind = resolveManualSlotKind(entry);
    if (prev !== undefined) {
      // Upgrade slotKind if a later entry carries explicit `tech_kind`.
      if (entry.tech_kind && prev.slotKind !== kind) {
        byId.set(id, { ...prev, slotKind: kind });
      }
      return;
    }
    const base = entry.name.trim().length > 0 ? entry.name.trim() : fallbackTitle(id);
    const layerSuffix = entry.layer > 0 ? ` (L${entry.layer})` : "";
    byId.set(id, {
      id,
      label: `${base}${layerSuffix}`,
      slotKind: kind,
      elements: entry.elements,
    });
  };

  for (const known of data.known_manuals) {
    register(known);
  }
  for (const slotted of data.cong_phap) {
    register(slotted);
  }

  return [...byId.values()].filter((opt) => {
    if (currentlySlottedId !== null && opt.id === currentlySlottedId) return true;
    if (slottedElsewhere.has(opt.id)) return false;
    if (isAuxSlot && opt.slotKind === "main") return false;
    if (!isAuxSlot && opt.slotKind === "aux") return false;
    return manualUsableForRoots(opt.elements, ownedRoots);
  });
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
export type LineageGenerationKind = "grand" | "parent" | "self" | "child";

/** Classifies a relationship slug into lineage branch, generation, and edge direction (`RC608-P2-27`). */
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
  if (rel.includes("grandmaster") || rel.includes("ancestor")) {
    return {
      branch: rel.includes("ancestor") ? "blood" : "su_mon",
      generation: "grand",
      parentToChild: true,
    };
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
