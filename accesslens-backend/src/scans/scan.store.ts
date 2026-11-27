import { Injectable } from '@nestjs/common';
import type { KeyframeAnalysisResponse } from '@accesslens/contracts';

/** 06 §8: unpublished scans, keyframes and analyses are kept 7 days after last activity. */
export const SCAN_RETENTION_MS = 7 * 86_400_000;
const MAX_FRAMES_PER_SCAN = 200;

export interface ScanRecord {
  id: string;
  ownerId: string;
  placeId: string | null;
  checkpointId: string | null;
  createdAt: Date;
  retentionUntil: Date;
  /** Idempotency: (scanId, clientFrameId) → stored analysis (07 §2). */
  frames: Map<string, KeyframeAnalysisResponse>;
}

/**
 * Phase 01 keeps scans IN MEMORY: the `scans`, `scan_frames`, `media_assets` and `ai_analyses`
 * tables belong to Phase 02 (06 §2). Consequences: scans vanish on restart, nothing is
 * shared between processes, and no image bytes are stored at all.
 */
@Injectable()
export class ScanStore {
  private readonly scans = new Map<string, ScanRecord>();

  create(record: Omit<ScanRecord, 'frames'>): ScanRecord {
    this.purgeExpired();
    const scan = { ...record, frames: new Map() };
    this.scans.set(scan.id, scan);
    return scan;
  }

  /** Only the owner sees a scan; everyone else gets the same answer as for a missing one. */
  findOwned(id: string, ownerId: string): ScanRecord | null {
    const scan = this.scans.get(id);
    if (!scan || scan.ownerId !== ownerId || scan.retentionUntil <= new Date()) return null;
    return scan;
  }

  frameCount(scan: ScanRecord): number {
    return scan.frames.size;
  }

  saveFrame(scan: ScanRecord, clientFrameId: string, response: KeyframeAnalysisResponse): void {
    if (scan.frames.size >= MAX_FRAMES_PER_SCAN) return;
    scan.frames.set(clientFrameId, response);
    scan.retentionUntil = new Date(Date.now() + SCAN_RETENTION_MS);
  }

  private purgeExpired(): void {
    const now = new Date();
    for (const [id, scan] of this.scans) if (scan.retentionUntil <= now) this.scans.delete(id);
  }
}
