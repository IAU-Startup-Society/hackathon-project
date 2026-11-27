/**
 * Media assets (06 §4.4 `media_assets`) — Phase 02, additive to contract v0.
 * Enum registries shared with the database CHECK constraints (migration 0004_p02_lens).
 */
import { z } from 'zod';

export const MEDIA_KINDS = [
  'keyframe',
  'photo',
  'panorama_equirect',
  'panorama_partial',
  'thumbnail',
  'report_pdf',
  'ar_world_map',
  'mesh_usdz',
] as const;
export const MediaKind = z.enum(MEDIA_KINDS).meta({ id: 'MediaKind' });
export type MediaKind = z.infer<typeof MediaKind>;

export const MEDIA_MIME_TYPES = [
  'image/jpeg',
  'image/heic',
  'image/png',
  'application/pdf',
  'application/octet-stream',
  'model/vnd.usdz+zip',
] as const;
export type MediaMimeType = (typeof MEDIA_MIME_TYPES)[number];

export const MEDIA_STATUSES = ['pending_upload', 'uploaded', 'processing', 'ready', 'rejected', 'deleted'] as const;
export const MediaStatus = z.enum(MEDIA_STATUSES).meta({ id: 'MediaStatus' });
export type MediaStatus = z.infer<typeof MediaStatus>;

export const MEDIA_VISIBILITIES = ['private', 'public'] as const;
export type MediaVisibility = (typeof MEDIA_VISIBILITIES)[number];

export const REDACTION_STATUSES = ['pending', 'auto_applied', 'none_detected', 'reviewed', 'failed'] as const;
export type RedactionStatus = (typeof REDACTION_STATUSES)[number];
