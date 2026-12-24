/**
 * Helpers converting live `SuccessionDetailView` data into interactive
 * `LineageTreeCanvas` nodes/edges and heirloom preview entries.
 *
 * Strictly zero raw `#hex`, zero `three` imports, zero HTTP 404 URLs.
 */

import type { SuccessionDetailView } from "@ttd/bridge-types";
import { resolveItemIcon, resolvePortraitUrl } from "../../components/index.js";
import type { LineageEdge, LineageNode } from "../../widgets/LineageTreeCanvas.js";
import type { PortraitManifest } from "../character/portrait_resolver.js";

export const SUCCESSION_SEAL_VERMILION = "/assets/ui/ornaments/seal_vermilion.png";
export const SUCCESSION_SEAL_JADE = "/assets/ui/ornaments/seal_jade.png";
export const SUCCESSION_MEMORIAL_ICON = "/assets/icons/ui/badge_memorial_tablet.png";
export const SUCCESSION_BANNER_ID = "thien_dao_header";

/** Verified heirloom & Dao legacy inheritance preview items. */
export const HEIRLOOM_LEGACY_ITEMS: ReadonlyArray<{
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly kind: string;
}> = [
  { id: "treasure_dao_an", en: "Ancestral Dao Seal", vi: "Đạo Ấn Tổ Truyền", kind: "treasure" },
  { id: "artifact_ngoc_boi", en: "Lineage Jade Pendant", vi: "Ngọc Bội Huyết Mạch", kind: "artifact" },
  { id: "cong_phap_kim", en: "Core Cultivation Canon", vi: "Chính Pháp Tâm Kinh", kind: "manual" },
  { id: "pill_dien_tho_dan", en: "Longevity Reserve Pill", vi: "Diên Thọ Đan Dự Phòng", kind: "pill" },
];

/** Builds realm-frame ornament URL (`0..4`) verified on disk. */
export function resolveRealmRingFrame(realmIndex: number): string {
  const clamped = Math.max(0, Math.min(4, Math.trunc(realmIndex)));
  return `/assets/ui/ornaments/frame_portrait_realm_${clamped}.png`;
}

/** Builds interactive `LineageTreeCanvas` graph from `SuccessionDetailView`. */
export function buildSuccessionLineageGraph(
  data: SuccessionDetailView,
  manifest: PortraitManifest | null,
): { readonly nodes: readonly LineageNode[]; readonly edges: readonly LineageEdge[] } {
  const subjectId = data.person_id ?? "subject";
  const subjectNode: LineageNode = {
    id: subjectId,
    name: data.person_name,
    roleLabel: data.post_death ? "Ancestor" : "Current Head",
    realmIndex: data.peak_realm_index,
    alive: !data.post_death,
    branch: "subject",
    generation: "self",
    isSubject: true,
    portraitUrl: resolvePortraitUrl(
      {
        person_id: subjectId,
        name: data.person_name,
        age: data.age,
        realm_index: data.peak_realm_index,
        sect_id: null,
        sect_name: null,
      },
      manifest,
    ),
  };

  const nodes: LineageNode[] = [subjectNode];
  const edges: LineageEdge[] = [];

  for (const heir of data.heirs) {
    const rel = heir.relation.toLowerCase();
    const isSuMon = rel.includes("disciple") || rel.includes("student");
    const branch: "blood" | "su_mon" = isSuMon ? "su_mon" : "blood";
    nodes.push({
      id: heir.person_id,
      name: heir.name,
      roleLabel: heir.relation,
      realmIndex: heir.realm_index,
      alive: true,
      branch,
      generation: "child",
      portraitUrl: resolvePortraitUrl(
        {
          person_id: heir.person_id,
          name: heir.name,
          age: heir.age,
          realm_index: heir.realm_index,
          sect_id: null,
          sect_name: heir.sect_name,
        },
        manifest,
      ),
    });
    edges.push({
      fromId: subjectId,
      toId: heir.person_id,
      branch,
    });
  }

  return { nodes, edges };
}

/** Resolves heirloom icon via `resolveItemIcon`. */
export function resolveHeirloomIcon(id: string, kind: string): string {
  return resolveItemIcon(id, kind);
}
