/**
 * AccessGraph publisher (indoor platform, docs/indoor-platform/04 §publishGraph). The iOS app records
 * checkpoints and connections (AccessCapture), but routing only uses a PUBLISHED graph version, and
 * no app screen publishes one yet. This script closes that gap THROUGH THE HTTP API under a
 * contributor account, so the same permission checks, snapshot transaction and provenance apply.
 *
 *   pnpm graph:publish <placeId> [--api http://127.0.0.1:3310]            # dry run (default)
 *   pnpm graph:publish <placeId> --note "survey 2026-11-28" --yes         # publish a new version
 *   pnpm graph:publish <placeId> --restore 1 --note "rollback" --yes      # republish an old snapshot
 *
 * The dry run signs in as a guest and only reads: the newest published version and its coverage,
 * the current checkpoints and connections, which connections a new version would add, and which
 * checkpoints would still be unconnected. It never invents a connection.
 *
 * Contributor session: shared with the tour loader. Set TOUR_HANDLE to pick a saved session in
 * var/tour-loader.<handle>.session.json (gitignored, 0600), or TOUR_INVITE_CODE on first use
 * (create one with `pnpm invite:create`).
 */
import { chmod, mkdir, readFile, writeFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { parseArgs } from 'node:util';
import { z } from 'zod';

const { values, positionals } = parseArgs({
  allowPositionals: true,
  options: {
    api: { type: 'string', default: 'http://127.0.0.1:3310' },
    note: { type: 'string' },
    restore: { type: 'string' },
    yes: { type: 'boolean', default: false },
  },
});

const parsed = z
  .object({
    placeId: z.uuid(),
    api: z.url(),
    note: z.string().trim().min(1).max(500).optional(),
    restore: z.coerce.number().int().min(1).optional(),
    yes: z.boolean(),
  })
  .safeParse({ placeId: positionals[0], api: values.api, note: values.note, restore: values.restore, yes: values.yes });
if (!parsed.success) {
  process.stderr.write(
    `${parsed.error.issues.map((i) => `${i.path.join('.') || 'args'}: ${i.message}`).join('\n')}\n` +
      'Usage: pnpm graph:publish <placeId> [--api URL] [--note "..."] [--restore N] [--yes]\n',
  );
  process.exit(1);
}
const args = parsed.data;

type Checkpoint = { id: string; name: string; type: string; floorLevel?: number | null; floor?: { levelIndex?: number } | null };
type Connection = { id: string; fromCheckpointId: string; toCheckpointId: string; mode: string; lengthM?: number | null };
type Graph = {
  version: number;
  publishedAt: string;
  isFixture: boolean;
  nodes: { checkpointId: string }[];
  edges: { connectionId: string }[];
  coverage: Record<string, number>;
};

class Api {
  token = '';
  constructor(readonly base: string) {}

  async call<T>(method: string, path: string, body?: unknown, auth = true): Promise<{ status: number; body: T }> {
    const res = await fetch(new URL(path, this.base), {
      method,
      headers: {
        ...(body !== undefined ? { 'content-type': 'application/json' } : {}),
        ...(auth && this.token ? { authorization: `Bearer ${this.token}` } : {}),
      },
      body: body !== undefined ? JSON.stringify(body) : undefined,
    });
    const text = await res.text();
    if (!res.ok && res.status !== 404) throw new Error(`${method} ${path} → ${res.status} ${text}`);
    return { status: res.status, body: (text ? JSON.parse(text) : undefined) as T };
  }
}

const SESSION_FILE = resolve(
  process.env.TOUR_HANDLE ? `var/tour-loader.${process.env.TOUR_HANDLE.replace(/[^a-z0-9-]/g, '')}.session.json` : 'var/tour-loader.session.json',
);

async function saveSession(base: string, refreshToken: string): Promise<void> {
  await mkdir(dirname(SESSION_FILE), { recursive: true });
  await writeFile(SESSION_FILE, JSON.stringify({ base, refreshToken }), { mode: 0o600 });
  await chmod(SESSION_FILE, 0o600);
}

async function signInGuest(api: Api): Promise<void> {
  const guest = await api.call<{ accessToken: string }>('POST', '/v1/auth/guest', { clientLabel: 'graph-publish-dry-run' }, false);
  api.token = guest.body.accessToken;
}

async function signInContributor(api: Api): Promise<string> {
  try {
    const saved = JSON.parse(await readFile(SESSION_FILE, 'utf8')) as { base: string; refreshToken: string };
    if (saved.base === api.base) {
      const pair = await api.call<{ accessToken: string; refreshToken: string }>('POST', '/v1/auth/refresh', { refreshToken: saved.refreshToken }, false);
      api.token = pair.body.accessToken;
      await saveSession(api.base, pair.body.refreshToken);
      const me = await api.call<{ role: string; displayHandle: string | null }>('GET', '/v1/me');
      if (me.body.role !== 'viewer') return me.body.displayHandle ?? '(no handle)';
    }
  } catch {
    // no usable saved session
  }
  const code = process.env.TOUR_INVITE_CODE;
  if (!code) throw new Error(`No saved contributor session in ${SESSION_FILE}: set TOUR_HANDLE or TOUR_INVITE_CODE (pnpm invite:create).`);
  const guest = await api.call<{ accessToken: string; refreshToken: string }>('POST', '/v1/auth/guest', { clientLabel: 'graph-publish' }, false);
  api.token = guest.body.accessToken;
  const handle = process.env.TOUR_HANDLE ?? 'graph-publisher';
  const redeemed = await api.call<{ user: { displayHandle: string } }>('POST', '/v1/auth/invite/redeem', { code, displayHandle: handle });
  const pair = await api.call<{ accessToken: string; refreshToken: string }>('POST', '/v1/auth/refresh', { refreshToken: guest.body.refreshToken }, false);
  api.token = pair.body.accessToken;
  await saveSession(api.base, pair.body.refreshToken);
  return redeemed.body.user.displayHandle;
}

async function main(): Promise<void> {
  const api = new Api(args.api);
  await signInGuest(api);
  const p = `/v1/places/${args.placeId}`;
  const place = await api.call<{ name: string; isFixture: boolean }>('GET', p);
  if (place.status === 404) throw new Error(`Place ${args.placeId} not found.`);
  const graph = await api.call<Graph>('GET', `${p}/graph`);
  const cps = (await api.call<{ items: Checkpoint[] }>('GET', `${p}/checkpoints`)).body.items;
  const conns = (await api.call<{ items: Connection[] }>('GET', `${p}/connections`)).body.items;
  const name = new Map(cps.map((c) => [c.id, c.name]));

  console.log(`Place: ${place.body.name}${place.body.isFixture ? '  [DEMO FIXTURE]' : ''}`);
  if (graph.status === 404) console.log('Published graph: none yet.');
  else {
    const g = graph.body;
    console.log(`Published graph: v${g.version} (${g.publishedAt}) — coverage ${JSON.stringify(g.coverage)}`);
  }
  const publishedEdges = new Set(graph.status === 404 ? [] : graph.body.edges.map((e) => e.connectionId));
  const fresh = conns.filter((c) => !publishedEdges.has(c.id));
  const linked = new Set(conns.flatMap((c) => [c.fromCheckpointId, c.toCheckpointId]));
  const isolated = cps.filter((c) => !linked.has(c.id));
  console.log(`\nCurrent data: ${cps.length} active checkpoints, ${conns.length} connections.`);
  console.log(`Connections a new version would add (${fresh.length}):`);
  for (const c of fresh) console.log(`  + ${name.get(c.fromCheckpointId) ?? c.fromCheckpointId} → ${name.get(c.toCheckpointId) ?? c.toCheckpointId} [${c.mode}${c.lengthM ? `, ${c.lengthM} m` : ''}]`);
  console.log(`Checkpoints still without any connection (${isolated.length}) — routes to or from them stay "not connected":`);
  for (const c of isolated) console.log(`  · ${c.name} (${c.type})`);

  if (!args.yes) {
    console.log('\nDry run only. Re-run with --yes (and --note "...") to publish a new version.');
    return;
  }
  const handle = await signInContributor(api);
  console.log(`\nSigned in as contributor "${handle}".`);
  const body = { ...(args.note ? { note: args.note } : {}), ...(args.restore ? { restoreVersion: args.restore } : {}) };
  const res = await api.call<{ version: number; nodeCount: number; edgeCount: number; restoredFrom: number | null }>('POST', `${p}/graph/publish`, body);
  if (res.status === 404) throw new Error(`Publish failed: ${JSON.stringify(res.body)}`);
  console.log(`Published v${res.body.version}: ${res.body.nodeCount} checkpoints, ${res.body.edgeCount} connections${res.body.restoredFrom ? ` (restored from v${res.body.restoredFrom})` : ''}.`);
}

main().catch((e: unknown) => {
  process.stderr.write(`${e instanceof Error ? e.message : String(e)}\n`);
  process.exit(1);
});
