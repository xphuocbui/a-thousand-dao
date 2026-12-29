/** Type declarations for CommonJS `sim-persistence.js` helpers consumed by `index.ts`. */

export interface CrashRecoveryInspection {
  hasRecovery: boolean;
  sawCorruptFiles: boolean;
  sourcePath: string | null;
  promotedPath: string | null;
}

export function inspectAndPromoteCrashRecovery(
  recoveryPath: string,
  savesDir: string,
): CrashRecoveryInspection;

export function flushPendingAtomicWrites(maxWaitMs?: number): Promise<boolean>;

export function cleanupStaleTempFiles(dir: string): void;
