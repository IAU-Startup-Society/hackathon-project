import { readFile } from 'node:fs/promises';
import { z } from 'zod';
import { CHECKPOINT_TYPES, LOCATION_SOURCES, PLACE_CATEGORIES } from '../db/enums.js';

const latLon = z.object({
  lat: z.number().min(-90).max(90),
  lon: z.number().min(-180).max(180),
});

const checkpointSchema = z.object({
  key: z.string().regex(/^[A-Za-z0-9_-]{1,40}$/),
  type: z.enum(CHECKPOINT_TYPES),
  name: z.string().trim().min(1).max(200),
  isPrimaryEntrance: z.boolean().optional(),
  onMainRoute: z.boolean().optional(),
  levelIndex: z.number().int().min(-10).max(200).optional(),
  location: latLon.optional(),
  locationAccuracyM: z.number().nonnegative().optional(),
});

const placeSchema = z.object({
  /** Stable key; seed row ids are derived from it, so re-running the seed updates in place. */
  key: z.string().regex(/^[A-Za-z0-9:_-]{1,60}$/),
  name: z.string().trim().min(1).max(200),
  category: z.enum(PLACE_CATEGORIES),
  location: latLon,
  locationAccuracyM: z.number().nonnegative().optional(),
  /** How the coordinate was obtained; defaults to a pin set on a map. */
  locationSource: z.enum(LOCATION_SOURCES).optional(),
  addressText: z.string().trim().max(500).optional(),
  floors: z.array(z.object({ levelIndex: z.number().int(), label: z.string().trim().min(1).max(100) })).optional(),
  checkpoints: z.array(checkpointSchema),
});

export type SeedPlace = z.infer<typeof placeSchema>;
export type SeedCheckpoint = z.infer<typeof checkpointSchema>;

export const pilotFileSchema = z
  .object({ places: z.array(placeSchema).min(1) })
  .superRefine((file, ctx) => {
    file.places.forEach((p, i) => {
      // Guard against committing the example's placeholders as real data.
      const texts = [p.name, p.addressText ?? '', ...p.checkpoints.map((c) => c.name)];
      if (texts.some((t) => /REPLACE|<|>/.test(t))) {
        ctx.addIssue({ code: 'custom', path: ['places', i], message: 'still contains placeholder text' });
      }
      const points = [p.location, ...p.checkpoints.flatMap((c) => (c.location ? [c.location] : []))];
      if (points.some((pt) => pt.lat === 0 && pt.lon === 0)) {
        ctx.addIssue({ code: 'custom', path: ['places', i], message: 'has a placeholder (0, 0) coordinate' });
      }
      if (p.checkpoints.filter((c) => c.isPrimaryEntrance).length > 1) {
        ctx.addIssue({ code: 'custom', path: ['places', i], message: 'has more than one primary entrance' });
      }
      if (p.checkpoints.some((c) => c.isPrimaryEntrance && c.type !== 'entrance')) {
        ctx.addIssue({ code: 'custom', path: ['places', i], message: 'primary entrance must have type "entrance"' });
      }
      const levels = new Set((p.floors ?? []).map((f) => f.levelIndex));
      if (p.checkpoints.some((c) => c.levelIndex !== undefined && !levels.has(c.levelIndex))) {
        ctx.addIssue({ code: 'custom', path: ['places', i], message: 'a checkpoint references an undeclared floor' });
      }
      const keys = p.checkpoints.map((c) => c.key);
      if (new Set(keys).size !== keys.length) {
        ctx.addIssue({ code: 'custom', path: ['places', i], message: 'checkpoint keys must be unique' });
      }
    });
  });

export type PilotFile = z.infer<typeof pilotFileSchema>;

/** Returns null when the file does not exist (pilot data not provided yet). */
export async function readPilotFile(path: string): Promise<PilotFile | null> {
  let raw: string;
  try {
    raw = await readFile(path, 'utf8');
  } catch (e) {
    if ((e as NodeJS.ErrnoException).code === 'ENOENT') return null;
    throw e;
  }
  const parsed = pilotFileSchema.safeParse(JSON.parse(raw));
  if (!parsed.success) {
    const lines = parsed.error.issues.map((i) => `  - ${i.path.join('.')}: ${i.message}`);
    throw new Error(`Invalid pilot file ${path}:\n${lines.join('\n')}`);
  }
  return parsed.data;
}
