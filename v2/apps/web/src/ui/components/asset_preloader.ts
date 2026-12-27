/**
 * Boot & on-demand image preload/decode warmer (`W21-03-01`).
 *
 * Eliminates cold-open unpainted dark lacquer sockets across Character,
 * Inventory, Rankings, Legends, Relationships, Market, and Codex by warming
 * core UI icons, symbols, element emblems, realm portrait frames, and window
 * portraits through `img.decode()` and retaining decoded references.
 */

/** Disk-verified core UI icons warmed in idle chunks immediately after boot. */
export const CORE_UI_PRELOAD_URLS: readonly string[] = [
  // 6 Thiên Phú icons (Character Overview left column)
  "/assets/icons/ui/tp_can_cot.png",
  "/assets/icons/ui/tp_dao_tam.png",
  "/assets/icons/ui/tp_khi_van.png",
  "/assets/icons/ui/tp_mi_luc.png",
  "/assets/icons/ui/tp_ngo_tinh.png",
  "/assets/icons/ui/tp_than_hon.png",
  // Core Vitals, combat & prose symbols
  "/assets/icons/symbols/sym_hp.png",
  "/assets/icons/symbols/sym_qi.png",
  "/assets/icons/symbols/sym_than_thuc.png",
  "/assets/icons/symbols/sym_dan_doc.png",
  "/assets/icons/symbols/sym_heart_demon.png",
  "/assets/icons/symbols/sym_scroll.png",
  "/assets/icons/symbols/sym_time.png",
  "/assets/icons/symbols/sym_atk.png",
  "/assets/icons/symbols/sym_def.png",
  "/assets/icons/symbols/sym_speed.png",
  "/assets/icons/symbols/sym_crit.png",
  "/assets/icons/symbols/sym_dodge.png",
  "/assets/icons/symbols/sym_ward.png",
  "/assets/icons/symbols/sym_penetration.png",
  "/assets/icons/symbols/sym_regen.png",
  "/assets/icons/symbols/sym_check_ok.png",
  "/assets/icons/symbols/sym_cross_no.png",
  "/assets/icons/symbols/sym_warning.png",
  "/assets/icons/symbols/sym_positive_up.png",
  "/assets/icons/symbols/sym_negative_down.png",
  "/assets/icons/symbols/sym_rarity_star.png",
  "/assets/icons/symbols/sym_rarity_gem.png",
  "/assets/icons/symbols/sym_breakthrough.png",
  "/assets/icons/symbols/sym_bottleneck.png",
  "/assets/icons/symbols/sym_tribulation.png",
  "/assets/icons/symbols/sym_karma.png",
  "/assets/icons/symbols/sym_dao_mark.png",
  "/assets/icons/symbols/sym_cost.png",
  "/assets/icons/symbols/sym_reward.png",
  "/assets/icons/symbols/sym_event.png",
  "/assets/icons/symbols/sym_quest.png",
  "/assets/icons/symbols/sym_formation.png",
  "/assets/icons/symbols/sym_alchemy.png",
  "/assets/icons/symbols/sym_forge.png",
  "/assets/icons/symbols/sym_talisman.png",
  "/assets/icons/symbols/sym_herb.png",
  "/assets/icons/symbols/sym_pill.png",
  "/assets/icons/symbols/sym_artifact.png",
  // All 13 base element emblems
  "/assets/icons/symbols/elem_kim.png",
  "/assets/icons/symbols/elem_moc.png",
  "/assets/icons/symbols/elem_thuy.png",
  "/assets/icons/symbols/elem_hoa.png",
  "/assets/icons/symbols/elem_tho.png",
  "/assets/icons/symbols/elem_bang.png",
  "/assets/icons/symbols/elem_loi.png",
  "/assets/icons/symbols/elem_phong.png",
  "/assets/icons/symbols/elem_quang.png",
  "/assets/icons/symbols/elem_am.png",
  "/assets/icons/symbols/elem_hon_don.png",
  "/assets/icons/symbols/elem_hu_khong.png",
  "/assets/icons/symbols/elem_huyet.png",
  // All 5 realm crests
  "/assets/icons/symbols/realm_luyen_khi.png",
  "/assets/icons/symbols/realm_truc_co.png",
  "/assets/icons/symbols/realm_ket_dan.png",
  "/assets/icons/symbols/realm_nguyen_anh.png",
  "/assets/icons/symbols/realm_hoa_than.png",
  // Realm portrait frames & core ornaments
  "/assets/ui/ornaments/frame_portrait_realm_0.png",
  "/assets/ui/ornaments/frame_portrait_realm_1.png",
  "/assets/ui/ornaments/frame_portrait_realm_2.png",
  "/assets/ui/ornaments/frame_portrait_realm_3.png",
  "/assets/ui/ornaments/frame_portrait_realm_4.png",
  "/assets/ui/ornaments/frame_portrait_hero.png",
  "/assets/ui/ornaments/divider_brass_filigree.png",
  "/assets/ui/ornaments/tooltip_pin_brass.png",
  "/assets/ui/ornaments/seal_jade.png",
  "/assets/ui/ornaments/seal_vermilion.png",
  "/assets/ui/ornaments/watermark_bagua.png",
  // Core HUD resources & seasons
  "/assets/icons/hud/res_linh_thach.png",
  "/assets/icons/hud/res_cultivation.png",
  "/assets/icons/hud/res_lifespan.png",
  "/assets/icons/hud/res_rating.png",
  "/assets/icons/hud/res_renown.png",
  "/assets/icons/hud/res_sect.png",
  "/assets/icons/hud/season_spring.png",
  "/assets/icons/hud/season_summer.png",
  "/assets/icons/hud/season_autumn.png",
  "/assets/icons/hud/season_winter.png",
  // Core UI badges, seals & window icons
  "/assets/icons/ui/seal_way_glimpsed.png",
  "/assets/icons/ui/seal_way_keystoned.png",
  "/assets/icons/ui/seal_way_mastered.png",
  "/assets/icons/ui/badge_cat_duel.png",
  "/assets/icons/ui/badge_star_dao.png",
  "/assets/icons/ui/badge_lock_brass.png",
  "/assets/icons/ui/badge_combat_jian.png",
  "/assets/icons/ui/badge_watch_star.png",
  "/assets/icons/ui/badge_biography_scroll.png",
  "/assets/icons/ui/status_warn.png",
  "/assets/icons/ui/status_shield.png",
  "/assets/icons/ui/bubble_market.png",
  "/assets/icons/ui/bubble_people.png",
  "/assets/icons/ui/win_character.png",
  "/assets/icons/ui/win_inventory.png",
  "/assets/icons/ui/win_sect.png",
  "/assets/icons/ui/win_provinces.png",
  "/assets/icons/ui/win_economy.png",
  "/assets/icons/ui/win_quests.png",
  "/assets/icons/ui/win_rankings.png",
  "/assets/icons/ui/win_news.png",
  "/assets/icons/ui/win_places.png",
  "/assets/icons/ui/win_dao_do.png",
  "/assets/icons/ui/win_abode.png",
  "/assets/icons/ui/win_codex.png",
  "/assets/icons/ui/win_beasts.png",
  "/assets/icons/ui/win_wiki.png",
  "/assets/icons/ui/win_relationships.png",
  // Core Legends medallions
  "/assets/icons/ui/medallion_battle_clash.png",
  "/assets/icons/ui/medallion_breakthrough.png",
  "/assets/icons/ui/medallion_drama_climax.png",
  "/assets/icons/ui/medallion_legend_death.png",
  "/assets/icons/ui/medallion_relic_spark.png",
  "/assets/icons/ui/medallion_sect_politics.png",
  "/assets/icons/ui/medallion_trade_flow.png",
  "/assets/icons/ui/medallion_world_happenings.png",
  // Core fallback item/manual icons
  "/assets/icons/items/cong_phap_kim.png",
  "/assets/icons/items/cong_phap_moc.png",
  "/assets/icons/items/cong_phap_thuy.png",
  "/assets/icons/items/cong_phap_hoa.png",
  "/assets/icons/items/cong_phap_tho.png",
  "/assets/icons/items/diagram_manual.png",
  "/assets/icons/items/artifact_phi_kiem.png",
  "/assets/icons/items/artifact_dao_bao.png",
  "/assets/icons/items/talisman_pha_canh.png",
  "/assets/icons/items/pill_tu_khi_dan.png",
  "/assets/icons/items/herb_ngung_khi_thao.png",
  "/assets/icons/items/material_tinh_thiet.png",
  "/assets/icons/items/treasure_dao_an.png",
];

