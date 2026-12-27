/**
 * Eager Great Sects catalog hydration, canonical `s1..s7` ordering, and policy-lever
 * preset cache for `sect/route.tsx` (`V11`).
 *
 * Synchronously resets cached sect maps on `worldResetEpoch` change during render so
 * stale prior-world data never flashes for 1 frame (`RC15-8C-P1-04`), hydrates all 7
 * Great Sects on default rogue open or `great` tab so every seat has live `hq_place_id`
 * and member counts, and sorts cards in canonical `s1..s7` creation order.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { SectView, WorldLegendsView } from "@ttd/bridge-types";
import { fetchWindowView, resolvePlaceArt, useWindowRuntimeEpoch } from "../../components/index.js";
import { GREAT_SECTS_CATALOG, type GreatSectCatalogEntry } from "./sect_helpers.js";

export interface UseSectCatalogResult {
  readonly dynamicCatalog: readonly GreatSectCatalogEntry[];
  readonly liveSects: Readonly<Record<string, SectView>>;
  readonly presetLeversBySect: Readonly<Record<string, readonly SectView["levers"][number][]>>;
}

/** Pure helper returning empty sect caches whenever `worldResetEpoch` advances (`RC8C-P1-11`, `RC15-8C-P1-04`). */
export function resolveSectCacheOnWorldEpoch<T>(
  prevEpoch: number,
  nextEpoch: number,
  cache: Readonly<Record<string, T>>,
): Readonly<Record<string, T>> {
  return prevEpoch === nextEpoch ? cache : {};
}

/** Extracts canonical numeric sort order from a sect ID (`s1` -> `1`, `s7` -> `7`) matching v1 `db.all("sects")`. */
export function sortGreatSectsCanonical<T extends { readonly sectId: string }>(
  entries: readonly T[],
): T[] {
  const rankOf = (sectId: string, idx: number): number => {
    const m = /^s(\d+)$/i.exec(sectId.trim());
    if (m !== null) {
      const n = Number.parseInt(m[1] ?? "999", 10);
      if (Number.isFinite(n)) return n;
    }
    return 1000 + idx;
  };
  return entries
    .map((entry, idx) => ({ entry, rank: rankOf(entry.sectId, idx) }))
    .sort((a, b) => a.rank - b.rank)
    .map((x) => x.entry);
}

