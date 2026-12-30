/**
 * Pure typed `CharacterFateDto` normalization helpers for `CharacterFateTab` (`T-031`).
 * Consumes authoritative `CharacterView.fate` (`perks`, `edge`, `tribulation`) while
 * remaining backward-compatible with minimal test fixtures.
 *
 * Strictly zero JSX, zero raw `#hex`/`rgb`/`hsl`, zero `as any`, pure LF.
 */

import type {
  CharacterFateEdgeDto,
  CharacterFatePerkDto,
  CharacterTribulationPreviewDto,
  CharacterView,
} from "@ttd/bridge-types";
import type { UiLang } from "../../components/index.js";
import { findStatTotal, trChar } from "./character_helpers.js";
import { resolveTraitIconUrl } from "./character_trait_catalog.js";

export interface NormalizedFatePerk {
  readonly id: string;
  readonly name: string;
  readonly description: string;
  readonly effects: readonly string[];
}

export interface TribulationBuffSummary {
  readonly step_id?: string;
  readonly label: string;
  readonly mods?: readonly string[];
}

const ORIGIN_TRAIT_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  clan_heir: ["Cultivation Clan Heir", "Hậu Duệ Thế Gia", "修真世家子弟"],
  sect_raised: ["Sect-Raised Disciple", "Đệ Tử Môn Phái", "宗门抚养弟子"],
  village_born: ["Mountain Village Born", "Xuất Thân Sơn Thôn", "山村出身"],
  street_orphan: ["Street Orphan", "Cô Nhi Lưu Lạc", "街头孤儿"],
  mortal_noble: ["Mortal Noble House", "Vương Tộc Phàm Trần", "凡俗贵族"],
  scholar_family: ["Scholarly Lineage", "Thư Hương Thế Gia", "书香门第"],
  merchant_child: ["Merchant Caravan Scion", "Thương Gia Đệ Tử", "商贾子弟"],
  temple_raised: ["Temple Foundling", "Cổ Tự Nuôi Dưỡng", "古寺抚养"],
  wild_raised: ["Wilderness Survivor", "Trưởng Thành Hoang Dã", "荒野孤修"],
  war_orphan: ["War Orphan", "Cô Nhi Chiến Loạn", "战乱遗孤"],
  servant_born: ["Manor Servant", "Gia Bộc Xuất Thân", "仆役出身"],
  hermit_taught: ["Hermit's Apprentice", "Ẩn Sĩ Thụ Nghiệp", "隐士门徒"],
};

/** Resolves a verified painted emblem icon for a Destiny Perk (`thiên mệnh`). */
export function resolveFatePerkEmblemIcon(perk: NormalizedFatePerk): string {
  const hay = `${perk.id} ${perk.name} ${perk.description} ${perk.effects.join(" ")}`.toLowerCase();
  if (hay.includes("breakthrough") || hay.includes("dao_cot")) return "/assets/icons/symbols/sym_breakthrough.png";
  if (hay.includes("dao_tam") || hay.includes("dao heart")) return "/assets/icons/ui/tp_dao_tam.png";
  if (hay.includes("ngo_tinh") || hay.includes("comprehension")) return "/assets/icons/ui/tp_ngo_tinh.png";
  if (hay.includes("khi_van") || hay.includes("fortune") || hay.includes("co_duyen")) return "/assets/icons/ui/tp_khi_van.png";
  if (hay.includes("alchemy") || hay.includes("dan_tam") || hay.includes("pill")) return "/assets/icons/symbols/sym_alchemy.png";
  if (hay.includes("herb") || hay.includes("linh_dien")) return "/assets/icons/symbols/sym_herb.png";
  if (hay.includes("lifespan") || hay.includes("tho_nguyen")) return "/assets/icons/hud/res_lifespan.png";
  return resolveTraitIconUrl(perk.id);
}

