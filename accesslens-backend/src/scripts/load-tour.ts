/**
 * Tour manifest loader (P04-T05, 09 §6.3 step 5). Creates a tour THROUGH THE HTTP API under a
 * contributor account, so provenance stays real: uploads every stop image with the presigned flow
 * (the server strips all metadata), finds or creates the stop checkpoints, creates the draft tour,
 * its stops, links and hotspots, and publishes only when explicitly told to.
 *
 *   pnpm tour:load <manifest.json> [--api http://127.0.0.1:3340] [--dry-run]
 *                  [--publish --i-reviewed-the-images [--restroom-images-reviewed]]
 *
 * Contributor session: the first run needs TOUR_INVITE_CODE (and optionally TOUR_HANDLE) in the
 * environment; the refresh token is then kept in var/tour-loader[.<handle>].session.json (gitignored, 0600).
 *
 * Images: real photos are read from the manifest's `mediaDir` (OUTSIDE the repository, e.g.
 * ~/dev/accesslens-media/tours/<venue>/). `"image": "sample:<n>"` renders a labelled sample image
 * ("SAMPLE IMAGE · ÖRNEK GÖRÜNTÜ") and is allowed only for fixture places. HEIC files are
 * converted to JPEG locally with macOS `sips` first (the server accepts JPEG/PNG only).
 * Manual observations (`manualObservations`) are allowed only for fixture places too: real
 * hotspots must reference observations a person published on site (Phase 02 Lens / capture flow).
 */
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { chmod, mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { homedir, tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { parseArgs } from 'node:util';
import {
  CHECKPOINT_TYPES,
  CONNECTION_MODES,
  FEATURE_TYPES,
  LocalizedText,
  ObservationAttributes,
  TourAnchor,
} from '@accesslens/contracts';
import sharp from 'sharp';
import { z } from 'zod';

// ── Manifest schema ──────────────────────────────────────────────────────────

const Key = z.string().regex(/^[a-z0-9-]{1,40}$/);
const CheckpointSpec = z.union([
  z.object({ id: z.uuid() }),
  z.object({
    type: z.enum(CHECKPOINT_TYPES),
    name: z.string().trim().min(1).max(200),
    floorLevelIndex: z.number().int().optional(),
    floorLabel: z.string().trim().min(1).max(100).optional(),
    isPrimaryEntrance: z.boolean().optional(),
    onMainRoute: z.boolean().optional(),
  }),
]);
const HotspotSpec = z.object({
  kind: z.enum(['observation', 'info']),
  /** A published observation (real tours). */
  observationId: z.uuid().optional(),
  /** Key of an entry in `manualObservations` (fixture tours only). */
  observationKey: Key.optional(),
  label: LocalizedText.optional(),
  anchor: TourAnchor,
});
export const TourManifest = z
  .object({
    placeId: z.uuid(),
    kind: z.literal('photo_walkthrough'),
    title: LocalizedText,
    capturePermission: z.string().trim().min(3).max(300),
    /** Directory of the stop images; `~` and paths relative to the manifest are allowed. */
    mediaDir: z.string().min(1).optional(),
    manualObservations: z
      .array(
        z.object({
          key: Key,
          stop: Key,
          featureType: z.enum(FEATURE_TYPES),
          attributes: ObservationAttributes.optional(),
        }),
      )
      .optional(),
    stops: z
      .array(
        z.object({
          key: Key,
          image: z.string().min(1),
          caption: LocalizedText,
          checkpoint: CheckpointSpec.nullable(),
          hotspots: z.array(HotspotSpec).default([]),
        }),
      )
      .min(1)
      .max(50),
    links: z.array(
      z.object({
        from: Key,
        to: Key,
        label: LocalizedText,
        anchor: TourAnchor,
        /** Records a checkpoint connection with this mode (not evidence that it is usable). */
        connectionMode: z.enum(CONNECTION_MODES).optional(),
      }),
    ),
  })
  .superRefine((m, ctx) => {
    const stops = new Set(m.stops.map((s) => s.key));
    if (stops.size !== m.stops.length) ctx.addIssue({ code: 'custom', path: ['stops'], message: 'duplicate stop key' });
    const obsKeys = new Set((m.manualObservations ?? []).map((o) => o.key));
    m.links.forEach((l, i) => {
      if (!stops.has(l.from) || !stops.has(l.to)) ctx.addIssue({ code: 'custom', path: ['links', i], message: 'unknown stop key' });
    });
    (m.manualObservations ?? []).forEach((o, i) => {
      if (!stops.has(o.stop)) ctx.addIssue({ code: 'custom', path: ['manualObservations', i], message: 'unknown stop key' });
    });
    m.stops.forEach((s, i) =>
      s.hotspots.forEach((h, j) => {
        const path = ['stops', i, 'hotspots', j];
        if (h.kind === 'observation' && !h.observationId === !h.observationKey) {
          ctx.addIssue({ code: 'custom', path, message: 'an observation hotspot needs exactly one of observationId / observationKey' });
        }
        if (h.observationKey && !obsKeys.has(h.observationKey)) ctx.addIssue({ code: 'custom', path, message: 'unknown observationKey' });
        if (h.kind === 'info' && !h.label) ctx.addIssue({ code: 'custom', path, message: 'an info hotspot needs a label' });
        if (h.anchor.kind !== 'image') ctx.addIssue({ code: 'custom', path, message: 'photo stops use image anchors' });
      }),
    );
  });
export type TourManifest = z.infer<typeof TourManifest>;

// ── Images ───────────────────────────────────────────────────────────────────

/** A clearly labelled synthetic image (never a photo of anything real). */
export async function sampleImage(n: number): Promise<Buffer> {
  const hue = (n * 67) % 360;
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="1536" height="2048">
    <rect width="1536" height="2048" fill="hsl(${hue},18%,82%)"/>
    <rect y="1300" width="1536" height="748" fill="hsl(${hue},12%,62%)"/>
    <rect x="560" y="520" width="416" height="780" fill="hsl(${hue},14%,48%)"/>
    <rect x="100" y="120" width="1336" height="340" rx="24" fill="#1d1d1f"/>
    <text x="768" y="270" font-family="Helvetica, Arial, sans-serif" font-size="110" font-weight="700" fill="#ffffff" text-anchor="middle">SAMPLE IMAGE</text>
    <text x="768" y="410" font-family="Helvetica, Arial, sans-serif" font-size="110" font-weight="700" fill="#ffffff" text-anchor="middle">ÖRNEK GÖRÜNTÜ</text>
    <text x="768" y="1800" font-family="Helvetica, Arial, sans-serif" font-size="120" font-weight="700" fill="#1d1d1f" text-anchor="middle">${n}</text>
  </svg>`;
  return sharp(Buffer.from(svg)).jpeg({ quality: 82 }).toBuffer();
}

function isHeic(buf: Buffer): boolean {
  return buf.length >= 12 && buf.subarray(4, 8).toString('latin1') === 'ftyp' && /^(heic|heix|hevc|hevx|mif1|msf1)$/.test(buf.subarray(8, 12).toString('latin1'));
}

async function readStopImage(spec: string, mediaDir: string | null, scratch: string): Promise<{ bytes: Buffer; mime: 'image/jpeg' | 'image/png'; sample: boolean }> {
  const sample = /^sample:(\d{1,3})$/.exec(spec);
  if (sample) return { bytes: await sampleImage(Number(sample[1])), mime: 'image/jpeg', sample: true };
  if (!mediaDir) throw new Error(`stop image "${spec}" needs mediaDir in the manifest`);
  const path = resolve(mediaDir, spec);
  let bytes = await readFile(path);
  if (isHeic(bytes)) {
    const out = join(scratch, `${createHash('sha1').update(path).digest('hex')}.jpg`);
    execFileSync('sips', ['-s', 'format', 'jpeg', path, '--out', out], { stdio: 'ignore' });
    bytes = await readFile(out);
  }
  if (bytes[0] === 0xff && bytes[1] === 0xd8) return { bytes, mime: 'image/jpeg', sample: false };
  if (bytes.subarray(0, 4).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47]))) return { bytes, mime: 'image/png', sample: false };
  throw new Error(`${path}: not a JPEG, PNG or HEIC image`);
}

// ── API client ───────────────────────────────────────────────────────────────

class Api {
  token = '';
  constructor(readonly base: string) {}

  async call<T>(method: string, path: string, body?: unknown, auth = true): Promise<T> {
    const res = await fetch(new URL(path, this.base), {
      method,
      headers: {
        ...(body !== undefined ? { 'content-type': 'application/json' } : {}),
        ...(auth && this.token ? { authorization: `Bearer ${this.token}` } : {}),
      },
      body: body !== undefined ? JSON.stringify(body) : undefined,
    });
    const text = await res.text();
    if (!res.ok) throw new Error(`${method} ${path} → ${res.status} ${text}`);
    return (text ? JSON.parse(text) : undefined) as T;
  }

  async putBytes(url: string, bytes: Buffer, headers: Record<string, string>): Promise<void> {
    const res = await fetch(new URL(url, this.base), { method: 'PUT', headers, body: new Uint8Array(bytes) });
    if (!res.ok) throw new Error(`PUT upload → ${res.status} ${await res.text()}`);
  }
}

/** One saved session per contributor handle (TOUR_HANDLE), so fixture and real tours keep separate authors. */
const SESSION_FILE = resolve(
  process.env.TOUR_HANDLE ? `var/tour-loader.${process.env.TOUR_HANDLE.replace(/[^a-z0-9-]/g, '')}.session.json` : 'var/tour-loader.session.json',
);

async function signIn(api: Api): Promise<void> {
  try {
    const saved = JSON.parse(await readFile(SESSION_FILE, 'utf8')) as { base: string; refreshToken: string };
    if (saved.base === api.base) {
      const pair = await api.call<{ accessToken: string; refreshToken: string }>('POST', '/v1/auth/refresh', { refreshToken: saved.refreshToken }, false);
      api.token = pair.accessToken;
      await saveSession(api.base, pair.refreshToken);
      const me = await api.call<{ role: string; displayHandle: string | null }>('GET', '/v1/me');
      if (me.role !== 'viewer') {
        console.log(`Signed in as contributor "${me.displayHandle}" (saved session).`);
        return;
      }
    }
  } catch {
    // no usable saved session
  }
  const code = process.env.TOUR_INVITE_CODE;
  if (!code) throw new Error('No saved contributor session: set TOUR_INVITE_CODE (create one with `pnpm invite:create`).');
  const guest = await api.call<{ accessToken: string; refreshToken: string }>('POST', '/v1/auth/guest', { clientLabel: 'tour-loader' }, false);
  api.token = guest.accessToken;
  const handle = process.env.TOUR_HANDLE ?? 'tour-loader';
  const redeemed = await api.call<{ user: { displayHandle: string } }>('POST', '/v1/auth/invite/redeem', { code, displayHandle: handle });
  // Redeeming keeps the session; refresh once so the saved refresh token is the current one.
  const pair = await api.call<{ accessToken: string; refreshToken: string }>('POST', '/v1/auth/refresh', { refreshToken: guest.refreshToken }, false);
  api.token = pair.accessToken;
  await saveSession(api.base, pair.refreshToken);
  console.log(`Signed in as new contributor "${redeemed.user.displayHandle}".`);
}

async function saveSession(base: string, refreshToken: string): Promise<void> {
  await mkdir(dirname(SESSION_FILE), { recursive: true });
  await writeFile(SESSION_FILE, JSON.stringify({ base, refreshToken }), { mode: 0o600 });
  await chmod(SESSION_FILE, 0o600);
}

// ── Main ─────────────────────────────────────────────────────────────────────

async function main(): Promise<void> {
  const { values, positionals } = parseArgs({
    allowPositionals: true,
    options: {
      api: { type: 'string', default: 'http://127.0.0.1:3340' },
      'dry-run': { type: 'boolean', default: false },
      publish: { type: 'boolean', default: false },
      'i-reviewed-the-images': { type: 'boolean', default: false },
      'restroom-images-reviewed': { type: 'boolean', default: false },
    },
  });
  const manifestPath = positionals[0];
  if (!manifestPath) throw new Error('usage: pnpm tour:load <manifest.json> [--api URL] [--dry-run] [--publish --i-reviewed-the-images]');
  if (values.publish && !values['i-reviewed-the-images']) {
    throw new Error('--publish needs --i-reviewed-the-images: you looked at every image (no identifiable people, permission, not a sensitive space).');
  }
  const manifest = TourManifest.parse(JSON.parse(await readFile(manifestPath, 'utf8')));
  const mediaDir = manifest.mediaDir
    ? resolve(dirname(resolve(manifestPath)), manifest.mediaDir.replace(/^~(?=\/|$)/, homedir()))
    : null;
  const scratch = await mkdtemp(join(tmpdir(), 'accesslens-tour-'));
  try {
    const images = new Map<string, Awaited<ReturnType<typeof readStopImage>>>();
    for (const s of manifest.stops) {
      const img = await readStopImage(s.image, mediaDir, scratch);
      const meta = await sharp(img.bytes).metadata();
      console.log(`  ${s.key}: ${s.image} ${meta.width}×${meta.height} ${img.mime}${img.sample ? ' (labelled sample)' : ''}`);
      images.set(s.key, img);
    }
    if (values['dry-run']) {
      console.log(`Dry run OK: ${manifest.stops.length} stops, ${manifest.links.length} links, ${manifest.stops.reduce((n, s) => n + s.hotspots.length, 0)} hotspots.`);
      return;
    }

    const api = new Api(values.api!);
    await signIn(api);
    const place = await api.call<{ id: string; name: string; isFixture: boolean }>('GET', `/v1/places/${manifest.placeId}`);
    const usesSamples = [...images.values()].some((i) => i.sample);
    if ((usesSamples || manifest.manualObservations?.length) && !place.isFixture) {
      throw new Error('Sample images and manual observations are allowed only for fixture places.');
    }
    console.log(`Place: ${place.name}${place.isFixture ? ' (fixture)' : ''}`);

    // Checkpoints: reuse by (type, name), else create.
    const existing = (await api.call<{ items: Array<{ id: string; type: string; name: string }> }>('GET', `/v1/places/${place.id}/checkpoints`)).items;
    const checkpointOf = new Map<string, string | null>();
    for (const s of manifest.stops) {
      const c = s.checkpoint;
      if (!c) checkpointOf.set(s.key, null);
      else if ('id' in c) checkpointOf.set(s.key, c.id);
      else {
        const found = existing.find((e) => e.type === c.type && e.name === c.name);
        const id = found?.id ?? (await api.call<{ id: string }>('POST', `/v1/places/${place.id}/checkpoints`, c)).id;
        if (!found) existing.push({ id, type: c.type, name: c.name });
        checkpointOf.set(s.key, id);
        console.log(`  checkpoint ${c.name}: ${found ? 'existing' : 'created'} ${id}`);
      }
    }

    // Fixture-only: manual observations through Phase 02's scan flow, then published.
    const observationOf = new Map<string, string>();
    if (manifest.manualObservations?.length) {
      const scan = await api.call<{ scanId?: string; id?: string }>('POST', '/v1/scans', {
        placeId: place.id,
        deviceTier: 'photo_only',
        appVersion: 'tour-loader',
      });
      const scanId = scan.scanId ?? scan.id!;
      for (const o of manifest.manualObservations) {
        const created = await api.call<{ id: string }>('POST', `/v1/scans/${scanId}/observations`, {
          featureType: o.featureType,
          attributes: o.attributes,
          placeId: place.id,
          checkpointId: checkpointOf.get(o.stop) ?? undefined,
        });
        observationOf.set(o.key, created.id);
      }
      await api.call('POST', `/v1/scans/${scanId}/publish`, {
        observationIds: [...observationOf.values()],
        attestation: { hadPermissionToCapture: true, noIdentifiablePeople: true, notASensitiveSpace: true },
      });
      console.log(`  ${observationOf.size} fixture observations published`);
    }

    const tour = await api.call<{ id: string; version: number }>('POST', '/v1/tours', {
      placeId: place.id,
      kind: manifest.kind,
      title: manifest.title,
      capturePermission: manifest.capturePermission,
    });
    console.log(`Draft tour ${tour.id} (version ${tour.version})`);

    const nodeOf = new Map<string, string>();
    for (const [i, s] of manifest.stops.entries()) {
      const img = images.get(s.key)!;
      const slot = await api.call<{ mediaId: string; upload: { url: string; headers: Record<string, string> } }>('POST', '/v1/media/uploads', {
        kind: 'photo',
        mimeType: img.mime,
        byteSize: img.bytes.length,
        sha256: createHash('sha256').update(img.bytes).digest('hex'),
        placeId: place.id,
      });
      await api.putBytes(slot.upload.url, img.bytes, slot.upload.headers);
      const done = await api.call<{ status: string; rejectionReason: string | null; width: number; height: number }>(
        'POST',
        `/v1/media/${slot.mediaId}/complete`,
      );
      if (done.status !== 'ready') throw new Error(`${s.key}: upload rejected (${done.rejectionReason})`);
      const node = await api.call<{ id: string }>('POST', `/v1/tours/${tour.id}/nodes`, {
        mediaId: slot.mediaId,
        checkpointId: checkpointOf.get(s.key),
        projection: 'flat',
        caption: s.caption,
        sortIndex: i,
      });
      nodeOf.set(s.key, node.id);
      console.log(`  stop ${i + 1} ${s.key}: ${done.width}×${done.height}, node ${node.id}`);
    }

    for (const l of manifest.links) {
      let checkpointConnectionId: string | undefined;
      const from = checkpointOf.get(l.from);
      const to = checkpointOf.get(l.to);
      if (l.connectionMode && from && to) {
        const conns = (await api.call<{ items: Array<{ id: string; fromCheckpointId: string; toCheckpointId: string; mode: string }> }>(
          'GET',
          `/v1/places/${place.id}/connections`,
        )).items;
        const hit = conns.find(
          (c) => c.mode === l.connectionMode && ((c.fromCheckpointId === from && c.toCheckpointId === to) || (c.fromCheckpointId === to && c.toCheckpointId === from)),
        );
        checkpointConnectionId =
          hit?.id ??
          (await api.call<{ id: string }>('POST', `/v1/places/${place.id}/connections`, { fromCheckpointId: from, toCheckpointId: to, mode: l.connectionMode })).id;
      }
      await api.call('POST', `/v1/tours/${tour.id}/links`, {
        fromNodeId: nodeOf.get(l.from),
        toNodeId: nodeOf.get(l.to),
        label: l.label,
        anchor: l.anchor,
        checkpointConnectionId,
      });
    }
    let hotspotCount = 0;
    for (const s of manifest.stops) {
      for (const h of s.hotspots) {
        await api.call('POST', `/v1/tours/${tour.id}/hotspots`, {
          nodeId: nodeOf.get(s.key),
          kind: h.kind,
          observationId: h.observationId ?? (h.observationKey ? observationOf.get(h.observationKey) : undefined),
          anchor: h.anchor,
          label: h.label,
        });
        hotspotCount++;
      }
    }
    console.log(`  ${manifest.links.length} links, ${hotspotCount} hotspots`);

    if (values.publish) {
      await api.call('POST', `/v1/tours/${tour.id}/publish`, {
        attestation: { hadPermissionToCapture: true, noIdentifiablePeople: true, notASensitiveSpace: true },
        restroomImagesReviewed: values['restroom-images-reviewed'],
      });
      console.log(`Published tour ${tour.id}`);
    } else {
      console.log('Left as a draft (run again with --publish --i-reviewed-the-images to publish a new version).');
    }
  } finally {
    await rm(scratch, { recursive: true, force: true });
  }
}

main().catch((e: unknown) => {
  console.error(e instanceof Error ? e.message : e);
  process.exit(1);
});