export interface WarmImagesOptions {
  /** Number of images decoded concurrently per batch (default `12`). */
  readonly batchSize?: number;
  /** Yield between batches via `requestIdleCallback` / `setTimeout` (default `false`). */
  readonly useIdle?: boolean;
}

const MAX_RETAINED_IMAGES = 256;
const warmedUrls = new Set<string>();
const inFlightUrls = new Map<string, Promise<void>>();
const retainedImages = new Map<string, HTMLImageElement>();
let corePreloadPromise: Promise<void> | null = null;

function retainDecodedImage(url: string, img: HTMLImageElement): void {
  if (retainedImages.has(url)) {
    return;
  }
  if (retainedImages.size >= MAX_RETAINED_IMAGES) {
    const oldest = retainedImages.keys().next().value;
    if (oldest !== undefined) {
      retainedImages.delete(oldest);
    }
  }
  retainedImages.set(url, img);
}

function scheduleIdleYield(): Promise<void> {
  return new Promise((resolve) => {
    const g = globalThis as typeof globalThis & {
      requestIdleCallback?: (cb: () => void, opts?: { timeout: number }) => number;
    };
    if (typeof g.requestIdleCallback === "function") {
      g.requestIdleCallback(() => resolve(), { timeout: 120 });
      return;
    }
    setTimeout(resolve, 0);
  });
}