export interface ResolvedFateViewModel {
  readonly originLabel: string;
  readonly backgroundLabel: string | null;
  readonly rawBirthMode: string;
  readonly isFatedBirth: boolean;
  readonly birthModeText: string;
  readonly perks: readonly NormalizedFatePerk[];
  readonly edge: CharacterFateEdgeDto;
  readonly showProtagonistEdge: boolean;
  readonly tribulation: CharacterTribulationPreviewDto | null;
  readonly tribulationBuffs: readonly TribulationBuffSummary[];
  readonly renown: number | string | null;
}

interface LegacyFateFields {
  readonly origin?: string | null;
  readonly edge_on?: boolean;
  readonly gate_bonus_pp?: number;
  readonly co_duyen_left?: number;
  readonly co_duyen_limit?: number;
  readonly co_duyen_used?: number;
  readonly renown?: string | number | null;
}

interface LegacyPerkFields {
  readonly text?: string;
  readonly lines?: readonly string[];
}

interface LegacyCharFateExtension {
  readonly tribulation_buffs?: readonly TribulationBuffSummary[];
}

/** Normalizes authoritative `CharacterView.fate` (`CharacterFateDto`) into a render-ready Fate view model. */
export function resolveCharacterFateModel(
  data: CharacterView,
  lang: UiLang,
): ResolvedFateViewModel {
  const fate = data.fate ?? null;
  const legacyFate = (fate ?? null) as (LegacyFateFields | null);
  const ext = data as CharacterView & LegacyCharFateExtension;

  const originTrait = data.traits.find((tr) => ORIGIN_TRAIT_LABELS[tr.id.toLowerCase()] !== undefined);
  const originLabel = (() => {
    if (fate?.origin_name && fate.origin_name.trim().length > 0) return fate.origin_name.trim();
    if (data.origin_label && data.origin_label.trim().length > 0) return data.origin_label.trim();
    if (legacyFate?.origin && legacyFate.origin.trim().length > 0) return legacyFate.origin.trim();
    if (originTrait !== undefined) {
      const tuple = ORIGIN_TRAIT_LABELS[originTrait.id.toLowerCase()];
      if (tuple !== undefined) return trChar(lang, tuple[0], tuple[1], tuple[2]);
    }
    return data.sect_name !== null
      ? trChar(lang, `Sect Disciple (${data.sect_name})`, `Đệ Tử Tông Môn (${data.sect_name})`, `宗门弟子（${data.sect_name}）`)
      : trChar(lang, "Rogue Cultivator (Tán Tu)", "Tán Tu", "散修出身");
  })();

  const backgroundLabel = (() => {
    if (fate?.background && fate.background.trim().length > 0) return fate.background.trim();
    if (data.background_label && data.background_label.trim().length > 0) return data.background_label.trim();
    const calling = data.traits.find((tr) => {
      const cat = tr.category.toLowerCase();
      return cat === "calling" || cat === "background";
    });
    return calling?.name ?? null;
  })();

  const rawBirthMode = (fate?.birth_mode ?? data.birth_mode ?? "").trim().toLowerCase();
  const isFatedBirth = rawBirthMode !== "tu_dinh" && rawBirthMode !== "self_made" && rawBirthMode !== "custom";
  const birthModeText =
    rawBirthMode.length === 0
      ? trChar(lang, "Unknown", "Chưa rõ", "未知")
      : isFatedBirth
        ? trChar(lang, "Thiên Định (Fated · Achievements On)", "Thiên Định (Mở Thành Tựu)", "天定（成就开启）")
        : trChar(lang, "Tự Định (Self-Made · Casual)", "Tự Định (Tự Do)", "自定（自由模式）");

  const perks: readonly NormalizedFatePerk[] = (() => {
    if (fate !== null && Array.isArray(fate.perks) && fate.perks.length > 0) {
      return fate.perks.map((pk: CharacterFatePerkDto) => {
        const legacyPk = pk as CharacterFatePerkDto & LegacyPerkFields;
        const desc = (pk.description ?? legacyPk.text ?? "").trim();
        const fx = Array.isArray(pk.effects)
          ? pk.effects
          : Array.isArray(legacyPk.lines)
            ? legacyPk.lines
            : [];
        return { id: pk.id, name: pk.name, description: desc, effects: fx };
      });
    }
    return data.traits
      .filter((tr) => {
        const c = tr.category.toLowerCase();
        return c === "destiny" || c === "fate" || c === "perk" || c === "thien_menh";
      })
      .map((tr) => ({
        id: tr.id,
        name: tr.name,
        description: tr.summary ?? "",
        effects: [trChar(lang, "Innate Destiny Blessing (Thiên Mệnh)", "Phước lành Thiên Mệnh khởi sinh", "先天命数祝福（天命）")],
      }));
  })();

  const dtoEdge = fate?.edge;
  const edge: CharacterFateEdgeDto =
    dtoEdge !== undefined && dtoEdge !== null
      ? {
          edge_on: dtoEdge.edge_on,
          gate_bonus_pp: Number.isFinite(dtoEdge.gate_bonus_pp) ? dtoEdge.gate_bonus_pp : 0,
          co_duyen_left: Math.max(0, Math.trunc(dtoEdge.co_duyen_left)),
          co_duyen_limit: Math.max(0, Math.trunc(dtoEdge.co_duyen_limit)),
          co_duyen_used: Math.max(0, Math.trunc(dtoEdge.co_duyen_used)),
        }
      : {
          edge_on: legacyFate?.edge_on === true,
          gate_bonus_pp: legacyFate?.gate_bonus_pp ?? findStatTotal(data, "protagonist_gate_bonus_pp") ?? 0,
          co_duyen_left: legacyFate?.co_duyen_left ?? Math.round(findStatTotal(data, "co_duyen_left") ?? 0),
          co_duyen_limit: legacyFate?.co_duyen_limit ?? Math.round(findStatTotal(data, "co_duyen_limit") ?? 0),
          co_duyen_used: legacyFate?.co_duyen_used ?? 0,
        };

  const showProtagonistEdge =
    data.is_player &&
    data.realm_index < 4 &&
    (edge.edge_on || edge.gate_bonus_pp > 0 || edge.co_duyen_limit > 0);

  const tribulation: CharacterTribulationPreviewDto | null = fate?.tribulation ?? null;

  const tribulationBuffs: readonly TribulationBuffSummary[] = (() => {
    if (ext.tribulation_buffs && ext.tribulation_buffs.length > 0) return ext.tribulation_buffs;
    const out: TribulationBuffSummary[] = [];
    for (const tr of data.traits) {
      const id = tr.id.toLowerCase();
      if (id.includes("tribulation") || id.includes("thunder_struck") || id.includes("heart_demon_victor")) {
        out.push({ label: tr.name, mods: tr.summary ? [tr.summary] : [] });
      }
    }
    return out;
  })();

  const renown =
    (typeof data.renown === "number" && Number.isFinite(data.renown) ? data.renown : null) ??
    legacyFate?.renown ??
    findStatTotal(data, "renown") ??
    findStatTotal(data, "danh_vong");

  return {
    originLabel,
    backgroundLabel,
    rawBirthMode,
    isFatedBirth,
    birthModeText,
    perks,
    edge,
    showProtagonistEdge,
    tribulation,
    tribulationBuffs,
    renown,
  };
}

/** Resolves Fate Longevity Ladder column count from actual right-column width (`RC-W5B3A-03`). */
export function resolveFateLadderCols(containerWidth: number, isStacked: boolean): 3 | 5 {
  if (!Number.isFinite(containerWidth) || containerWidth <= 0) return 5;
  const colWidth = isStacked ? containerWidth : Math.floor((containerWidth - 8) / 2);
  return colWidth < 460 ? 3 : 5;
}
