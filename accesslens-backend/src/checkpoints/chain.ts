/**
 * Linear chain (P05-T06, 08 §5 route scope): breadth-first order over checkpoint connections from
 * the start checkpoint. Pure; a connection only says two spots are linked (09 §6.4).
 */

export interface ChainEdge {
  id: string;
  fromCheckpointId: string;
  toCheckpointId: string;
  mode: string;
  isBidirectional: boolean;
}

export interface ChainVisit {
  checkpointId: string;
  /** `null` for the start. */
  via: { connectionId: string; fromCheckpointId: string; mode: string } | null;
}

/**
 * Visits `checkpointIds` (already in display order) breadth-first from `startId`. Edges are taken in
 * the given order; one-way connections are followed only from→to; edges to unknown ids are ignored.
 */
export function breadthFirstChain(
  checkpointIds: readonly string[],
  edges: readonly ChainEdge[],
  startId: string | null,
): { visits: ChainVisit[]; unreached: string[] } {
  const known = new Set(checkpointIds);
  if (startId === null || !known.has(startId)) return { visits: [], unreached: [...checkpointIds] };
  const next = new Map<string, { to: string; edge: ChainEdge }[]>();
  const add = (from: string, to: string, edge: ChainEdge) => {
    if (!known.has(from) || !known.has(to)) return;
    const list = next.get(from);
    if (list) list.push({ to, edge });
    else next.set(from, [{ to, edge }]);
  };
  for (const e of edges) {
    add(e.fromCheckpointId, e.toCheckpointId, e);
    if (e.isBidirectional) add(e.toCheckpointId, e.fromCheckpointId, e);
  }
  const visits: ChainVisit[] = [{ checkpointId: startId, via: null }];
  const seen = new Set([startId]);
  for (let i = 0; i < visits.length; i++) {
    const from = visits[i]!.checkpointId;
    for (const { to, edge } of next.get(from) ?? []) {
      if (seen.has(to)) continue;
      seen.add(to);
      visits.push({ checkpointId: to, via: { connectionId: edge.id, fromCheckpointId: from, mode: edge.mode } });
    }
  }
  return { visits, unreached: checkpointIds.filter((id) => !seen.has(id)) };
}