function warmSingleImage(url: string): Promise<void> {
  if (warmedUrls.has(url)) {
    return Promise.resolve();
  }
  const pending = inFlightUrls.get(url);
  if (pending !== undefined) {
    return pending;
  }
  if (typeof globalThis.Image !== "function") {
    warmedUrls.add(url);
    return Promise.resolve();
  }

  const job = new Promise<void>((resolve) => {
    const img = new globalThis.Image();
    img.decoding = "async";
    let settled = false;
    let decodeStarted = false;
    const finish = (ok: boolean): void => {
      if (settled) return;
      settled = true;
      inFlightUrls.delete(url);
      if (ok) {
        warmedUrls.add(url);
        retainDecodedImage(url, img);
      }
      resolve();
    };
    const triggerDecode = (): void => {
      if (decodeStarted || settled) return;
      decodeStarted = true;
      if (typeof img.decode === "function") {
        void img
          .decode()
          .then(() => finish(true))
          .catch(() => finish(true));
      } else {
        finish(true);
      }
    };
    img.onload = triggerDecode;
    img.onerror = () => finish(false);
    img.src = url;
    if (img.complete) {
      if (img.naturalWidth > 0) {
        triggerDecode();
      } else {
        finish(false);
      }
    }
  });

  inFlightUrls.set(url, job);
  return job;
}

/**
 * Eagerly preloads and decodes an array of image URLs, deduplicating across calls.
 * Safe in SSR/Node environments where `Image` is absent.
 */
export async function warmImageUrls(
  urls: readonly (string | null | undefined)[],
  options: WarmImagesOptions = {},
): Promise<void> {
  const unique: string[] = [];
  const seen = new Set<string>();
  for (const raw of urls) {
    if (typeof raw !== "string") continue;
    const trimmed = raw.trim();
    if (trimmed.length === 0 || warmedUrls.has(trimmed) || seen.has(trimmed)) continue;
    seen.add(trimmed);
    unique.push(trimmed);
  }
  if (unique.length === 0) {
    return;
  }

  const batchSize = Math.max(1, Math.trunc(options.batchSize ?? 12));
  const useIdle = options.useIdle === true;
  for (let i = 0; i < unique.length; i += batchSize) {
    if (useIdle && i > 0) {
      await scheduleIdleYield();
    }
    const batch = unique.slice(i, i + batchSize);
    await Promise.all(batch.map((u) => warmSingleImage(u)));
  }
}

/** Preloads and decodes core UI icons, symbols, emblems, realm frames, and medallions once at boot. */
export function preloadCoreUiAssets(): Promise<void> {
  if (corePreloadPromise !== null) {
    return corePreloadPromise;
  }
  corePreloadPromise = warmImageUrls(CORE_UI_PRELOAD_URLS, {
    batchSize: 16,
    useIdle: true,
  });
  return corePreloadPromise;
}

/** Returns true when `url` has already been warmed in this browser session. */
export function isImageWarmed(url: string): boolean {
  return warmedUrls.has(url.trim());
}

/** Returns the count of unique image URLs warmed so far in this session. */
export function getWarmedImageCount(): number {
  return warmedUrls.size;
}

/** Resets internal preloader caches (intended for isolated unit tests only). */
export function resetAssetPreloaderForTest(): void {
  warmedUrls.clear();
  inFlightUrls.clear();
  retainedImages.clear();
  corePreloadPromise = null;
}