/** Merges `world_legends.great_powers` into the Great Sects catalog and eagerly hydrates all 7 seats. */
export function useSectCatalogData(
  greatPowers: WorldLegendsView["great_powers"] | undefined,
  activeData: SectView | null,
  activeTab: string,
  revision: number,
  hydrateAll = true,
): UseSectCatalogResult {
  const { worldResetEpoch } = useWindowRuntimeEpoch();
  const lastEpochRef = useRef(worldResetEpoch);
  const hydratedStampRef = useRef<string>("");
  const [liveSects, setLiveSects] = useState<Record<string, SectView>>({});
  const [presetLeversBySect, setPresetLeversBySect] = useState<Record<string, readonly SectView["levers"][number][]>>({});

  // Synchronously drop stale prior-world caches on the exact reset render (`RC15-8C-P1-04`).
  const effectiveLiveSects = resolveSectCacheOnWorldEpoch(lastEpochRef.current, worldResetEpoch, liveSects);
  const effectivePresetLevers = resolveSectCacheOnWorldEpoch(lastEpochRef.current, worldResetEpoch, presetLeversBySect);

  useEffect(() => {
    if (lastEpochRef.current !== worldResetEpoch) {
      lastEpochRef.current = worldResetEpoch;
      hydratedStampRef.current = "";
      setLiveSects({});
      setPresetLeversBySect({});
    }
  }, [worldResetEpoch]);

  const dynamicCatalog = useMemo<readonly GreatSectCatalogEntry[]>(() => {
    const fallbackById = new Map(GREAT_SECTS_CATALOG.map((c) => [c.sectId, c]));
    const powers = greatPowers ?? [];
    if (powers.length === 0) return GREAT_SECTS_CATALOG;
    const mapped = powers.map((gp) => {
      const fb = fallbackById.get(gp.sect_id);
      const live = effectiveLiveSects[gp.sect_id];
      const liveName = live?.name ?? gp.name;
      const renamedFromFallback = fb !== undefined && liveName.trim() !== fb.name.trim();
      const seatArt =
        live?.hq_place_id !== undefined && live.hq_place_id !== null && live.hq_place_id.trim().length > 0
          ? resolvePlaceArt(live.hq_place_id)
          : (fb?.bannerUrl ?? "/assets/art/places/5.webp");
      if (fb !== undefined && !renamedFromFallback) {
        return { ...fb, key: live?.key ?? fb.key, name: liveName, bannerUrl: seatArt };
      }
      return {
        sectId: gp.sect_id,
        key: live?.key ?? fb?.key ?? gp.sect_id,
        name: liveName,
        hanzi: renamedFromFallback ? "" : (fb?.hanzi ?? ""),
        alignmentEn: fb?.alignmentEn ?? "Neutral",
        alignmentVi: fb?.alignmentVi ?? "Trung Lập",
        alignmentZh: fb?.alignmentZh ?? "中立",
        specialtyEn: fb?.specialtyEn ?? "Cultivation Sect",
        specialtyVi: fb?.specialtyVi ?? "Tông Môn Tu Luyện",
        specialtyZh: fb?.specialtyZh ?? "修仙宗门",
        seatLabel: renamedFromFallback ? liveName : (fb?.seatLabel ?? liveName),
        bannerUrl: seatArt,
      };
    });
    return sortGreatSectsCanonical(mapped);
  }, [effectiveLiveSects, greatPowers]);

  // Seed/refresh the currently active sect only when epoch is synchronized.
  useEffect(() => {
    if (activeData === null || lastEpochRef.current !== worldResetEpoch) return;
    setLiveSects((prev) => ({ ...prev, [activeData.sect_id]: activeData }));
    if (activeData.levers.length >= 5) {
      setPresetLeversBySect((prev) => ({ ...prev, [activeData.sect_id]: activeData.levers }));
    }
  }, [activeData, worldResetEpoch]);

  // Eagerly hydrate all 7 Great Sects on default open (rogue or `great` tab) so every seat has live `hq_place_id` & counts.
  const shouldHydrate = hydrateAll || activeTab === "great";
  const catalogIdsKey = dynamicCatalog.map((e) => e.sectId).join(",");

  useEffect(() => {
    if (!shouldHydrate) return undefined;
    const stamp = `${worldResetEpoch}:${revision}:${catalogIdsKey}`;
    if (hydratedStampRef.current === stamp) return undefined;
    let cancelled = false;
    const reqEpoch = worldResetEpoch;
    void Promise.all(
      dynamicCatalog.map((entry) => {
        if (activeData !== null && activeData.sect_id === entry.sectId) {
          return Promise.resolve(activeData);
        }
        return fetchWindowView<SectView & { readonly kind: "sect_detail" }>({
          kind: "sect_detail",
          sect_id: entry.sectId,
        }).catch(() => null);
      }),
    ).then((results) => {
      if (cancelled || lastEpochRef.current !== reqEpoch) return;
      const map: Record<string, SectView> = {};
      for (const r of results) {
        if (r !== null) map[r.sect_id] = r;
      }
      hydratedStampRef.current = stamp;
      setLiveSects((prev) => ({ ...prev, ...map }));
    });
    return () => {
      cancelled = true;
    };
  }, [activeData, catalogIdsKey, dynamicCatalog, revision, shouldHydrate, worldResetEpoch]);

  return {
    dynamicCatalog,
    liveSects: effectiveLiveSects,
    presetLeversBySect: effectivePresetLevers,
  };
}
