import { describe, expect, it } from 'vitest';
import { breadthFirstChain } from '../../src/checkpoints/chain.js';

const edge = (id: string, from: string, to: string, mode = 'walkway', isBidirectional = true) => ({
  id,
  fromCheckpointId: from,
  toCheckpointId: to,
  mode,
  isBidirectional,
});

describe('breadthFirstChain (P05-T06)', () => {
  it('visits breadth-first from the start and records how each step was reached', () => {
    const r = breadthFirstChain(
      ['E', 'L', 'S', 'R', 'X'],
      [edge('1', 'E', 'L', 'door'), edge('2', 'L', 'R', 'elevator'), edge('3', 'S', 'E', 'walkway')],
      'E',
    );
    expect(r.visits).toEqual([
      { checkpointId: 'E', via: null },
      { checkpointId: 'L', via: { connectionId: '1', fromCheckpointId: 'E', mode: 'door' } },
      { checkpointId: 'S', via: { connectionId: '3', fromCheckpointId: 'E', mode: 'walkway' } },
      { checkpointId: 'R', via: { connectionId: '2', fromCheckpointId: 'L', mode: 'elevator' } },
    ]);
    expect(r.unreached).toEqual(['X']);
  });

  it('follows one-way connections only from → to and ignores unknown checkpoints and cycles', () => {
    const r = breadthFirstChain(
      ['E', 'A', 'B'],
      [edge('1', 'A', 'E', 'ramp', false), edge('2', 'E', 'B'), edge('3', 'B', 'E'), edge('4', 'B', 'gone')],
      'E',
    );
    expect(r.visits.map((v) => v.checkpointId)).toEqual(['E', 'B']);
    expect(r.unreached).toEqual(['A']);
  });

  it('returns no steps without a start', () => {
    expect(breadthFirstChain(['A', 'B'], [edge('1', 'A', 'B')], null)).toEqual({ visits: [], unreached: ['A', 'B'] });
  });
});
