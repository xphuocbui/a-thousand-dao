/**
 * Lazy Great Sects catalog hydration and policy-lever preset cache for `sect/route.tsx`.
 *
 * Synchronously resets cached sect maps on `worldResetEpoch` change during render so
 * stale prior-world data never flashes for 1 frame (`RC15-8C-P1-04`), and prefers live
 * `SectView` metadata over static fallback when present.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { SectView, WorldLegendsView } from "@ttd/bridge-types";
import { fetchWindowView, useWindowRuntimeEpoch } from "../../components/index.js";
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

/** Merges `world_legends.great_powers` into the Great Sects catalog and lazily hydrates `sect_detail`. */
export function useSectCatalogData(
  greatPowers: WorldLegendsView["great_powers"] | undefined,
  activeData: SectView | null,
  activeTab: string,
  revision: number,
): UseSectCatalogResult {
  const { worldResetEpoch } = useWindowRuntimeEpoch();
  const lastEpochRef = useRef(worldResetEpoch);
  const [liveSects, setLiveSects] = useState<Record<string, SectView>>({});
  const [presetLeversBySect, setPresetLeversBySect] = useState<Record<string, readonly SectView["levers"][number][]>>({});

  // Synchronously drop stale prior-world caches on the exact reset render (`RC15-8C-P1-04`).
  const effectiveLiveSects = resolveSectCacheOnWorldEpoch(lastEpochRef.current, worldResetEpoch, liveSects);
  const effectivePresetLevers = resolveSectCacheOnWorldEpoch(lastEpochRef.current, worldResetEpoch, presetLeversBySect);

  useEffect(() => {
    if (lastEpochRef.current !== worldResetEpoch) {
      lastEpochRef.current = worldResetEpoch;
      setLiveSects({});
      setPresetLeversBySect({});
    }
  }, [worldResetEpoch]);

  const dynamicCatalog = useMemo<readonly GreatSectCatalogEntry[]>(() => {
    const fallbackById = new Map(GREAT_SECTS_CATALOG.map((c) => [c.sectId, c]));
    const powers = greatPowers ?? [];
    if (powers.length === 0) return GREAT_SECTS_CATALOG;
    return powers.map((gp) => {
      const fb = fallbackById.get(gp.sect_id);
      const live = effectiveLiveSects[gp.sect_id];
      const liveName = live?.name ?? gp.name;
      const renamedFromFallback = fb !== undefined && liveName.trim() !== fb.name.trim();
      if (fb !== undefined && !renamedFromFallback) {
        return { ...fb, key: live?.key ?? fb.key, name: liveName };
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
        bannerUrl: fb?.bannerUrl ?? "/assets/art/ui_banners/event_sect.png",
      };
    });
  }, [effectiveLiveSects, greatPowers]);

  // Seed/refresh the currently active sect only when epoch is synchronized.
  useEffect(() => {
    if (activeData === null || lastEpochRef.current !== worldResetEpoch) return;
    setLiveSects((prev) => ({ ...prev, [activeData.sect_id]: activeData }));
    if (activeData.levers.length >= 5) {
      setPresetLeversBySect((prev) => ({ ...prev, [activeData.sect_id]: activeData.levers }));
    }
  }, [activeData, worldResetEpoch]);

  // Lazily hydrate all Great Sects only when the `great` tab is active.
  useEffect(() => {
    if (activeTab !== "great") return undefined;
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
      setLiveSects((prev) => ({ ...prev, ...map }));
    });
    return () => {
      cancelled = true;
    };
  }, [activeData, activeTab, dynamicCatalog, revision, worldResetEpoch]);

  return {
    dynamicCatalog,
    liveSects: effectiveLiveSects,
    presetLeversBySect: effectivePresetLevers,
  };
}
